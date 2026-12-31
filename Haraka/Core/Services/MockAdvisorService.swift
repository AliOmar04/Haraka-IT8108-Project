import Foundation

/// In-memory advisors, clients, plans and feedback for previews, tests and sample-data runs. One
/// instance serves both roles, so a plan the sample advisor assigns shows up for the sample member.
final class MockAdvisorService: AdvisorService {
    private let userID: () -> String
    private var links: [(client: AdvisorClient, advisorID: String)]
    private var savedPlans: [AdvisorMealPlan] = []
    private var savedFeedback: [AdvisorFeedback] = []
    /// Makes every call fail, to test what happens with no internet.
    var isOffline = false

    static let sampleAdvisors = [
        NutritionAdvisor(id: MockSessionService.sampleUser(for: .advisor).id,
                         name: MockSessionService.sampleUser(for: .advisor).name, isVerified: true),
        NutritionAdvisor(id: "sample-advisor-yousef", name: "Dr. Yousef N.", isVerified: true),
    ]

    /// - Parameter userID: who is signed in, read each time it is needed (it changes with the role).
    init(userID: @escaping () -> String = { MockSessionService.sampleUser(for: .advisor).id }) {
        self.userID = userID
        links = AdvisorClient.samples.map { ($0, Self.sampleAdvisors[0].id) }
    }

    func clients() async throws -> [AdvisorClient] {
        try checkConnection()
        return links.filter { $0.advisorID == userID() }.map(\.client)
    }

    func plans() async throws -> [AdvisorMealPlan] {
        try checkConnection()
        return savedPlans.filter { $0.advisorID == userID() }.sorted { $0.createdAt > $1.createdAt }
    }

    func sentFeedback() async throws -> [AdvisorFeedback] {
        try checkConnection()
        return savedFeedback.filter { $0.advisorID == userID() }.sorted { $0.date > $1.date }
    }

    func save(_ plan: AdvisorMealPlan) async throws {
        try checkConnection()
        var plan = plan
        plan.advisorID = userID()
        savedPlans.removeAll { $0.id == plan.id }
        savedPlans.append(plan)
    }

    func deletePlan(_ id: AdvisorMealPlan.ID) async throws {
        try checkConnection()
        savedPlans.removeAll { $0.id == id }
    }

    func send(_ feedback: AdvisorFeedback) async throws {
        try checkConnection()
        var feedback = feedback
        feedback.advisorID = userID()
        savedFeedback.removeAll { $0.id == feedback.id }
        savedFeedback.append(feedback)
    }

    func advisors() async throws -> [NutritionAdvisor] {
        try checkConnection()
        return Self.sampleAdvisors
    }

    func myAdvisor() async throws -> NutritionAdvisor? {
        try checkConnection()
        guard let link = links.first(where: { $0.client.id == userID() }) else { return nil }
        return Self.sampleAdvisors.first { $0.id == link.advisorID }
    }

    func choose(_ advisor: NutritionAdvisor) async throws {
        try checkConnection()
        let id = userID()
        let known = links.first { $0.client.id == id }?.client ?? AdvisorClient.samples.first { $0.id == id }
        links.removeAll { $0.client.id == id }
        links.append((AdvisorClient(id: id, name: known?.name ?? "Member", goals: known?.goals ?? [], since: .now), advisor.id))
    }

    func leaveAdvisor() async throws {
        try checkConnection()
        links.removeAll { $0.client.id == userID() }
    }

    func updates(from advisorID: NutritionAdvisor.ID) async throws -> AdvisorUpdates {
        try checkConnection()
        let id = userID()
        return AdvisorUpdates(
            plans: savedPlans.filter { $0.clientID == id && $0.advisorID == advisorID }.sorted { $0.createdAt > $1.createdAt },
            feedback: savedFeedback.filter { $0.clientID == id && $0.advisorID == advisorID }.sorted { $0.date > $1.date }
        )
    }

    private func checkConnection() throws {
        if isOffline { throw DeadlineError() }
    }
}
