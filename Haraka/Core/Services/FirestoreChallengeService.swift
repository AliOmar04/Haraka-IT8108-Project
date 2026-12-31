@preconcurrency import FirebaseFirestore
import Foundation

/// Friend challenges stored in Firestore, so a member's challenges, invitations and scores are
/// still there after the app is closed, and the open leaderboard follows the database live.
///
/// Layout in the database:
/// - `challenges/{challengeID}`: a challenge between real members, with its participants, their daily
///   scores and `memberIDs` (everyone invited or taking part, so each of them can find it). Its id
///   starts with `friends-`, which tells it from a sample challenge.
/// - `members/{memberID}/challenges/{challengeID}`: the member's own copy of a sample challenge.
/// - `cheers/{id}` under either: a cheer the member sent.
/// - `members/{memberID}`: `challengesSeededAt`, set when the sample challenges were added, and
///   `leftChallengeIDs`, the sample challenges the member left, which are not added again.
///
/// `memberID` is the signed-in account's Firebase user id, so a member finds their challenges on any
/// phone.
///
/// The sample friends answer for themselves in `liveUpdates(for:)`: the Steps Battle gets one step
/// update, and in a challenge made before friends were real they accept and post a score, exactly
/// like `MockChallengeService`. Real members answer on their own phones.
final class FirestoreChallengeService: ChallengeService {

    private let database: Firestore
    private let memberID: () -> String
    private let memberName: () -> String
    private let loadFriends: () async throws -> [ChatPerson]
    private let notifier: any NotificationSending
    private let now: () -> Date
    private let calendar: Calendar
    private let timeout: Duration
    private let liveDelay: Duration?

    /// - Parameters:
    ///   - memberID: the member's id, read each time it is needed (it changes on sign-in).
    ///   - memberName: the member's name, shown on the leaderboard and as the host.
    ///   - friends: the member's friends, who can be invited.
    ///   - notifier: tells the others about a cheer.
    ///   - now: the current date (injectable for tests).
    ///   - timeout: how long to wait for the database before giving up (e.g. no internet).
    ///   - liveDelay: how long a listener waits before the sample friends act; `nil` for never.
    init(
        database: Firestore = .firestore(),
        memberID: @escaping () -> String,
        memberName: @escaping () -> String,
        friends: @escaping () async throws -> [ChatPerson] = { [] },
        notifier: any NotificationSending = FirestoreNotificationSender(),
        now: @escaping () -> Date = { .now },
        calendar: Calendar = .current,
        timeout: Duration = .seconds(10),
        liveDelay: Duration? = .seconds(3)
    ) {
        self.database = database
        self.memberID = memberID
        self.memberName = memberName
        self.loadFriends = friends
        self.notifier = notifier
        self.now = now
        self.calendar = calendar
        self.timeout = timeout
        self.liveDelay = liveDelay
    }

    var member: Friend {
        Friend(id: memberID(), name: memberName())
    }

    private var memberDocument: DocumentReference {
        database.collection("members").document(memberID())
    }

    /// The member's own copies of the sample challenges.
    private var sampleCollection: CollectionReference {
        memberDocument.collection("challenges")
    }

    /// Challenges between real members.
    private var sharedCollection: CollectionReference {
        database.collection("challenges")
    }

    private static func isShared(_ challengeID: Challenge.ID) -> Bool {
        challengeID.hasPrefix(Challenge.sharedPrefix)
    }

    private func document(for challengeID: Challenge.ID) -> DocumentReference {
        (Self.isShared(challengeID) ? sharedCollection : sampleCollection).document(challengeID)
    }

    // MARK: ChallengeService

    func challenges() async throws -> [Challenge] {
        try await withDeadline(timeout) { [self] in
            var all = try await fetchChallenges()

            // The first time, and whenever nothing is running or coming up, add the sample set.
            let record = try await memberDocument.getDocument()
            let hasBeenSeeded = record.get("challengesSeededAt") != nil
            if SampleChallenges.needsSampleSet(existing: all, hasBeenSeeded: hasBeenSeeded, now: now(), calendar: calendar) {
                try await seedSampleChallenges(except: record.get(Self.leftField) as? [String] ?? [])
                all = try await fetchChallenges()
            }
            return all
        }
    }

    func friends() async throws -> [Friend] {
        try await loadFriends().map { Friend(id: $0.id, name: $0.name) }
    }

    /// The community groups the member has joined, with the real members who would be invited.
    /// A group with nobody else in it yet is left out.
    func friendGroups() async throws -> [FriendGroup] {
        let member = memberID()
        let groups = database.collection("communityGroups")
        return try await withDeadline(timeout) {
            try await groups.getDocuments().documents
                .compactMap { try? $0.data(as: CommunityGroup.self) }
                .compactMap { SampleChallenges.inviteGroup(from: $0, memberID: member) }
                .sorted { $0.name < $1.name }
        }
    }

