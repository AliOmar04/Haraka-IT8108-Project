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
/// - **Flagged groups.** Reports with `targetType` "group", shown as one flagged group per group.
/// - **Expert applications.** Coach and advisor accounts: `users/{uid}.verification` is "pending" from
///   sign-up until an admin approves or rejects it.
/// - **Platform numbers.** Counted from the accounts in `users` and their `createdAt`.
///
/// Everything comes from the sample data when nobody is signed in with Firebase (the Debug role
/// picker signs in as an offline sample admin).
final class FirebaseAdminService: AdminService {
    private let sample: MockAdminService
    private let now: () -> Date

    /// What a shown report is about, so removing it removes the right post or message.
    private struct ReportTarget {
        var isPost: Bool
        var id: String
        var chatID: String?
        var text: String
    }

    /// Where each shown report and sanction came from, so a decision can be saved to the right documents.
    private var reportDocuments: [ModerationReport.ID: [DocumentReference]] = [:]
    private var reportAuthors: [ModerationReport.ID: String] = [:]
    private var reportTargets: [ModerationReport.ID: ReportTarget] = [:]
    private var groupReportDocuments: [FlaggedGroup.ID: [DocumentReference]] = [:]
    private var userIDs: [String: String] = [:]
    private var sanctionOwners: [UserSanction.ID: String] = [:]
    /// Applications that are real accounts (their id is the user id).
    private var applicantIDs: Set<ExpertApplication.ID> = []

    private var database: Firestore { Firestore.firestore() }
    private static var timeout: Duration { FirebaseSessionService.timeout }
    private var isSignedIn: Bool { Auth.auth().currentUser != nil }

    init(now: @escaping () -> Date = { .now }) {
        self.now = now
        sample = MockAdminService(now: now)
    }

    // MARK: Platform numbers

    /// Counted from the accounts in `users`: all of them, those created in the last 7 days, and
    /// those created on each day of this week (`createdAt`, saved at sign-up).
    func platformStats() async throws -> PlatformStats {
        guard isSignedIn else { return try await sample.platformStats() }
        let current = now()
        let users = database.collection("users")
        let weekAgo = Timestamp(date: current.addingTimeInterval(-7 * 86_400))
        return try await withDeadline(Self.timeout) {
            let total = try await Self.count(users)
            let new = try await Self.count(users.whereField("createdAt", isGreaterThanOrEqualTo: weekAgo))
            var days: [DailySignUps] = []
            for (weekday, day) in Self.week(containing: current) {
                // Days still to come have nobody yet, so they aren't read.
                let count = day.start > current ? 0 : try await Self.count(users
                    .whereField("createdAt", isGreaterThanOrEqualTo: Timestamp(date: day.start))
                    .whereField("createdAt", isLessThan: Timestamp(date: day.end)))
                days.append(DailySignUps(weekday: weekday, count: count))
            }
            return PlatformStats(totalUsers: total, newThisWeek: new, dailySignUps: days)
        }
    }

    // MARK: Expert applications

    /// Coach and advisor accounts, waiting ones and decided ones, newest first.
    func applications() async throws -> [ExpertApplication] {
        guard isSignedIn else { return try await sample.applications() }
        let snapshot = try await withDeadline(Self.timeout) {
            try await self.database.collection("users")
                .whereField("verification", in: ["pending", "approved", "rejected"]).getDocuments()
        }
        // Kept apart from `users`, where every member could read them. If they can't be read, the
        // applications still show, without documents.
        let uploads = try? await withDeadline(Self.timeout) {
            try await self.database.collection("verificationDocuments").getDocuments()
        }
        var uploaded: [String: [[String: Any]]] = [:]
        for document in uploads?.documents ?? [] {
            uploaded[document.documentID] = document.data()["documents"] as? [[String: Any]]
        }
        let real: [ExpertApplication] = snapshot.documents.compactMap { document in
            let data = document.data()
            guard let name = data["name"] as? String, let role = data["role"] as? String,
                  role == "coach" || role == "advisor" else { return nil }
            // The ID and certificates the expert uploaded (Cloudinary addresses).
            let documents: [SubmittedDocument] = (uploaded[document.documentID] ?? []).compactMap { stored in
                guard let title = stored["title"] as? String else { return nil }
                return SubmittedDocument(
                    title: title,
                    detail: stored["detail"] as? String ?? "",
                    kind: (stored["kind"] as? String).flatMap(SubmittedDocument.Kind.init(rawValue:)) ?? .certificate,
                    url: (stored["url"] as? String).flatMap(URL.init(string:))
                )
            }
            var status = (data["verification"] as? String).flatMap(ExpertApplication.Status.init(rawValue:)) ?? .pending
            // Rejected, then sent again: waiting for a decision once more.
            if status == .rejected,
               let sent = (data["verificationSubmittedAt"] as? Timestamp)?.dateValue(),
               sent > ((data["verificationDecidedAt"] as? Timestamp)?.dateValue() ?? .distantPast) {
                status = .pending
            }
            return ExpertApplication(
                id: document.documentID,
                name: name,
                kind: role == "coach" ? .fitnessCoach : .nutritionAdvisor,
                // When the documents were sent, else when the account was made.
                appliedAt: ((data["verificationSubmittedAt"] ?? data["createdAt"]) as? Timestamp)?.dateValue() ?? now(),
                documents: documents,
                status: status,
                note: status == .pending ? "" : data["verificationNote"] as? String ?? ""
            )
        }
        applicantIDs = Set(real.map(\.id))
        return real.sorted { $0.appliedAt > $1.appliedAt }
    }

