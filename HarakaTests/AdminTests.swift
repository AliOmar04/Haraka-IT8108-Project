import Foundation
import Testing
@testable import Haraka

// Unit tests for Feature 15 · Admin Moderation & Expert Verification: the numbers on the overview, the
// order of the report queue, moderation actions, and the rules for approving and rejecting experts.

@MainActor
struct AdminStoreTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func loadedStore(service: (any AdminService)? = nil) async -> AdminStore {
        let store = AdminStore(service: service ?? MockAdminService(now: { now }), now: { now })
        await store.load()
        return store
    }

    @Test func loadsTheSampleData() async {
        let store = await loadedStore()

        #expect(store.hasLoaded)
        #expect(!store.didFailToLoad)
        #expect(store.stats.totalUsers == 12_480)
        #expect(store.stats.newThisWeek == 640)
        #expect(store.stats.dailySignUps.count == 7)
        #expect(store.reports.count == 7)
        #expect(store.applications.count == 6)
        #expect(store.flaggedGroups.count == 2)
    }

    // MARK: Users tab

    @Test func everyAccountIsListedByNameWithItsStatus() async throws {
        let store = await loadedStore()

        #expect(store.users.count == SampleAdmin.users.count)
        #expect(store.users.map(\.name) == store.users.map(\.name).sorted { $0.localizedStandardCompare($1) == .orderedAscending })
        let spamKing = try #require(store.users.first { $0.handle == "user_spamking" })
        let fakeCoach = try #require(store.users.first { $0.handle == "user_fakecoach" })
        let fit99 = try #require(store.users.first { $0.handle == "user_fit99" })
        #expect(store.status(of: spamKing) == .suspended)
        #expect(store.status(of: fakeCoach) == .banned)
        #expect(store.status(of: fit99) == .active)
    }

    @Test func searchAndFilterNarrowTheUsers() async {
        let store = await loadedStore()

        #expect(store.users(matching: "SPAM", status: nil).map(\.handle) == ["user_spamking"])
        #expect(store.users(matching: "", status: .suspended).map(\.handle) == ["user_spamking"])
        #expect(store.users(matching: "", status: .banned).map(\.handle) == ["user_fakecoach"])
        #expect(store.users(matching: "spam", status: .banned).isEmpty)
        #expect(store.users(matching: "  ", status: nil).count == store.users.count)
    }

    @Test func suspendingFromTheUsersTabChangesOnlyThatAccount() async throws {
        let store = await loadedStore(service: TwinUsersAdminService())
        let first = try #require(store.users.first { $0.id == "twin-1" })
        let second = try #require(store.users.first { $0.id == "twin-2" })

        let sanction = try await store.suspend(first.handle, for: .sevenDays, reason: .spam, userID: first.id)

        #expect(sanction.userID == first.id)
        #expect(store.status(of: first) == .suspended)
        #expect(store.status(of: second) == .active, "Same name, different account")
        // The other one can still be suspended on their own.
        try await store.suspend(second.handle, for: .oneDay, reason: .spam, userID: second.id)
        #expect(store.status(of: second) == .suspended)

        try await store.lift(sanction.id)
        #expect(store.status(of: first) == .active)
    }

    @Test func overviewNumbersComeFromTheQueues() async {
        let store = await loadedStore()

        #expect(store.openReports.count == 7)
        #expect(store.highRiskCount == 3)
        #expect(store.pendingApplications.count == 6)
        #expect(store.oldestPendingDays == 2)
    }

    @Test func reportsAreOrderedByRiskThenReportersThenNewest() async {
        let store = await loadedStore()

        // High risk first (5, 4 and 3 reporters), then medium (3 and 2), then low (2 and 1).
        #expect(store.openReports.map(\.id) == [2041, 2040, 2031, 2038, 2037, 2034, 2035])
    }

    @Test func applicationsAreOrderedOldestFirst() async {
        let store = await loadedStore()

        #expect(store.pendingApplications.first?.name == "Reem A.")
        #expect(store.pendingApplications.last?.name == "Mona F.")
    }

    @Test func removingContentClosesTheReport() async throws {
        let store = await loadedStore()

        try await store.resolve(2041, with: .removeContent)

        #expect(store.report(id: 2041)?.status == .removed)
        #expect(!store.openReports.contains { $0.id == 2041 })
        #expect(store.highRiskCount == 2)
    }

    @Test func removingContentRecordsTheReasonTheAuthorIsSent() async throws {
        let store = await loadedStore()

        try await store.resolve(2041, with: .removeContent, removalReason: .misinformation)

        #expect(store.report(id: 2041)?.removalReason == .misinformation)
    }

    @Test func removingWithoutAChoiceUsesTheCommunityRulesReason() async throws {
        let store = await loadedStore()

        try await store.resolve(2041, with: .removeContent)

        #expect(store.report(id: 2041)?.removalReason == .other)
    }

    @Test func otherActionsSendNoRemovalReason() async throws {
        let store = await loadedStore()

        try await store.resolve(2038, with: .warnAuthor, removalReason: .spam)

        #expect(store.report(id: 2038)?.removalReason == nil)
    }

    @Test func everyRemovalReasonHasATitleAndAMessage() {
        for reason in RemovalReason.allCases {
            #expect(!String(localized: reason.title).isEmpty)
            #expect(!String(localized: reason.authorMessage).isEmpty)
        }
    }

    @Test func suspendingAUserSetsAnEndDateAndTheUserIsLockedOutUntilThen() async throws {
        let store = await loadedStore()
        let sanction = try await store.suspend("user_fit99", for: .sevenDays, reason: .harassment, note: "  Second warning  ", reportID: 2041)

        #expect(sanction.kind == .suspension)
        #expect(sanction.note == "Second warning")
        #expect(sanction.endsAt == sanction.startedAt.addingTimeInterval(7 * 86_400))
        #expect(store.activeSanction(for: "user_fit99")?.id == sanction.id)
        #expect(sanction.isActive(at: sanction.startedAt.addingTimeInterval(6 * 86_400)))
        #expect(!sanction.isActive(at: sanction.startedAt.addingTimeInterval(8 * 86_400)))
    }

    @Test func suspendingOrBanningFromAReportClosesThatReport() async throws {
        let store = await loadedStore()
        #expect(store.report(id: 2041)?.status == .open)

        try await store.suspend("user_fit99", for: .sevenDays, reason: .harassment, reportID: 2041)

        #expect(store.report(id: 2041)?.status == .sanctioned)
        #expect(!store.openReports.contains { $0.id == 2041 })
    }

    @Test func aSanctionWithoutAReportLeavesTheQueueAlone() async throws {
        let store = await loadedStore()
        try await store.ban("user_someone", reason: .harassment)
        #expect(store.openReports.count == 7)
    }

    @Test func aBanHasNoEndDateAndLastsUntilLifted() async throws {
        let store = await loadedStore()
        let ban = try await store.ban("user_fit99", reason: .dangerousAdvice)

        #expect(ban.kind == .ban)
        #expect(ban.endsAt == nil)
        #expect(ban.isActive(at: ban.startedAt.addingTimeInterval(365 * 86_400)))

        try await store.lift(ban.id)
        #expect(store.activeSanction(for: "user_fit99") == nil)
        #expect(store.sanctions.contains { $0.id == ban.id && $0.isLifted }, "The record stays as history")
    }

    @Test func aUserWhoIsAlreadySanctionedCannotBeSuspendedAgain() async throws {
        let store = await loadedStore()
        try await store.suspend("user_fit99", for: .oneDay, reason: .spam)

        do {
            try await store.suspend("user_fit99", for: .threeDays, reason: .spam)
            Issue.record("A second suspension should be refused")
        } catch let error as SanctionError {
            #expect(error == .alreadySanctioned)
        }
    }

    @Test func aBanReplacesARunningSuspensionButNotAnotherBan() async throws {
        let store = await loadedStore()
        let suspension = try await store.suspend("user_fit99", for: .thirtyDays, reason: .repeatedViolations)
        let ban = try await store.ban("user_fit99", reason: .repeatedViolations)

        #expect(store.activeSanction(for: "user_fit99")?.id == ban.id)
        #expect(store.sanctions.first { $0.id == suspension.id }?.isLifted == true)

        do {
            try await store.ban("user_fit99", reason: .other)
            Issue.record("A second ban should be refused")
        } catch let error as SanctionError {
            #expect(error == .alreadySanctioned)
        }
    }

    @Test func warningRemovingOrDismissingAGroupTakesItOffTheOpenList() async throws {
        let store = await loadedStore()
        #expect(store.openFlaggedGroups.count == 2)

        try await store.resolveGroup("group-deals", with: .removeGroup)
        try await store.resolveGroup("group-quickfix", with: .warnOwner)

        #expect(store.openFlaggedGroups.isEmpty)
        #expect(store.flaggedGroups.first { $0.id == "group-deals" }?.status == .removed)
        #expect(store.flaggedGroups.first { $0.id == "group-quickfix" }?.status == .warned)
    }

    @Test func aDecidedGroupCannotBeDecidedAgain() async throws {
        let store = await loadedStore()
        try await store.resolveGroup("group-deals", with: .dismiss)

        try await store.resolveGroup("group-deals", with: .removeGroup)

        #expect(store.flaggedGroups.first { $0.id == "group-deals" }?.status == .dismissed)
    }

    @Test func sampleSanctionsShowOnTheUsersTab() async {
        let store = await loadedStore()
        #expect(store.activeSanctions.map(\.userHandle) == ["user_spamking", "user_fakecoach"])
    }

    @Test func aFailedSaveDoesNotSanctionTheUser() async throws {
        let store = AdminStore(service: SanctionSaveFailingService())
        await store.load()

        do {
            try await store.ban("user_fit99", reason: .spam)
            Issue.record("The save should fail")
        } catch {}
        #expect(store.activeSanction(for: "user_fit99") == nil)
    }

    @Test func warningAndDismissingCloseTheReportToo() async throws {
        let store = await loadedStore()

        try await store.resolve(2038, with: .warnAuthor)
        try await store.resolve(2035, with: .dismiss)

        #expect(store.report(id: 2038)?.status == .warned)
        #expect(store.report(id: 2035)?.status == .dismissed)
        #expect(store.openReports.count == 5)
    }

    @Test func aClosedReportCannotBeResolvedAgain() async throws {
        let store = await loadedStore()
        try await store.resolve(2041, with: .removeContent)

        try await store.resolve(2041, with: .dismiss)

        #expect(store.report(id: 2041)?.status == .removed)
    }

    @Test func approvingNeedsEveryCheck() async throws {
        let store = await loadedStore()

        await expectVerificationFailure(.checklistIncomplete) {
            try await store.approve("application-reem", checks: [.certificateValid, .nameMatchesID])
        }
        #expect(store.application(id: "application-reem")?.status == .pending)

        try await store.approve("application-reem", checks: Set(VerificationCheck.allCases))
        #expect(store.application(id: "application-reem")?.status == .approved)
        #expect(store.pendingApplications.count == 5)
    }

    @Test func rejectingNeedsANoteAndKeepsIt() async throws {
        let store = await loadedStore()

        await expectVerificationFailure(.noteRequired) {
            try await store.reject("application-omar", note: "   ")
        }
        #expect(store.application(id: "application-omar")?.status == .pending)

        try await store.reject("application-omar", note: "  Please upload a clearer profile photo  ")
        #expect(store.application(id: "application-omar")?.status == .rejected)
        #expect(store.application(id: "application-omar")?.note == "Please upload a clearer profile photo")
    }

    @Test func decisionsTellOtherFeaturesAboutLinkedExperts() async throws {
        let store = await loadedStore()
        var decisions: [String: Bool] = [:]
        store.onExpertDecision = { decisions[$0] = $1 }

        try await store.approve("application-dana", checks: Set(VerificationCheck.allCases))
        try await store.reject("application-reem", note: "Please upload a clearer ID")

        // Both applicants have a profile in Find an Expert, so both decisions are reported.
        #expect(decisions == ["expert-dana": true, "expert-reem-a": false])
    }

    @Test func aFailedSaveLeavesTheApplicationPending() async {
        let store = await loadedStore(service: SaveFailingAdminService())

        do {
            try await store.approve("application-reem", checks: Set(VerificationCheck.allCases))
            Issue.record("The save should have failed")
        } catch {
            #expect(error is SaveFailingAdminService.SaveError)
        }
        #expect(store.application(id: "application-reem")?.status == .pending)
    }

    /// A refused read of the platform numbers (for example a rule that isn't published yet) must
    /// not hide the reports, applications and other admin screens.
    @Test func numbersThatCantBeReadDontHideTheQueues() async {
        let store = await loadedStore(service: StatsFailingAdminService())

        #expect(!store.didFailToLoad)
        #expect(store.stats == .empty)
        #expect(store.reports.count == 7)
        #expect(store.applications.count == 6)
        #expect(store.flaggedGroups.count == 2)
        #expect(!store.users.isEmpty)
    }

    @Test func failedLoadIsReported() async {
        let store = AdminStore(service: FailingAdminService(), now: { now })
        await store.load()

        #expect(store.hasLoaded)
        #expect(store.didFailToLoad)
        #expect(store.openReports.isEmpty)
    }

    // MARK: Live updates

    @Test func aNewReportAppearsWithoutReopeningTheApp() async throws {
        let service = LiveAdminService(now: now)
        let store = await loadedStore(service: service)
        let listener = Task { await store.listen() }
        defer { listener.cancel() }
        var newReport = try #require(service.storedReports.first)
        newReport.id = 9_999

        service.storedReports.append(newReport)
        await service.announceChange(until: { store.report(id: 9_999) != nil })

        #expect(store.report(id: 9_999)?.status == .open)
    }

    /// The admin's own decision changes the database, which reloads the list while the decision is
    /// still saving. The decision must still land on the report it was made for.
    @Test func aReloadWhileDecidingStillClosesTheRightReport() async throws {
        let service = LiveAdminService(now: now)
        let store = await loadedStore(service: service)
        let listener = Task { await store.listen() }
        defer { listener.cancel() }
        let target = try #require(store.openReports.first)
        let others = store.reports.filter { $0.id != target.id }
        service.whileSaving = {
            service.storedReports.reverse()
            await service.announceChange(until: { store.reports.first?.id == service.storedReports.first?.id })
        }

        try await store.resolve(target.id, with: .dismiss)

        #expect(store.report(id: target.id)?.status == .dismissed)
        for other in others { #expect(store.report(id: other.id)?.status == other.status) }
    }

    /// Runs `action` and checks that it throws the expected verification error.
    private func expectVerificationFailure(_ expected: VerificationError, _ action: () async throws -> Void) async {
        do {
            try await action()
            Issue.record("Expected \(expected) but the decision was saved")
        } catch let error as VerificationError {
            #expect(error == expected)
        } catch {
            Issue.record("Unexpected error \(error)")
        }
    }
}

