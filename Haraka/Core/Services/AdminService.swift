import Foundation

/// Data for the Admin workspace (Feature 15). `AdminStore` depends on this protocol, so the
/// sample-data mock can later be replaced by Firebase without changing the screens.
protocol AdminService {
    /// Platform numbers for the overview.
    func platformStats() async throws -> PlatformStats

    /// Every report, open or closed.
    func reports() async throws -> [ModerationReport]

    /// Every expert application, pending or decided.
    func applications() async throws -> [ExpertApplication]

    /// Groups flagged for review.
    func flaggedGroups() async throws -> [FlaggedGroup]

    /// Carries out a moderation action on a report. The content is hidden or the author warned.
    func resolve(_ reportID: ModerationReport.ID, with action: ModerationAction) async throws

    /// Like `resolve(_:with:)`, and also stores the reason sent to the author when content is removed.
    func resolve(_ reportID: ModerationReport.ID, with action: ModerationAction, removalReason: RemovalReason?) async throws

    /// Saves the admin's decision on a flagged group.
    func resolveGroup(_ groupID: FlaggedGroup.ID, with action: GroupModerationAction) async throws

    /// Suspensions and bans that were saved earlier, lifted ones included.
    func sanctions() async throws -> [UserSanction]

    /// Saves a new suspension or ban.
    func save(_ sanction: UserSanction) async throws

    /// Every account, for the Users tab.
    func users() async throws -> [AdminUser]

    /// Lifts a suspension or ban early.
    func lift(_ sanctionID: UserSanction.ID) async throws

    /// Saves the decision on an expert application. A rejection includes the note for the applicant.
    func decide(_ applicationID: ExpertApplication.ID, approved: Bool, note: String) async throws

    /// Sends a signal each time a report or expert application arrives or changes in the database,
    /// so the admin sees it without reopening the app. Nil when there is nothing live to follow.
    func changes() -> AsyncStream<Void>?
}

extension AdminService {
    func changes() -> AsyncStream<Void>? { nil }
    func resolveGroup(_ groupID: FlaggedGroup.ID, with action: GroupModerationAction) async throws {}
    func sanctions() async throws -> [UserSanction] { [] }
    func users() async throws -> [AdminUser] { [] }
    func save(_ sanction: UserSanction) async throws {}
    func lift(_ sanctionID: UserSanction.ID) async throws {}

    /// Services that don't keep the reason treat it as a plain `resolve`.
    func resolve(_ reportID: ModerationReport.ID, with action: ModerationAction, removalReason: RemovalReason?) async throws {
        try await resolve(reportID, with: action)
    }
}
