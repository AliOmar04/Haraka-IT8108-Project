import Foundation

/// Connects members with their nutrition advisor (Feature 8): who advises whom, meal plans and feedback.
/// The stores depend on this protocol, so the in-memory mock and the Firestore-backed service are
/// interchangeable.
///
/// The member chooses the advisor, never the other way round, so nobody can read a member's meals
/// without being chosen. A member has one advisor at a time.
protocol AdvisorService {
    // MARK: For the advisor

    /// The members who chose the signed-in advisor.
    func clients() async throws -> [AdvisorClient]

    /// The signed-in advisor's meal plans, newest first.
    func plans() async throws -> [AdvisorMealPlan]

    /// The feedback the signed-in advisor has sent, newest first.
    func sentFeedback() async throws -> [AdvisorFeedback]

    /// Saves a meal plan, replacing it if it is already there.
    func save(_ plan: AdvisorMealPlan) async throws

    func deletePlan(_ id: AdvisorMealPlan.ID) async throws

    func send(_ feedback: AdvisorFeedback) async throws

    // MARK: For the member

    /// The advisors a member can choose from, by name.
    func advisors() async throws -> [NutritionAdvisor]

    /// The signed-in member's advisor, or `nil` if they haven't chosen one.
    func myAdvisor() async throws -> NutritionAdvisor?

    /// Shares the member's diary with this advisor, instead of the one they had before.
    func choose(_ advisor: NutritionAdvisor) async throws

    /// Stops sharing the diary.
    func leaveAdvisor() async throws

    /// What this advisor sent to the signed-in member, newest first.
    func updates(from advisorID: NutritionAdvisor.ID) async throws -> AdvisorUpdates
}
