import FirebaseAuth
import FirebaseFirestore
import Foundation

/// The Admin workspace on Firestore (Feature 15): the reports members send, and the suspensions
/// and bans an admin gives.
///
/// - **Reports.** Members write one document per report to `reports` (`targetType` "post",
///   "group" or "chatMessage", `targetID`, `reason`, `reporterID`, `createdAt`). Reports about the
///   same post or message are shown as one report with a reporter count. The admin's decision is
///   saved on those documents (`status`, `removalReason`).
/// - **Suspensions and bans.** Saved on the person's `users/{uid}` document, in the field `sanction`
///   (`id`, `kind` "suspension" or "ban", `reason`, `note`, `startedAt`, `endsAt`, `reportID`,
///   `isLifted`). A feature that lets people post checks it with `isSanctioned(_:at:)`.
///
/// The platform numbers, expert applications and flagged groups still come from the sample data,
/// and so does everything when nobody is signed in with Firebase (the Debug role picker signs in
/// as an offline sample admin).
final class FirebaseAdminService: AdminService {
    private let sample: MockAdminService
    private let now: () -> Date

    /// Where each shown report and sanction came from, so a decision can be saved to the right documents.
    private var reportDocuments: [ModerationReport.ID: [DocumentReference]] = [:]
    private var reportAuthors: [ModerationReport.ID: String] = [:]
    private var userIDs: [String: String] = [:]
    private var sanctionOwners: [UserSanction.ID: String] = [:]
    /// Applications that are real accounts (their id is the user id), not sample applicants.
    private var applicantIDs: Set<ExpertApplication.ID> = []

    private var database: Firestore { Firestore.firestore() }
    private static var timeout: Duration { FirebaseSessionService.timeout }
    private var isSignedIn: Bool { Auth.auth().currentUser != nil }

    init(now: @escaping () -> Date = { .now }) {
        self.now = now
        sample = MockAdminService(now: now)
    }

    // MARK: Sample data kept for now

    func platformStats() async throws -> PlatformStats { try await sample.platformStats() }
    /// The sample applicants, then real coach and advisor accounts waiting for approval
    /// (`users/{uid}.verification` is "pending" from sign-up until an admin decides).
    func applications() async throws -> [ExpertApplication] {
        let samples = try await sample.applications()
        guard isSignedIn else { return samples }
        let snapshot = try await withDeadline(Self.timeout) {
            try await self.database.collection("users").whereField("verification", isEqualTo: "pending").getDocuments()
        }
        let real: [ExpertApplication] = snapshot.documents.compactMap { document in
            let data = document.data()
            guard let name = data["name"] as? String, let role = data["role"] as? String,
                  role == "coach" || role == "advisor" else { return nil }
            return ExpertApplication(
                id: document.documentID,
                name: name,
                kind: role == "coach" ? .fitnessCoach : .nutritionAdvisor,
                appliedAt: (data["createdAt"] as? Timestamp)?.dateValue() ?? now(),
                documents: []
            )
        }
        applicantIDs = Set(real.map(\.id))
        return real.sorted { $0.appliedAt > $1.appliedAt } + samples
    }
    func flaggedGroups() async throws -> [FlaggedGroup] { try await sample.flaggedGroups() }
    func resolveGroup(_ groupID: FlaggedGroup.ID, with action: GroupModerationAction) async throws {
        try await sample.resolveGroup(groupID, with: action)
    }
    /// A real applicant's decision is saved on their account, and they are told; a sample one stays in memory.
    func decide(_ applicationID: ExpertApplication.ID, approved: Bool, note: String) async throws {
        guard isSignedIn, applicantIDs.contains(applicationID) else {
            return try await sample.decide(applicationID, approved: approved, note: note)
        }
        var fields: [String: Any] = ["verification": approved ? "approved" : "rejected"]
        if !note.isEmpty { fields["verificationNote"] = note }
        try await withDeadline(Self.timeout) {
            try await self.database.collection("users").document(applicationID).updateData(fields)
        }
        await FirestoreNotificationSender().send(AppNotification(
            kind: .moderation,
            title: approved ? String(localized: "You're verified") : String(localized: "Application not approved"),
            message: approved
                ? String(localized: "An admin approved your expert account.")
                : (note.isEmpty ? String(localized: "An admin didn't approve your expert account.") : note),
            date: now()
        ), to: .account(applicationID))
    }

