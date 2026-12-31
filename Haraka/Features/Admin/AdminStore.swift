import Foundation
import Observation

/// Shared data for the Admin workspace (Feature 15): platform numbers, the report queue and the expert
/// applications. Created once in `HarakaApp` and injected with `.environment(_:)`, so the Overview,
/// Reports and Verify tabs show the same queues.
@Observable
final class AdminStore {
    private(set) var stats: PlatformStats = .empty
    private(set) var reports: [ModerationReport] = []
    private(set) var applications: [ExpertApplication] = []
    private(set) var flaggedGroups: [FlaggedGroup] = []
    /// Every suspension and ban, newest first. Lifted and finished ones stay as history.
    private(set) var sanctions: [UserSanction] = []
    /// Every account, by name, for the Users tab.
    private(set) var users: [AdminUser] = []
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false

    /// Called after an application is approved or rejected, so other features can react. Find an
    /// Expert (Feature 14) uses it to show or hide the expert. Set by the Admin tab view.
    @ObservationIgnored var onExpertDecision: ((Expert.ID, Bool) -> Void)?

    @ObservationIgnored private let service: any AdminService
    @ObservationIgnored private let now: () -> Date

    /// - Parameters:
    ///   - service: where the data comes from.
    ///   - now: the current time, injectable so tests can pin "days waiting".
    init(service: any AdminService = MockAdminService(), now: @escaping () -> Date = { .now }) {
        self.service = service
        self.now = now
    }