@MainActor
struct VerificationRulesTests {
    private let documents = [SubmittedDocument(title: "Photo ID", detail: "Photo · 1 MB", kind: .identity)]

    @Test func approvingNeedsAllThreeChecks() {
        #expect(VerificationRules.canApprove(checks: Set(VerificationCheck.allCases), documents: documents))
        #expect(!VerificationRules.canApprove(checks: [], documents: documents))
        #expect(!VerificationRules.canApprove(checks: [.certificateValid, .nameMatchesID], documents: documents))
    }

    @Test func approvingNeedsDocuments() {
        #expect(!VerificationRules.canApprove(checks: Set(VerificationCheck.allCases), documents: []))
    }

    @Test func rejectingNeedsSomeText() {
        #expect(VerificationRules.canReject(note: "Please upload a clearer photo"))
        #expect(!VerificationRules.canReject(note: ""))
        #expect(!VerificationRules.canReject(note: " \n "))
    }

    @Test func riskLevelsAreOrdered() {
        #expect(AIRiskLevel.low < .medium)
        #expect(AIRiskLevel.medium < .high)
    }
}

/// Loads the sample data but cannot save a decision.
private final class SaveFailingAdminService: AdminService {
    struct SaveError: Error {}
    private let sample = MockAdminService(now: { Date(timeIntervalSince1970: 1_800_000_000) })