    // MARK: Reports

    func reports() async throws -> [ModerationReport] {
        guard isSignedIn else { return try await sample.reports() }
        let snapshot = try await withDeadline(Self.timeout) {
            try await self.database.collection("reports").getDocuments()
        }

        // One report per reported post or message. Groups are handled as flagged groups.
        var grouped: [String: [QueryDocumentSnapshot]] = [:]
        for document in snapshot.documents {
            let type = document.data()["targetType"] as? String
            guard type == "post" || type == "chatMessage", let target = document.data()["targetID"] as? String else { continue }
            grouped["\(type ?? ""):\(target)", default: []].append(document)
        }

        var result: [ModerationReport] = []
        var documents: [ModerationReport.ID: [DocumentReference]] = [:]
        var authors: [ModerationReport.ID: String] = [:]
        for (key, group) in grouped {
            guard let first = group.first else { continue }
            let data = first.data()
            let isPost = (data["targetType"] as? String) == "post"
            let id = Self.reportNumber(for: key)

            var authorID = data["senderID"] as? String ?? ""
            var text = data["text"] as? String ?? ""
            var postedAt = (data["createdAt"] as? Timestamp)?.dateValue() ?? now()
            if isPost, let target = data["targetID"] as? String {
                let post = try? await withDeadline(Self.timeout) {
                    try await self.database.collection("communityPosts").document(target).getDocument()
                }
                let postData = post?.data() ?? [:]
                authorID = postData["authorID"] as? String ?? authorID
                text = postData["text"] as? String ?? text
                postedAt = (postData["createdAt"] as? Timestamp)?.dateValue() ?? postedAt
            }
            let author = await user(authorID)

            let status = (data["status"] as? String).flatMap(ModerationReport.Status.init(rawValue:)) ?? .open
            result.append(ModerationReport(
                id: id,
                contentKind: isPost ? .post : .message,
                authorHandle: author.handle,
                source: isPost ? "Community feed" : "Chat",
                postedAt: postedAt,
                text: text,
                hasPhoto: false,
                reason: data["reason"] as? String ?? "",
                reporterCount: Set(group.compactMap { $0.data()["reporterID"] as? String }).count,
                aiRisk: .low,
                authorWarnings: author.warnings,
                authorJoinedAt: author.joinedAt,
                status: status,
                removalReason: (data["removalReason"] as? String).flatMap(RemovalReason.init(rawValue:))
            ))
            documents[id] = group.map(\.reference)
            authors[id] = authorID
        }
        reportDocuments = documents
        reportAuthors = authors
        return result
    }

    func resolve(_ reportID: ModerationReport.ID, with action: ModerationAction) async throws {
        try await resolve(reportID, with: action, removalReason: nil)
    }

    func resolve(_ reportID: ModerationReport.ID, with action: ModerationAction, removalReason: RemovalReason?) async throws {
        guard isSignedIn, let references = reportDocuments[reportID] else {
            return try await sample.resolve(reportID, with: action, removalReason: removalReason)
        }
        let status: ModerationReport.Status = switch action {
        case .removeContent: .removed
        case .warnAuthor: .warned
        case .dismiss: .dismissed
        case .sanctionAuthor: .sanctioned
        }
        var fields: [String: Any] = ["status": status.rawValue, "resolvedAt": Timestamp(date: now())]
        if let removalReason { fields["removalReason"] = removalReason.rawValue }
        let saved = fields
        try await withDeadline(Self.timeout) {
            for reference in references { try await reference.setData(saved, merge: true) }
            // A warning is counted on the author, so the next report shows "Previous warnings".
            if action == .warnAuthor, let author = self.reportAuthors[reportID], !author.isEmpty {
                try await self.database.collection("users").document(author)
                    .setData(["warnings": FieldValue.increment(Int64(1))], merge: true)
            }
        }
    }

    // MARK: Suspensions and bans