    func create(_ draft: ChallengeDraft) async throws -> Challenge {
        guard draft.isValid else { throw ChallengeError.invalidDraft }

        let friends = try await friends()
        var groups: [FriendGroup] = []
        if draft.groupID != nil { groups = try await friendGroups() }
        let challenge = SampleChallenges.makeChallenge(
            from: draft, member: member, friends: friends, groups: groups,
            id: Challenge.sharedPrefix + draft.id, now: now(), calendar: calendar
        )
        // The friend, or everyone in the group, may have gone since the form was opened.
        guard !challenge.pendingParticipants.isEmpty else { throw ChallengeError.invalidDraft }

        var fields = try Firestore.Encoder().encode(challenge)
        fields[Self.memberIDsField] = challenge.participants.map(\.id)
        let reference = document(for: challenge.id)

        return try await withDeadline(timeout) { [fields] in
            // An earlier try did arrive: keep it, with any answers it already has.
            let snapshot = try await reference.getDocument()
            if snapshot.exists, let earlier = try? snapshot.data(as: Challenge.self) { return earlier }
            try await reference.setData(fields)
            return challenge
        }
    }

    func accept(_ challengeID: Challenge.ID) async throws -> Challenge {
        let memberID = memberID()
        return try await update(challengeID) { [now, calendar] challenge in
            challenge.accept(memberID: memberID, at: now(), calendar: calendar)
        }
    }

    func decline(_ challengeID: Challenge.ID) async throws {
        try await takeOut(of: challengeID)
    }

    func leave(_ challengeID: Challenge.ID) async throws {
        try await takeOut(of: challengeID)
    }

    func cancel(_ challengeID: Challenge.ID) async throws {
        guard Self.isShared(challengeID) else {
            try await takeOut(of: challengeID)
            return
        }
        let reference = document(for: challengeID)
        let member = memberID()
        try await withDeadline(timeout) {
            let snapshot = try await reference.getDocument()
            guard snapshot.exists else { throw ChallengeError.notFound }
            guard snapshot.get("hostID") as? String == member else { throw ChallengeError.notAllowed }
            try await reference.delete()
        }
    }

    func record(_ dailyScores: [Int], for challengeID: Challenge.ID) async throws -> Challenge {
        let memberID = memberID()
        return try await update(challengeID) { challenge in
            if let index = challenge.participants.firstIndex(where: { $0.id == memberID }) {
                challenge.participants[index].dailyScores = dailyScores
            }
        }
    }

    func sendCheer(to challengeID: Challenge.ID) async throws {
        let reference = document(for: challengeID)
        let sender = self.member
        let date = now()

        let challenge = try await withDeadline(timeout) {
            let snapshot = try await reference.getDocument()
            guard snapshot.exists else { throw ChallengeError.notFound }
            try await reference.collection("cheers").addDocument(data: [
                "memberID": sender.id,
                "sentAt": Timestamp(date: date),
            ])
            return try snapshot.data(as: Challenge.self)
        }
        // Only a challenge between real members has anyone to tell.
        guard challenge.isShared else { return }
        for friend in challenge.acceptedParticipants where friend.id != sender.id {
            await notifier.send(AppNotification(
                kind: .challenge,
                title: String(localized: "\(sender.name) sent a cheer"),
                message: String(localized: "Keep going in \(challenge.name)!"),
                date: date
            ), to: .account(friend.id))
        }
    }

    /// New versions of the challenge as they change in the database, until the caller stops
    /// listening. After a short delay the sample friends reply or post their score, and that
    /// change arrives through the same listener.
    func liveUpdates(for challengeID: Challenge.ID) -> AsyncStream<Challenge?> {
        let reference = document(for: challengeID)

        return AsyncStream { continuation in
            let listener = reference.addSnapshotListener { snapshot, _ in
                guard let snapshot else { return }
                if !snapshot.exists {
                    // Only the server knows it is gone; the phone's own copy may just be empty.
                    if !snapshot.metadata.isFromCache { continuation.yield(nil) }
                    return
                }
                guard let challenge = try? snapshot.data(as: Challenge.self) else { return }
                continuation.yield(challenge)
            }
            let task = Task { [self] in
                guard let liveDelay, !Self.isShared(challengeID) else { return }
                do {
                    try await Task.sleep(for: liveDelay)
                    try await letSampleFriendsAct(on: challengeID)
                } catch {
                    // A failed sample update is not shown: the friends simply don't act this time.
                }
            }
            continuation.onTermination = { _ in
                listener.remove()
                task.cancel()
            }
        }
    }

    // MARK: Sample friends

