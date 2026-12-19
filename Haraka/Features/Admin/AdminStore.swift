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
    func load() async {
        do {
            stats = try await service.platformStats()
            reports = try await service.reports()
            applications = try await service.applications()
            flaggedGroups = try await service.flaggedGroups()
            didFailToLoad = false
        } catch {
            didFailToLoad = true
        }
        hasLoaded = true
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
        guard let index = reports.firstIndex(where: { $0.id == reportID }), reports[index].status == .open else { return }
        let reason: RemovalReason? = action == .removeContent ? (removalReason ?? .other) : nil
        try await service.resolve(reportID, with: action, removalReason: reason)
        switch action {
        case .removeContent:
            reports[index].status = .removed
            reports[index].removalReason = reason
        case .warnAuthor: reports[index].status = .warned
        case .dismiss: reports[index].status = .dismissed
        }
    }

    // MARK: Verification (15.3)

    /// Approves an application. Every check on the checklist must be confirmed first.
    func approve(_ applicationID: ExpertApplication.ID, checks: Set<VerificationCheck>) async throws {
        guard VerificationRules.canApprove(checks: checks) else { throw VerificationError.checklistIncomplete }
        try await decide(applicationID, approved: true, note: "")
    }

    /// Rejects an application. The note tells the applicant what to fix, so it can't be empty.
    func reject(_ applicationID: ExpertApplication.ID, note: String) async throws {
        guard VerificationRules.canReject(note: note) else { throw VerificationError.noteRequired }
        try await decide(applicationID, approved: false, note: note.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func decide(_ applicationID: ExpertApplication.ID, approved: Bool, note: String) async throws {
        guard let index = applications.firstIndex(where: { $0.id == applicationID }),
              applications[index].status == .pending else { return }
        try await service.decide(applicationID, approved: approved, note: note)
        applications[index].status = approved ? .approved : .rejected
        applications[index].note = note
        if let expertID = applications[index].expertID {
            onExpertDecision?(expertID, approved)
        }
    }
}
