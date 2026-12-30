import Foundation

/// A Haraka AI week plan (Feature 2) a member sent to their coach, and whether the coach approved it.
struct PlanReview: Identifiable, Hashable, Sendable, Codable {
    enum Status: String, Hashable, Sendable, Codable {
        case sent
        case approved
    }

    var plan: WeeklyPlan
    var memberID: String
    var memberName: String
    var coachID: Expert.ID
    var sentAt: Date
    var status: Status = .sent

    /// One review for each plan, so approving never approves a newer plan the coach hasn't seen.
    var id: UUID { plan.id }
}
