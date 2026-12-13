@preconcurrency import FirebaseFirestore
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
/// `memberID` is this phone's member id (`DeviceMemberID`) until real sign-in (Feature 1) exists,
/// and then the Firebase user id. Nothing else in this file has to change.
final class FirestoreGroupActivityService: GroupActivityService {

    private let database: Firestore
    private let memberID: () -> String
    private let now: () -> Date
    private let timeout: Duration

    /// - Parameters:
    ///   - memberID: the member's id, read each time it is needed (it changes on sign-in).
    ///   - now: the current date (injectable for tests).
    ///   - timeout: how long to wait for the database before giving up (e.g. no internet).
    init(
        database: Firestore = .firestore(),
        memberID: @escaping () -> String,
        now: @escaping () -> Date = { .now },
        timeout: Duration = .seconds(10)
    ) {
        self.database = database
        self.memberID = memberID
        self.now = now
        self.timeout = timeout
    }

    private var activitiesCollection: CollectionReference {
        database.collection("groupActivities")
    }

    private func joinedCollection(for member: String) -> CollectionReference {
        database.collection("members").document(member).collection("joinedActivities")
    }

    // MARK: GroupActivityService

    func activities() async throws -> [GroupActivity] {
        try await withDeadline(timeout) { [self] in
            var all = try await fetchActivities()

            // The sample activities start at fixed times. When fewer than three are still to
            // come, add a fresh set, so there is always something to join.
            if upcoming(all).count < Self.minimumUpcoming {
                try await seedSampleActivities()
                all = try await fetchActivities()
            }
            return upcoming(all).sorted { $0.startDate < $1.startDate }
        }
    }

    func joinedActivityIDs() async throws -> Set<GroupActivity.ID> {
        try await withDeadline(timeout) { [self] in
            let snapshot = try await joinedCollection(for: memberID()).getDocuments()
            return Set(snapshot.documents.map(\.documentID))
        }
    }

    func join(_ activityID: GroupActivity.ID) async throws -> GroupActivity {
        try await change(activityID, joining: true)
    }

    func leave(_ activityID: GroupActivity.ID) async throws -> GroupActivity {
        try await change(activityID, joining: false)
    }

    // MARK: Joining and leaving

    /// Takes or gives back a spot. The count is read, checked and written in one transaction, and
    /// Firestore runs it again if someone else changed the activity in between, so two people
    /// taking the last spot can't both succeed.
    private func change(_ activityID: GroupActivity.ID, joining: Bool) async throws -> GroupActivity {
        let activityRef = activitiesCollection.document(activityID)
        let member = memberID()
        let joinedRef = joinedCollection(for: member).document(activityID)
        let participantRef = activityRef.collection("participants").document(member)
        let date = now()

        return try await withDeadline(timeout) { [self] in
            // Reads the activity to hand back to the screen; the transaction below is the
            // source of truth for the spot count.
            let snapshot = try await activityRef.getDocument()
            guard snapshot.exists, var activity = try? snapshot.data(as: GroupActivity.self) else {
                throw GroupActivityError.notFound
            }

            do {
                let newCount = try await database.runTransaction { transaction, errorPointer -> Any? in
                    do {
                        let activityData = try transaction.getDocument(activityRef)
                        let wasJoined = try transaction.getDocument(joinedRef).exists
                        let count = activityData.get("participantCount") as? Int ?? 0
                        let capacity = activityData.get("capacity") as? Int ?? 0

                        let updated = joining
                            ? try ActivitySpots.afterJoining(count: count, capacity: capacity, alreadyJoined: wasJoined)
                            : ActivitySpots.afterLeaving(count: count, wasJoined: wasJoined)
                        guard wasJoined != joining else { return updated }

                        transaction.updateData(["participantCount": updated], forDocument: activityRef)
                        if joining {
                            transaction.setData(["memberID": member, "joinedAt": Timestamp(date: date)], forDocument: participantRef)
                            transaction.setData(["joinedAt": Timestamp(date: date)], forDocument: joinedRef)
                        } else {
                            transaction.deleteDocument(participantRef)
                            transaction.deleteDocument(joinedRef)
                        }
                        return updated
                    } catch GroupActivityError.full {
                        errorPointer?.pointee = NSError(domain: Self.errorDomain, code: Self.fullCode)
                        return nil
                    } catch {
                        errorPointer?.pointee = error as NSError
                        return nil
                    }
                }
                activity.participantCount = newCount as? Int ?? activity.participantCount
                return activity
            } catch let error as NSError where error.domain == Self.errorDomain && error.code == Self.fullCode {
                throw GroupActivityError.full
            }
        }
    }

    // MARK: Helpers

    /// Fewest upcoming activities the app wants to show before it adds new sample ones.
    private static let minimumUpcoming = 3
    /// How "the activity is full" travels out of a Firestore transaction.
    private static let errorDomain = "Haraka.GroupActivity"
    private static let fullCode = 1

    private func fetchActivities() async throws -> [GroupActivity] {
        let snapshot = try await activitiesCollection.getDocuments()
        // A document that doesn't match the model (e.g. edited by hand) is skipped, not fatal.
        return snapshot.documents.compactMap { try? $0.data(as: GroupActivity.self) }
    }

    /// Activities that haven't ended: started less than an hour ago, or still to come.
    private func upcoming(_ activities: [GroupActivity]) -> [GroupActivity] {
        let cutoff = now().addingTimeInterval(-3600)
        return activities.filter { $0.startDate > cutoff }
    }

    /// Adds today's set of sample activities. An activity that already exists is left alone, so
    /// the spots and joins of members who already took part are never reset.
    private func seedSampleActivities() async throws {
        let collection = activitiesCollection
        var documents: [(reference: DocumentReference, data: [String: Any])] = []
        for activity in SampleGroupActivities.seeded(on: now()) {
            documents.append((collection.document(activity.id), try Firestore.Encoder().encode(activity)))
        }

        _ = try await database.runTransaction { [documents] transaction, errorPointer -> Any? in
            do {
                // Firestore needs all the reads before any write.
                let missing = try documents.filter { try !transaction.getDocument($0.reference).exists }
                for document in missing {
                    transaction.setData(document.data, forDocument: document.reference)
                }
            } catch {
                errorPointer?.pointee = error as NSError
            }
            return nil
        }
    }
}