    /// Loads everything from the service. Safe to call again, e.g. to retry after a failure.
    ///
    /// Only the queues the admin works through (reports, applications, suspensions and bans) make
    /// the load fail. The numbers, flagged groups and the account list keep what they had if
    /// they can't be read, so one refused read doesn't hide every admin screen.
    func load() async {
        // A live update, a pull to refresh and opening a tab can load at the same time. Only the
        // newest load is kept, so an older, slower one never puts back a list without a new report.
        loadCount += 1
        let thisLoad = loadCount
        do {
            let reports = try await service.reports()
            let applications = try await service.applications()
            let sanctions = try await service.sanctions().sorted { $0.startedAt > $1.startedAt }
            guard thisLoad == loadCount else { return }
            self.reports = reports
            self.applications = applications
            self.sanctions = sanctions
            didFailToLoad = false
        } catch {
            guard thisLoad == loadCount else { return }
            didFailToLoad = true
        }
        let stats = try? await service.platformStats()
        let groups = try? await service.flaggedGroups()
        let users = try? await service.users()
        guard thisLoad == loadCount else { return }
        if let stats { self.stats = stats }
        if let groups { flaggedGroups = groups }
        if let users {
            self.users = users.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
        hasLoaded = true
    }

    @ObservationIgnored private var loadCount = 0

    /// Loads again each time a report or application changes in the database, until the task is
    /// cancelled. Returns straight away when there is nothing live to follow (sample data).
    func listen() async {
        guard let changes = service.changes() else { return }
        for await _ in changes { await load() }
    }

    // MARK: Lookups

    func report(id: ModerationReport.ID) -> ModerationReport? {
        reports.first { $0.id == id }
    }

    func application(id: ExpertApplication.ID) -> ExpertApplication? {
        applications.first { $0.id == id }
    }

    // MARK: Overview numbers (15.1)

    /// Reports that still need a decision, riskiest first: AI risk, then number of reporters, then newest.
    var openReports: [ModerationReport] {
        reports
            .filter { $0.status == .open }
            .sorted { lhs, rhs in
                if lhs.aiRisk != rhs.aiRisk { return lhs.aiRisk > rhs.aiRisk }
                if lhs.reporterCount != rhs.reporterCount { return lhs.reporterCount > rhs.reporterCount }
                return lhs.id > rhs.id
            }
    }

    /// Open reports the AI marked high-risk.
    var highRiskCount: Int {
        openReports.filter { $0.aiRisk == .high }.count
    }

    /// Applications still waiting for a decision, oldest first.
    var pendingApplications: [ExpertApplication] {
        applications
            .filter { $0.status == .pending }
            .sorted { $0.appliedAt < $1.appliedAt }
    }

    /// How many whole days the oldest pending application has waited, or `nil` if none is waiting.
    var oldestPendingDays: Int? {
        guard let oldest = pendingApplications.first else { return nil }
        return max(0, Int(now().timeIntervalSince(oldest.appliedAt) / 86_400))
    }

    // MARK: Moderation (15.2)

    /// Carries out a moderation action on an open report, which then leaves the queue. Removing
    /// content sends the author a reason: the admin's choice, or "breaks the community rules".
    func resolve(_ reportID: ModerationReport.ID, with action: ModerationAction, removalReason: RemovalReason? = nil) async throws {
        guard reports.first(where: { $0.id == reportID })?.status == .open else { return }
        let reason: RemovalReason? = action == .removeContent ? (removalReason ?? .other) : nil
        try await service.resolve(reportID, with: action, removalReason: reason)
        // A live update may have reloaded the list while saving, so find the report again.
        guard let index = reports.firstIndex(where: { $0.id == reportID }) else { return }
        switch action {
        case .removeContent:
            reports[index].status = .removed
            reports[index].removalReason = reason
        case .warnAuthor: reports[index].status = .warned
        case .dismiss: reports[index].status = .dismissed
        case .sanctionAuthor: reports[index].status = .sanctioned
        }
    }

    /// Suspending or banning the author from a report settles that report, so it leaves the queue.
    private func closeReportAfterSanction(_ reportID: ModerationReport.ID?) async {
        guard let reportID, reports.first(where: { $0.id == reportID })?.status == .open else { return }
        try? await service.resolve(reportID, with: .sanctionAuthor, removalReason: nil)
        guard let index = reports.firstIndex(where: { $0.id == reportID }) else { return }
        reports[index].status = .sanctioned
    }

    // MARK: Flagged groups

    /// Flagged groups that still need a decision.
    var openFlaggedGroups: [FlaggedGroup] {
        flaggedGroups.filter { $0.status == .open }
    }

    /// Warns the owner, removes the group or dismisses the flag. The group then leaves the open list.
    func resolveGroup(_ groupID: FlaggedGroup.ID, with action: GroupModerationAction) async throws {
        guard flaggedGroups.first(where: { $0.id == groupID })?.status == .open else { return }
        try await service.resolveGroup(groupID, with: action)
        // A live update may have reloaded the list while saving, so find the group again.
        guard let index = flaggedGroups.firstIndex(where: { $0.id == groupID }) else { return }
        switch action {
        case .warnOwner: flaggedGroups[index].status = .warned
        case .removeGroup: flaggedGroups[index].status = .removed
        case .dismiss: flaggedGroups[index].status = .dismissed
        }
    }

    // MARK: Suspensions and bans (15.2, 15.4)

    /// Suspensions and bans that are in force now, newest first.
    var activeSanctions: [UserSanction] {
        let current = now()
        return sanctions.filter { $0.isActive(at: current) }
    }

    /// The suspension or ban in force on this user, if any.
    func activeSanction(for userHandle: String) -> UserSanction? {
        activeSanctions.first { $0.userHandle == userHandle }
    }

    /// The suspension or ban in force on this account. Matched by account id when the decision has
    /// one, so two people with the same name are kept apart.
    func activeSanction(for user: AdminUser) -> UserSanction? {
        activeSanctions.first { sanction in
            if let userID = sanction.userID { return userID == user.id }
            return sanction.userHandle == user.handle
        }
    }

    func status(of user: AdminUser) -> AdminUserStatus {
        switch activeSanction(for: user)?.kind {
        case .ban: .banned
        case .suspension: .suspended
        case nil: .active
        }
    }

    /// The accounts on the Users tab: those whose name or handle contains `search` (ignoring case
    /// and accents), and with this status when one is chosen.
    func users(matching search: String, status: AdminUserStatus?) -> [AdminUser] {
        let search = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return users.filter { user in
            (search.isEmpty || user.name.localizedStandardContains(search) || user.handle.localizedStandardContains(search))
                && (status == nil || self.status(of: user) == status)
        }
    }

    /// Suspends a user for a set number of days. The user is told the reason.
    @discardableResult
    func suspend(
        _ userHandle: String,
        for duration: SuspensionDuration,
        reason: SanctionReason,
        note: String = "",
        reportID: ModerationReport.ID? = nil,
        userID: String? = nil
    ) async throws -> UserSanction {
        guard current(userHandle, userID: userID) == nil else { throw SanctionError.alreadySanctioned }
        let start = now()
        let sanction = UserSanction(
            userHandle: userHandle, kind: .suspension, reason: reason,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            startedAt: start, endsAt: start.addingTimeInterval(TimeInterval(duration.days) * 86_400),
            reportID: reportID, userID: userID
        )
        try await service.save(sanction)
        sanctions.insert(sanction, at: 0)
        await closeReportAfterSanction(reportID)
        return sanction
    }

    /// Bans a user until an admin lifts it. A ban replaces a suspension that is still running.
    @discardableResult
    func ban(
        _ userHandle: String,
        reason: SanctionReason,
        note: String = "",
        reportID: ModerationReport.ID? = nil,
        userID: String? = nil
    ) async throws -> UserSanction {
        if let current = current(userHandle, userID: userID) {
            guard current.kind == .suspension else { throw SanctionError.alreadySanctioned }
            try await lift(current.id)
        }
        let sanction = UserSanction(
            userHandle: userHandle, kind: .ban, reason: reason,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            startedAt: now(), endsAt: nil, reportID: reportID, userID: userID
        )
        try await service.save(sanction)
        sanctions.insert(sanction, at: 0)
        await closeReportAfterSanction(reportID)
        return sanction
    }

    /// The decision in force on the person: found by account id when there is one, else by handle.
    private func current(_ userHandle: String, userID: String?) -> UserSanction? {
        if let userID, let user = users.first(where: { $0.id == userID }) { return activeSanction(for: user) }
        return activeSanction(for: userHandle)
    }

    /// Ends a suspension or ban early. The record stays as history.
    func lift(_ sanctionID: UserSanction.ID) async throws {
        guard sanctions.first(where: { $0.id == sanctionID })?.isLifted == false else { return }
        try await service.lift(sanctionID)
        guard let index = sanctions.firstIndex(where: { $0.id == sanctionID }) else { return }
        sanctions[index].isLifted = true
    }

    // MARK: Verification (15.3)

    /// Approves an application. Every check on the checklist must be confirmed first.
    func approve(_ applicationID: ExpertApplication.ID, checks: Set<VerificationCheck>) async throws {
        let documents = application(id: applicationID)?.documents ?? []
        guard VerificationRules.canApprove(checks: checks, documents: documents) else { throw VerificationError.checklistIncomplete }
        try await decide(applicationID, approved: true, note: "")
    }

    /// Rejects an application. The note tells the applicant what to fix, so it can't be empty.
    func reject(_ applicationID: ExpertApplication.ID, note: String) async throws {
        guard VerificationRules.canReject(note: note) else { throw VerificationError.noteRequired }
        try await decide(applicationID, approved: false, note: note.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func decide(_ applicationID: ExpertApplication.ID, approved: Bool, note: String) async throws {
        guard let application = applications.first(where: { $0.id == applicationID }),
              application.status == .pending else { return }
        try await service.decide(applicationID, approved: approved, note: note)
        // A live update may have reloaded the list while saving, so find the application again.
        if let index = applications.firstIndex(where: { $0.id == applicationID }) {
            applications[index].status = approved ? .approved : .rejected
            applications[index].note = note
        }
        if let expertID = application.expertID {
            onExpertDecision?(expertID, approved)
        }
    }
}