    // MARK: Flagged groups

    /// One flagged group per reported group, with the reason from its first report.
    func flaggedGroups() async throws -> [FlaggedGroup] {
        guard isSignedIn else { return try await sample.flaggedGroups() }
        let snapshot = try await withDeadline(Self.timeout) {
            try await self.database.collection("reports").whereField("targetType", isEqualTo: "group").getDocuments()
        }
        let grouped = Dictionary(grouping: snapshot.documents) { $0.data()["targetID"] as? String ?? "" }
        var result: [FlaggedGroup] = []
        var documents: [FlaggedGroup.ID: [DocumentReference]] = [:]
        for (groupID, reports) in grouped where !groupID.isEmpty {
            guard let first = reports.first?.data() else { continue }
            let group = try? await withDeadline(Self.timeout) {
                try await self.database.collection("communityGroups").document(groupID).getDocument()
            }
            let groupData = group?.data() ?? [:]
            result.append(FlaggedGroup(
                id: groupID,
                // A removed group keeps the name saved on its reports.
                name: groupData["name"] as? String ?? first["groupName"] as? String ?? String(localized: "Deleted group"),
                reason: first["reason"] as? String ?? "",
                memberCount: groupData["memberCount"] as? Int ?? 0,
                status: (first["status"] as? String).flatMap(FlaggedGroup.Status.init(rawValue:)) ?? .open
            ))
            documents[groupID] = reports.map(\.reference)
        }
        groupReportDocuments = documents
        return result.sorted { $0.name < $1.name }
    }

    /// Saves the decision on the group's reports. Removing deletes the group for everyone; warning
    /// counts a warning on the host. The host is told either way.
    func resolveGroup(_ groupID: FlaggedGroup.ID, with action: GroupModerationAction) async throws {
        guard isSignedIn, let references = groupReportDocuments[groupID] else {
            return try await sample.resolveGroup(groupID, with: action)
        }
        let status: FlaggedGroup.Status = switch action {
        case .warnOwner: .warned
        case .removeGroup: .removed
        case .dismiss: .dismissed
        }
        let groupReference = database.collection("communityGroups").document(groupID)
        let users = database.collection("users")
        let resolvedAt = Timestamp(date: now())
        let host: (id: String, groupName: String)? = try await withDeadline(Self.timeout) {
            let group = try? await groupReference.getDocument().data(as: CommunityGroup.self)
            var fields: [String: Any] = ["status": status.rawValue, "resolvedAt": resolvedAt]
            if let group { fields["groupName"] = group.name }
            let saved = fields
            for reference in references { try await reference.setData(saved, merge: true) }
            let hostID = group?.members.first { $0.isHost }?.id
            switch action {
            case .removeGroup:
                try await groupReference.delete()
            case .warnOwner:
                if let hostID {
                    try await users.document(hostID).setData(["warnings": FieldValue.increment(Int64(1))], merge: true)
                }
            case .dismiss:
                break
            }
            guard let group, let hostID else { return nil }
            return (hostID, group.name)
        }
        guard let host, action != .dismiss else { return }
        await FirestoreNotificationSender().send(AppNotification(
            kind: .moderation,
            title: action == .removeGroup ? String(localized: "Group removed") : String(localized: "Your group was reported"),
            message: action == .removeGroup
                ? String(localized: "An admin removed \(host.groupName) because it breaks the community rules.")
                : String(localized: "An admin asked you to make sure \(host.groupName) follows the community rules."),
            date: now()
        ), to: .account(host.id))
    }