    func platformStats() async throws -> PlatformStats { try await sample.platformStats() }
    func reports() async throws -> [ModerationReport] { try await sample.reports() }
    func applications() async throws -> [ExpertApplication] { try await sample.applications() }
    func flaggedGroups() async throws -> [FlaggedGroup] { try await sample.flaggedGroups() }
    func resolve(_ reportID: ModerationReport.ID, with action: ModerationAction) async throws { throw SaveError() }
    func decide(_ applicationID: ExpertApplication.ID, approved: Bool, note: String) async throws { throw SaveError() }
}

/// The sample admin data with a live signal the test drives, like the Firestore listener.
private final class LiveAdminService: AdminService {
    private let sample: MockAdminService
    private let feed = AsyncStream.makeStream(of: Void.self)
    var storedReports: [ModerationReport]
    /// Runs in the middle of saving a decision, like a database update that arrives first.
    var whileSaving: (@MainActor () async -> Void)?

    init(now: Date) {
        sample = MockAdminService(now: { now })
        storedReports = SampleAdmin.reports(now: now)
    }

    func platformStats() async throws -> PlatformStats { try await sample.platformStats() }
    func reports() async throws -> [ModerationReport] { storedReports }
    func applications() async throws -> [ExpertApplication] { try await sample.applications() }
    func flaggedGroups() async throws -> [FlaggedGroup] { try await sample.flaggedGroups() }
    func decide(_ applicationID: ExpertApplication.ID, approved: Bool, note: String) async throws {}
    func changes() -> AsyncStream<Void>? { feed.stream }

