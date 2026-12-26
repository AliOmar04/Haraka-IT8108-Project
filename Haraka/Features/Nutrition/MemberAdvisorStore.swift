import Foundation
import Observation

/// The member's side of the Nutrition Advisor Hub (Feature 8): the advisor they chose, and the plans
/// and feedback that advisor sent. Created in `HarakaApp` and injected with `.environment(_:)`.
@Observable
final class MemberAdvisorStore {
    private(set) var advisor: NutritionAdvisor?
    private(set) var updates = AdvisorUpdates()
    /// Everyone the member can choose. Loaded when the list is opened.
    private(set) var advisors: [NutritionAdvisor] = []
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false

    @ObservationIgnored private let service: any AdvisorService

    init(service: any AdvisorService = MockAdvisorService(userID: { MockSessionService.sampleUser(for: .member).id })) {
        self.service = service
    }

    /// Loads the member's advisor and what they sent. Safe to call again, to see something new.
    func load() async {
        do {
            let current = try await service.myAdvisor()
            updates = if let current { try await service.updates(from: current.id) } else { AdvisorUpdates() }
            advisor = current
            didFailToLoad = false
        } catch {
            didFailToLoad = true
        }
        hasLoaded = true
    }

    func loadAdvisors() async throws {
        advisors = try await service.advisors()
    }

    /// Shares the diary with this advisor.
    func choose(_ advisor: NutritionAdvisor) async throws {
        try await service.choose(advisor)
        self.advisor = advisor
        updates = AdvisorUpdates()
        await load()
    }

    /// Stops sharing the diary.
    func leaveAdvisor() async throws {
        try await service.leaveAdvisor()
        advisor = nil
        updates = AdvisorUpdates()
    }
}
