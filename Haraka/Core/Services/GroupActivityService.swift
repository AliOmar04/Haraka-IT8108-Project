import Foundation

/// Loads group activities and joins or leaves them. `GroupActivityStore` depends on this
/// protocol, so the in-memory mock can later be replaced by a Firestore-backed service (which
/// is also what the real-time Live Group Session, Screen 5.3, needs).
protocol GroupActivityService {
    /// Upcoming activities, soonest first.
    func activities() async throws -> [GroupActivity]

    /// Reserves a spot for the signed-in member. Returns the updated activity.
    func join(_ activityID: GroupActivity.ID) async throws -> GroupActivity

    /// Gives the member's spot back. Returns the updated activity.
    func leave(_ activityID: GroupActivity.ID) async throws -> GroupActivity
}

enum GroupActivityError: Error, Equatable {
    case notFound
    case full
}
