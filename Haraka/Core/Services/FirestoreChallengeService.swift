@preconcurrency import FirebaseFirestore
import Foundation

/// Friend challenges stored in Firestore, so a member's challenges, invitations and scores are
/// still there after the app is closed, and the open leaderboard follows the database live.
///
/// Layout in the database:
/// - `members/{memberID}/challenges/{challengeID}`: the challenge, with its participants and their
///   daily scores.
/// - `members/{memberID}/challenges/{challengeID}/cheers/{id}`: a cheer the member sent.
/// - `members/{memberID}`: `challengesSeededAt`, set when the sample challenges were added.
///
/// `memberID` is the signed-in account's Firebase user id, so a member finds their challenges on any
/// phone. Each member's challenges sit under their own member document because the app has no friend
/// list yet: the friends are the sample friends. When friends are real, the challenge moves to a
/// shared `challenges` collection and nothing outside this file has to change.
///
/// The sample friends answer for themselves in `liveUpdates(for:)`: they accept an invitation and
/// post a score, and the Steps Battle gets one step update, exactly like `MockChallengeService`.
final class FirestoreChallengeService: ChallengeService {

    private let database: Firestore
    private let memberID: () -> String
    private let memberName: () -> String
    private let now: () -> Date
    private let calendar: Calendar
    private let timeout: Duration
    private let liveDelay: Duration?

    /// - Parameters:
    ///   - memberID: the member's id, read each time it is needed (it changes on sign-in).
    ///   - memberName: the member's name, shown on the leaderboard and as the host.
    ///   - now: the current date (injectable for tests).
    ///   - timeout: how long to wait for the database before giving up (e.g. no internet).
    ///   - liveDelay: how long a listener waits before the sample friends act; `nil` for never.
    init(
        database: Firestore = .firestore(),
        memberID: @escaping () -> String,
        memberName: @escaping () -> String,
        now: @escaping () -> Date = { .now },
        calendar: Calendar = .current,
        timeout: Duration = .seconds(10),
        liveDelay: Duration? = .seconds(3)
    ) {
        self.database = database
        self.memberID = memberID
        self.memberName = memberName
        self.now = now
        self.calendar = calendar
        self.timeout = timeout
        self.liveDelay = liveDelay
    }

    var member: Friend {
        // The level and the step average are sample numbers: nothing in the app measures them yet.
        Friend(id: memberID(), name: memberName(), level: 7, averageDailySteps: 8_400)
    }

    private var memberDocument: DocumentReference {
        database.collection("members").document(memberID())
    }

    private var challengesCollection: CollectionReference {
        memberDocument.collection("challenges")
    }

    // MARK: ChallengeService

    func challenges() async throws -> [Challenge] {
        try await withDeadline(timeout) { [self] in
            var all = try await fetchChallenges()

            // The first time, and whenever nothing is running or coming up, add the sample set.
            let hasBeenSeeded = try await memberDocument.getDocument().get("challengesSeededAt") != nil
            if SampleChallenges.needsSampleSet(existing: all, hasBeenSeeded: hasBeenSeeded, now: now(), calendar: calendar) {
                try await seedSampleChallenges()
                all = try await fetchChallenges()
            }
            return all
        }
    }

    func friends() async throws -> [Friend] { SampleChallenges.friends }

    func friendGroups() async throws -> [FriendGroup] { SampleChallenges.groups }

    func create(_ draft: ChallengeDraft) async throws -> Challenge {
        guard draft.isValid else { throw ChallengeError.invalidDraft }

        let challenge = SampleChallenges.makeChallenge(from: draft, member: member, now: now(), calendar: calendar)
        let fields = try Firestore.Encoder().encode(challenge)
        let reference = challengesCollection.document(challenge.id)

        try await withDeadline(timeout) {
            try await reference.setData(fields)
        }
        return challenge
    }

    func accept(_ challengeID: Challenge.ID) async throws -> Challenge {
        let memberID = memberID()
        return try await update(challengeID) { challenge in
            if let index = challenge.participants.firstIndex(where: { $0.id == memberID }) {
                challenge.participants[index].hasAccepted = true
            }
        }
    }

    func decline(_ challengeID: Challenge.ID) async throws {
        let reference = challengesCollection.document(challengeID)
        try await withDeadline(timeout) {
            guard try await reference.getDocument().exists else { throw ChallengeError.notFound }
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
        let reference = challengesCollection.document(challengeID)
        let member = memberID()
        let date = now()

        try await withDeadline(timeout) {
            guard try await reference.getDocument().exists else { throw ChallengeError.notFound }
            try await reference.collection("cheers").addDocument(data: [
                "memberID": member,
                "sentAt": Timestamp(date: date),
            ])
        }
    }

    /// New versions of the challenge as they change in the database, until the caller stops
    /// listening. After a short delay the sample friends reply or post their score, and that
    /// change arrives through the same listener.
    func liveUpdates(for challengeID: Challenge.ID) -> AsyncStream<Challenge> {
        let reference = challengesCollection.document(challengeID)

        return AsyncStream { continuation in
            let listener = reference.addSnapshotListener { snapshot, _ in
                guard let snapshot, snapshot.exists,
                      let challenge = try? snapshot.data(as: Challenge.self) else { return }
                continuation.yield(challenge)
            }
            let task = Task { [self] in
                guard let liveDelay else { return }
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
        let reference = challengesCollection.document(challengeID)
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
    /// How "the challenge doesn't exist" travels out of a Firestore transaction.
    private static let errorDomain = "Haraka.Challenge"
    private static let notFoundCode = 1

    private func fetchChallenges() async throws -> [Challenge] {
        let snapshot = try await challengesCollection.getDocuments()
        // A document that doesn't match the model (e.g. edited by hand) is skipped, not fatal.
        return snapshot.documents.compactMap { try? $0.data(as: Challenge.self) }
    }

    /// Reads the challenge, changes it and writes it back in one transaction, so two changes at the
    /// same time (a saved workout and a friend's reply) don't overwrite each other.
    private func update(
        _ challengeID: Challenge.ID,
        extraFields: [String: Any] = [:],
        _ change: @escaping (inout Challenge) -> Void
    ) async throws -> Challenge {
        let reference = challengesCollection.document(challengeID)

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
                        var fields = try Firestore.Encoder().encode(challenge)
                        fields.merge(extraFields) { _, new in new }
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
    private func seedSampleChallenges() async throws {
        let batch = database.batch()
        for challenge in SampleChallenges.challenges(around: now(), calendar: calendar, member: member) {
            batch.setData(try Firestore.Encoder().encode(challenge), forDocument: challengesCollection.document(challenge.id))
        }
        batch.setData(["challengesSeededAt": Timestamp(date: now())], forDocument: memberDocument, merge: true)
        try await batch.commit()
    }
}