    func resolve(_ reportID: ModerationReport.ID, with action: ModerationAction) async throws {
        await whileSaving?()
    }

    /// Signals a change, then waits until the store shows it.
    @MainActor func announceChange(until isApplied: @MainActor () -> Bool) async {
        feed.continuation.yield()
        var waited = 0
        while !isApplied(), waited < 1_000 {
            await Task.yield()
            waited += 1
        }
        #expect(isApplied(), "The store never reloaded")
    }
}

/// The sample admin data, but the platform numbers can't be read.
private final class StatsFailingAdminService: AdminService {
    struct ReadError: Error {}
    private let sample = MockAdminService(now: { Date(timeIntervalSince1970: 1_800_000_000) })

    func platformStats() async throws -> PlatformStats { throw ReadError() }
    func reports() async throws -> [ModerationReport] { try await sample.reports() }
    func applications() async throws -> [ExpertApplication] { try await sample.applications() }
    func flaggedGroups() async throws -> [FlaggedGroup] { try await sample.flaggedGroups() }
    func users() async throws -> [AdminUser] { try await sample.users() }
    func resolve(_ reportID: ModerationReport.ID, with action: ModerationAction) async throws {}
    func decide(_ applicationID: ExpertApplication.ID, approved: Bool, note: String) async throws {}
}

