import Foundation

/// Loads group activities and joins or leaves them. `GroupActivityStore` depends on this
/// protocol, so the sample-data mock and the Firestore-backed service are interchangeable.
/// (The real-time Live Group Session, Screen 5.3, builds on the Firestore one.)
protocol GroupActivityService {
    /// Upcoming activities, soonest first.
    func activities() async throws -> [GroupActivity]

    /// The activities the signed-in member has joined, so joins survive closing the app.
    func joinedActivityIDs() async throws -> Set<GroupActivity.ID>

    /// Reserves a spot for the signed-in member. Returns the updated activity.
    func join(_ activityID: GroupActivity.ID) async throws -> GroupActivity

    /// Gives the member's spot back. Returns the updated activity.
    func leave(_ activityID: GroupActivity.ID) async throws -> GroupActivity
}

nonisolated enum GroupActivityError: Error, Equatable {
    case notFound
    case full
}