    func sanctions() async throws -> [UserSanction] {
        guard isSignedIn else { return try await sample.sanctions() }
        let snapshot = try await withDeadline(Self.timeout) {
            try await self.database.collection("users").whereField("sanction.kind", in: ["suspension", "ban"]).getDocuments()
        }
        var owners: [UserSanction.ID: String] = [:]
        let result = snapshot.documents.compactMap { document -> UserSanction? in
            guard let stored = document.data()["sanction"] as? [String: Any],
                  let kind = (stored["kind"] as? String).flatMap(UserSanction.Kind.init(rawValue:)),
                  let reason = (stored["reason"] as? String).flatMap(SanctionReason.init(rawValue:)),
                  let id = (stored["id"] as? String).flatMap(UUID.init(uuidString:)) else { return nil }
            let handle = Self.handle(forName: document.data()["name"] as? String ?? document.documentID)
            userIDs[handle] = document.documentID
            owners[id] = document.documentID
            return UserSanction(
                id: id,
                userHandle: handle,
                kind: kind,
                reason: reason,
                note: stored["note"] as? String ?? "",
                startedAt: (stored["startedAt"] as? Timestamp)?.dateValue() ?? now(),
                endsAt: (stored["endsAt"] as? Timestamp)?.dateValue(),
                reportID: stored["reportID"] as? Int,
                isLifted: stored["isLifted"] as? Bool ?? false
            )
        }
        sanctionOwners = owners
        return result
    }

    func save(_ sanction: UserSanction) async throws {
        guard isSignedIn else { return try await sample.save(sanction) }
        // The person is found from the report that was open, or from the handle shown earlier.
        let owner = sanction.reportID.flatMap { reportAuthors[$0] } ?? userIDs[sanction.userHandle]
        guard let owner, !owner.isEmpty else { return try await sample.save(sanction) }
        var stored: [String: Any] = [
            "id": sanction.id.uuidString,
            "kind": sanction.kind.rawValue,
            "reason": sanction.reason.rawValue,
            "note": sanction.note,
            "startedAt": Timestamp(date: sanction.startedAt),
            "isLifted": false,
        ]
        if let endsAt = sanction.endsAt { stored["endsAt"] = Timestamp(date: endsAt) }
        if let reportID = sanction.reportID { stored["reportID"] = reportID }
        let fields = ["sanction": stored]
        try await withDeadline(Self.timeout) {
            try await self.database.collection("users").document(owner).setData(fields, merge: true)
        }
        sanctionOwners[sanction.id] = owner
    }

    func lift(_ sanctionID: UserSanction.ID) async throws {
        guard isSignedIn, let owner = sanctionOwners[sanctionID] else { return try await sample.lift(sanctionID) }
        try await withDeadline(Self.timeout) {
            try await self.database.collection("users").document(owner).updateData(["sanction.isLifted": true])
        }
    }

    // MARK: For features that let people post

    /// True when the person with this Firebase user id is suspended or banned at `date`. The community
    /// and chat features check this before they save a post or a message.
    static func isSanctioned(_ userID: String, at date: Date = .now) async -> Bool {
        let document = Firestore.firestore().collection("users").document(userID)
        let snapshot = try? await withDeadline(FirebaseSessionService.timeout) { try await document.getDocument() }
        guard let stored = snapshot?.data()?["sanction"] as? [String: Any],
              (stored["isLifted"] as? Bool) != true else { return false }
        guard let endsAt = (stored["endsAt"] as? Timestamp)?.dateValue() else { return true }
        return endsAt > date
    }

    // MARK: Helpers

    /// The name, handle, warnings and join date of the person who wrote the reported content.
    private func user(_ id: String) async -> (handle: String, warnings: Int, joinedAt: Date) {
        guard !id.isEmpty else { return ("user_unknown", 0, now()) }
        let document = database.collection("users").document(id)
        let data = (try? await withDeadline(Self.timeout) { try await document.getDocument() })?.data() ?? [:]
        let handle = Self.handle(forName: data["name"] as? String ?? id)
        userIDs[handle] = id
        return (handle, data["warnings"] as? Int ?? 0, (data["createdAt"] as? Timestamp)?.dateValue() ?? now())
    }

    /// "Naser Ali" becomes "user_naserali", the way handles look in the sample reports.
    private static func handle(forName name: String) -> String {
        "user_" + name.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// A report number from the reported item, the same every time the app starts. (Swift's own
    /// hash changes on every launch.)
    private static func reportNumber(for key: String) -> Int {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in key.utf8 { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
        return Int(hash % 90_000) + 1_000
    }
}