    /// Invited sample friends accept and post a first score; the Steps Battle gets its one step
    /// update (remembered in the database, so it isn't added again every time the app opens).
    private func letSampleFriendsAct(on challengeID: Challenge.ID) async throws {
        let reference = document(for: challengeID)
        let snapshot = try await withDeadline(timeout) { try await reference.getDocument() }
        guard snapshot.exists, let challenge = try? snapshot.data(as: Challenge.self) else { return }

        if SampleChallenges.hasFriendRepliesWaiting(in: challenge) {
            _ = try await update(challengeID) { [now, calendar] challenge in
                challenge = SampleChallenges.applyingFriendReplies(to: challenge, now: now(), calendar: calendar)
            }
        } else if challengeID == SampleChallenges.stepsBattleID, snapshot.get(Self.stepsSyncedField) as? Bool != true {
            let memberID = memberID()
            _ = try await update(challengeID, extraFields: [Self.stepsSyncedField: true]) { [now, calendar] challenge in
                if let updated = SampleChallenges.addingSyncedSteps(
                    SampleChallenges.syncedSteps, to: challenge, memberID: memberID, now: now(), calendar: calendar
                ) {
                    challenge = updated
                }
            }
        }
    }

    // MARK: Helpers

    /// A field next to the challenge saying its sample step update has been added.
    private static let stepsSyncedField = "stepsSynced"
    /// Everyone invited to or taking part in a shared challenge, next to its own fields.
    private static let memberIDsField = "memberIDs"
    /// The sample challenges the member left, on their member document.
    private static let leftField = "leftChallengeIDs"
    /// How "the challenge doesn't exist" travels out of a Firestore transaction.
    private static let errorDomain = "Haraka.Challenge"
    private static let notFoundCode = 1

    private func fetchChallenges() async throws -> [Challenge] {
        let samples = try await sampleCollection.getDocuments().documents
        let shared: [QueryDocumentSnapshot]
        do {
            shared = try await sharedCollection
                .whereField(Self.memberIDsField, arrayContains: memberID()).getDocuments().documents
        } catch where error.isFirestoreRefusal {
            shared = []
        }
        // A document that doesn't match the model (e.g. edited by hand) is skipped, not fatal.
        return (samples + shared).compactMap { try? $0.data(as: Challenge.self) }
    }

    /// Takes the member out of a challenge, so it is no longer listed. The others keep a shared one.
    private func takeOut(of challengeID: Challenge.ID) async throws {
        let member = memberID()
        if Self.isShared(challengeID) {
            _ = try await update(challengeID, extraFields: [Self.memberIDsField: FieldValue.arrayRemove([member])]) {
                $0.participants.removeAll { $0.id == member }
            }
        } else {
            let reference = document(for: challengeID)
            let memberDocument = memberDocument
            let batch = database.batch()
            batch.deleteDocument(reference)
            // Remembered, so the sample set doesn't bring it back.
            batch.setData([Self.leftField: FieldValue.arrayUnion([challengeID])], forDocument: memberDocument, merge: true)
            try await withDeadline(timeout) {
                guard try await reference.getDocument().exists else { throw ChallengeError.notFound }
                try await batch.commit()
            }
        }
    }

    /// Reads the challenge, changes it and writes it back in one transaction, so two changes at the
    /// same time (a saved workout and a friend's reply) don't overwrite each other.
    private func update(
        _ challengeID: Challenge.ID,
        extraFields: [String: Any] = [:],
        _ change: @escaping (inout Challenge) -> Void
    ) async throws -> Challenge {
        let reference = document(for: challengeID)

        return try await withDeadline(timeout) { [database] in
            do {
                let result = try await database.runTransaction { transaction, errorPointer -> Any? in
                    do {
                        let snapshot = try transaction.getDocument(reference)
                        guard snapshot.exists, var challenge = try? snapshot.data(as: Challenge.self) else {
                            errorPointer?.pointee = NSError(domain: Self.errorDomain, code: Self.notFoundCode)
                            return nil
                        }
                        change(&challenge)
                        // Only the people and their scores ever change.
                        let encoded = try Firestore.Encoder().encode(challenge)
                        var fields = extraFields
                        fields["participants"] = encoded["participants"] ?? []
                        transaction.updateData(fields, forDocument: reference)
                        return challenge
                    } catch {
                        errorPointer?.pointee = error as NSError
                        return nil
                    }
                }
                guard let challenge = result as? Challenge else { throw ChallengeError.notFound }
                return challenge
            } catch let error as NSError where error.domain == Self.errorDomain && error.code == Self.notFoundCode {
                throw ChallengeError.notFound
            }
        }
    }

    /// Adds the sample challenges, dated from today. A challenge the member made keeps its own
    /// id, so it is never touched.
    private func seedSampleChallenges(except leftIDs: [Challenge.ID]) async throws {
        let batch = database.batch()
        for challenge in SampleChallenges.challenges(around: now(), calendar: calendar, member: member)
        where !leftIDs.contains(challenge.id) {
            batch.setData(try Firestore.Encoder().encode(challenge), forDocument: sampleCollection.document(challenge.id))
        }
        batch.setData(["challengesSeededAt": Timestamp(date: now())], forDocument: memberDocument, merge: true)
        try await batch.commit()
    }
}