    // MARK: Live updates

    /// A signal whenever a report or a waiting application is added or changes.
    func changes() -> AsyncStream<Void>? {
        guard isSignedIn else { return nil }
        let reports = database.collection("reports")
        // Every coach and advisor, so new uploads and re-sent applications show up too.
        let applicants = database.collection("users").whereField("role", in: ["coach", "advisor"])
        return AsyncStream { continuation in
            // Each listener first sends what is already there, which the admin has just loaded.
            var reportsStarted = false
            var applicantsStarted = false
            let reportsListener = reports.addSnapshotListener { snapshot, _ in
                guard snapshot != nil else { return }
                if reportsStarted { continuation.yield() } else { reportsStarted = true }
            }
            let applicantsListener = applicants.addSnapshotListener { snapshot, _ in
                guard snapshot != nil else { return }
                if applicantsStarted { continuation.yield() } else { applicantsStarted = true }
            }
            continuation.onTermination = { _ in
                reportsListener.remove()
                applicantsListener.remove()
            }
        }
    }
    /// A real applicant's decision is saved on their account, and they are told; a sample one stays in memory.
    func decide(_ applicationID: ExpertApplication.ID, approved: Bool, note: String) async throws {
        guard isSignedIn, applicantIDs.contains(applicationID) else {
            return try await sample.decide(applicationID, approved: approved, note: note)
        }
        var fields: [String: Any] = [
            "verification": approved ? "approved" : "rejected",
            "verificationDecidedAt": Timestamp(date: now()),
        ]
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
        var targets: [ModerationReport.ID: ReportTarget] = [:]
        for (key, group) in grouped {
            // A post handled before can be reported again: the newest report still waiting decides
            // what is shown, so a new report never hides behind an old decision.
            let newestFirst = group.sorted {
                (($0.data()["createdAt"] as? Timestamp)?.dateValue() ?? .distantPast)
                    > (($1.data()["createdAt"] as? Timestamp)?.dateValue() ?? .distantPast)
            }
            let waiting = newestFirst.filter { $0.data()["status"] == nil }
            guard let first = waiting.first ?? newestFirst.first else { continue }
            let data = first.data()
            let isPost = (data["targetType"] as? String) == "post"
            let id = Self.reportNumber(for: key)

            var authorID = data["senderID"] as? String ?? ""
            var text = data["text"] as? String ?? ""
            var postedAt = (data["createdAt"] as? Timestamp)?.dateValue() ?? now()
            var photoURLs: [URL] = []
            if isPost, let target = data["targetID"] as? String {
                let post = try? await withDeadline(Self.timeout) {
                    try await self.database.collection("communityPosts").document(target).getDocument()
                }
                let postData = post?.data() ?? [:]
                authorID = postData["authorID"] as? String ?? authorID
                text = postData["text"] as? String ?? text
                postedAt = (postData["createdAt"] as? Timestamp)?.dateValue() ?? postedAt
                photoURLs = (postData["photoURLs"] as? [String] ?? []).compactMap(URL.init(string:))
            }
            let author = await user(authorID)

            let status: ModerationReport.Status = waiting.isEmpty
                ? (data["status"] as? String).flatMap(ModerationReport.Status.init(rawValue:)) ?? .open
                : .open
            result.append(ModerationReport(
                id: id,
                contentKind: isPost ? .post : .message,
                authorHandle: author.handle,
                source: isPost ? "Community feed" : "Chat",
                postedAt: postedAt,
                text: text,
                hasPhoto: !photoURLs.isEmpty,
                photoURLs: photoURLs.isEmpty ? nil : photoURLs,
                reason: data["reason"] as? String ?? "",
                reporterCount: Set((waiting.isEmpty ? group : waiting).compactMap { $0.data()["reporterID"] as? String }).count,
                aiRisk: .low,
                authorWarnings: author.warnings,
                authorJoinedAt: author.joinedAt,
                status: status,
                removalReason: (data["removalReason"] as? String).flatMap(RemovalReason.init(rawValue:))
            ))
            documents[id] = group.map(\.reference)
            authors[id] = authorID
            targets[id] = ReportTarget(
                isPost: isPost, id: data["targetID"] as? String ?? "", chatID: data["chatID"] as? String, text: text
            )
        }
        reportDocuments = documents
        reportAuthors = authors
        reportTargets = targets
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
        let target = reportTargets[reportID]
        if action == .removeContent, let target {
            // The post or message is about to go, so the report keeps its words and author as history.
            fields["text"] = target.text
            fields["senderID"] = reportAuthors[reportID] ?? ""
        }
        let saved = fields
        try await withDeadline(Self.timeout) {
            for reference in references { try await reference.setData(saved, merge: true) }
            if action == .removeContent, let target { try await self.remove(target) }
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
                isLifted: stored["isLifted"] as? Bool ?? false,
                userID: document.documentID
            )
        }
        sanctionOwners = owners
        return result
    }

    func save(_ sanction: UserSanction) async throws {
        guard isSignedIn else { return try await sample.save(sanction) }
        // The account chosen on the Users tab, else the author of the report that was open, else
        // the person with that handle.
        let owner = sanction.userID ?? sanction.reportID.flatMap { reportAuthors[$0] } ?? userIDs[sanction.userHandle]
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

    // MARK: Accounts

    /// Every account in `users`, with its name and role, for the Users tab.
    func users() async throws -> [AdminUser] {
        guard isSignedIn else { return try await sample.users() }
        let snapshot = try await withDeadline(Self.timeout) {
            try await self.database.collection("users").getDocuments()
        }
        return snapshot.documents.map { document in
            let data = document.data()
            let name = data["name"] as? String ?? String(localized: "No name")
            let handle = Self.handle(forName: data["name"] as? String ?? document.documentID)
            userIDs[handle] = document.documentID
            return AdminUser(
                id: document.documentID,
                name: name,
                handle: handle,
                role: (data["role"] as? String).flatMap(UserRole.init(rawValue:)) ?? .member
            )
        }
    }

    // MARK: For features that let people post

    /// True when the person with this Firebase user id is suspended or banned at `date`. The community
    /// and chat features check this before they save a post or a message.
    /// - Parameter source: `.cache` answers straight away from what the phone already knows.
    static func isSanctioned(_ userID: String, at date: Date = .now, source: FirestoreSource = .default) async -> Bool {
        let document = Firestore.firestore().collection("users").document(userID)
        let snapshot = try? await withDeadline(FirebaseSessionService.timeout) { try await document.getDocument(source: source) }
        guard let stored = snapshot?.data()?["sanction"] as? [String: Any],
              (stored["isLifted"] as? Bool) != true else { return false }
        guard let endsAt = (stored["endsAt"] as? Timestamp)?.dateValue() else { return true }
        return endsAt > date
    }

    // MARK: Helpers

    /// Takes reported content down for everyone. A post is deleted. A message is marked removed, the
    /// way its sender removes it, and the chat's pinned banner and inbox preview stop showing it.
    private func remove(_ target: ReportTarget) async throws {
        guard !target.id.isEmpty else { return }
        if target.isPost {
            let post = database.collection("communityPosts").document(target.id)
            // Noted for its author, or their app would post a shared workout again by itself.
            if let author = try? await post.getDocument().get("authorID") as? String, !author.isEmpty {
                try? await database.collection("members").document(author)
                    .collection("deletedPosts").document(target.id)
                    .setData(["deletedAt": Timestamp(date: .now)])
            }
            try await post.delete()
            return
        }
        guard let chatID = target.chatID, !chatID.isEmpty else { return }
        let chatReference = database.collection("chats").document(chatID)
        let messageReference = chatReference.collection("messages").document(target.id)
        let batch = database.batch()
        batch.updateData(["isRemoved": true], forDocument: messageReference)
        if let chat = try? await chatReference.getDocument().data(as: ChatConversation.self),
           let message = try? await messageReference.getDocument().data(as: ChatMessage.self) {
            var chatChanges: [String: Any] = [:]
            if ChatLogic.isPinned(message, in: chat) { chatChanges["pinned"] = FieldValue.delete() }
            if ChatLogic.isLatest(message, in: chat) { chatChanges["lastText"] = String(localized: "Message removed") }
            if !chatChanges.isEmpty { batch.updateData(chatChanges, forDocument: chatReference) }
        }
        try await batch.commit()
    }

    /// How many documents match, counted on the server without downloading them.
    private static func count(_ query: Query) async throws -> Int {
        try await query.count.getAggregation(source: .server).count.intValue
    }

    /// Monday to Sunday of the week that contains `date`, numbered 1 to 7, in the phone's time zone.
    private static func week(containing date: Date) -> [(weekday: Int, day: DateInterval)] {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        guard let monday = calendar.dateInterval(of: .weekOfYear, for: date)?.start else { return [] }
        return (0..<7).compactMap { offset in
            guard let start = calendar.date(byAdding: .day, value: offset, to: monday),
                  let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
            return (offset + 1, DateInterval(start: start, end: end))
        }
    }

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
