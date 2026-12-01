import Foundation

/// The rules for taking and giving back a spot in a group activity, kept apart from Firestore so
/// they can be tested. `FirestoreGroupActivityService` applies them inside a database transaction.
nonisolated enum ActivitySpots {

    /// The participant count after a member joins. Joining twice changes nothing; joining a full
    /// activity throws `GroupActivityError.full`.
    static func afterJoining(count: Int, capacity: Int, alreadyJoined: Bool) throws -> Int {
        if alreadyJoined { return count }
        guard count < capacity else { throw GroupActivityError.full }
        return count + 1
    }

    /// The participant count after a member leaves. Leaving an activity the member never joined
    /// changes nothing, and the count never goes below zero.
    static func afterLeaving(count: Int, wasJoined: Bool) -> Int {
        guard wasJoined else { return count }
        return max(count - 1, 0)
    }
}
