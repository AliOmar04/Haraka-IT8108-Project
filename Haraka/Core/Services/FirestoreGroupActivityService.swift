import FirebaseFirestore
import Foundation

/// Group activities stored in Firestore, so every phone sees the same activities and spots.
///
/// Layout in the database:
/// - `groupActivities/{activityID}`: the activity itself (title, time, place, route, spots…).
/// - `groupActivities/{activityID}/participants/{memberID}`: who joined. The Live Group Session
///   (Screen 5.3) listens to this to know who is in the session.
/// - `members/{memberID}/joinedActivities/{activityID}`: the activities a member joined, so
///   "Joined" survives closing the app.
///
/// `memberID` is the signed-in user's id (`AppState.currentUser.id`). It is a placeholder string
/// until real sign-in (Feature 1) exists, and becomes the Firebase user id without changes here.
final class FirestoreGroupActivityService: GroupActivityService {

    private let database: Firestore
    private let memberID: () -> String
    private let now: () -> Date

    /// - Parameters:
    ///   - memberID: the signed-in member's id, read each time it is needed (it changes on sign-in).
    ///   - now: the current date (injectable for tests).
    init(
        database: Firestore = .firestore(),
        memberID: @escaping () -> String,
        now: @escaping () -> Date = { .now }
    ) {
        self.database = database
        self.memberID = memberID
        self.now = now
    }

    private var activitiesCollection: CollectionReference {
        database.collection("groupActivities")
    }

    private func joinedCollection(for member: String) -> CollectionReference {
        database.collection("members").document(member).collection("joinedActivities")
    }

    // MARK: GroupActivityService

    func activities() async throws -> [GroupActivity] {
        var all = try await fetchActivities()

        // The sample activities have fixed start times from when they were written. When fewer
        // than three are still to come, write fresh ones, so there is always something to join.
        if upcoming(all).count < Self.minimumUpcoming {
            try await seedSampleActivities()
            all = try await fetchActivities()
        }
        return upcoming(all).sorted { $0.startDate < $1.startDate }
    }

    func joinedActivityIDs() async throws -> Set<GroupActivity.ID> {
        let snapshot = try await joinedCollection(for: memberID()).getDocuments()
        return Set(snapshot.documents.map(\.documentID))
    }

    func join(_ activityID: GroupActivity.ID) async throws -> GroupActivity {
        let activityRef = activitiesCollection.document(activityID)
        let activity = try await fetchActivity(activityRef)

        let member = memberID()
        let joinedRef = joinedCollection(for: member).document(activityID)
        // Already joined: nothing to do, so a spot is never taken twice.
        if try await joinedRef.getDocument().exists { return activity }
        guard !activity.isFull else { throw GroupActivityError.full }

        // One batch: the spot, the participant and the member's own list change together or not at all.
        let batch = database.batch()
        batch.setData(
            ["memberID": member, "joinedAt": Timestamp(date: now())],
            forDocument: activityRef.collection("participants").document(member)
        )
        batch.setData(["joinedAt": Timestamp(date: now())], forDocument: joinedRef)
        batch.updateData(["participantCount": FieldValue.increment(Int64(1))], forDocument: activityRef)
        try await batch.commit()

        var updated = activity
        updated.participantCount += 1
        return updated
    }

    func leave(_ activityID: GroupActivity.ID) async throws -> GroupActivity {
        let activityRef = activitiesCollection.document(activityID)
        let activity = try await fetchActivity(activityRef)

        let member = memberID()
        let joinedRef = joinedCollection(for: member).document(activityID)
        // Not joined: nothing to give back.
        guard try await joinedRef.getDocument().exists else { return activity }

        let batch = database.batch()
        batch.deleteDocument(activityRef.collection("participants").document(member))
        batch.deleteDocument(joinedRef)
        batch.updateData(["participantCount": FieldValue.increment(Int64(-1))], forDocument: activityRef)
        try await batch.commit()

        var updated = activity
        updated.participantCount = max(updated.participantCount - 1, 0)
        return updated
    }

    // MARK: Helpers

    /// Fewest upcoming activities the app wants to show before it writes new sample ones.
    private static let minimumUpcoming = 3

    private func fetchActivities() async throws -> [GroupActivity] {
        let snapshot = try await activitiesCollection.getDocuments()
        // A document that doesn't match the model (e.g. edited by hand) is skipped, not fatal.
        return snapshot.documents.compactMap { try? $0.data(as: GroupActivity.self) }
    }

    private func fetchActivity(_ reference: DocumentReference) async throws -> GroupActivity {
        let snapshot = try await reference.getDocument()
        guard snapshot.exists, let activity = try? snapshot.data(as: GroupActivity.self) else {
            throw GroupActivityError.notFound
        }
        return activity
    }

    /// Activities that haven't ended: started less than an hour ago, or still to come.
    private func upcoming(_ activities: [GroupActivity]) -> [GroupActivity] {
        let cutoff = now().addingTimeInterval(-3600)
        return activities.filter { $0.startDate > cutoff }
    }

    /// Writes the sample activities (with start times relative to now) and clears the member's
    /// own joins for them, because the fresh activities start with their original spots.
    private func seedSampleActivities() async throws {
        let samples = SampleGroupActivities.activities(around: now())
        let member = memberID()
        let batch = database.batch()
        for activity in samples {
            try batch.setData(from: activity, forDocument: activitiesCollection.document(activity.id))
            batch.deleteDocument(joinedCollection(for: member).document(activity.id))
        }
        try await batch.commit()
    }
}