/// The sample admin data, with two accounts that share a name and so a handle.
private final class TwinUsersAdminService: AdminService {
    private let sample = MockAdminService(now: { Date(timeIntervalSince1970: 1_800_000_000) })

    func platformStats() async throws -> PlatformStats { try await sample.platformStats() }
    func reports() async throws -> [ModerationReport] { try await sample.reports() }
    func applications() async throws -> [ExpertApplication] { try await sample.applications() }
    func flaggedGroups() async throws -> [FlaggedGroup] { try await sample.flaggedGroups() }
    func resolve(_ reportID: ModerationReport.ID, with action: ModerationAction) async throws {}
    func decide(_ applicationID: ExpertApplication.ID, approved: Bool, note: String) async throws {}
    func users() async throws -> [AdminUser] {
        [
            AdminUser(id: "twin-1", name: "Ali", handle: "user_ali", role: .member),
            AdminUser(id: "twin-2", name: "Ali", handle: "user_ali", role: .coach),
        ]
    }
}

private final class FailingAdminService: AdminService {
    struct LoadError: Error {}

    func platformStats() async throws -> PlatformStats { throw LoadError() }
    func reports() async throws -> [ModerationReport] { throw LoadError() }
    func applications() async throws -> [ExpertApplication] { throw LoadError() }
    func flaggedGroups() async throws -> [FlaggedGroup] { throw LoadError() }
    func resolve(_ reportID: ModerationReport.ID, with action: ModerationAction) async throws { throw LoadError() }
    func decide(_ applicationID: ExpertApplication.ID, approved: Bool, note: String) async throws { throw LoadError() }
}

/// Loads the sample data but cannot save a suspension or ban.
private final class SanctionSaveFailingService: AdminService {
    struct SaveError: Error {}
    private let base = MockAdminService()

    func platformStats() async throws -> PlatformStats { try await base.platformStats() }
    func reports() async throws -> [ModerationReport] { try await base.reports() }
    func applications() async throws -> [ExpertApplication] { try await base.applications() }
    func flaggedGroups() async throws -> [FlaggedGroup] { try await base.flaggedGroups() }
    func resolve(_ reportID: ModerationReport.ID, with action: ModerationAction) async throws {}
    func decide(_ applicationID: ExpertApplication.ID, approved: Bool, note: String) async throws {}
    func save(_ sanction: UserSanction) async throws { throw SaveError() }
}
