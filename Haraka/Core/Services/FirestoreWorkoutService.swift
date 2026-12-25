@preconcurrency import FirebaseFirestore
import Foundation

/// The member's finished workouts in Firestore, so History, personal records and the Wellness
/// Score are still there after the app is closed.
///
/// Layout in the database: `members/{memberID}/workouts/{workoutID}`, one document per workout.
///
/// The program, the quick-start templates and the exercise library are the same for every member
/// and ship with the app (`SampleWorkouts`), so starting a workout never needs the internet.
final class FirestoreWorkoutService: WorkoutService {

    private let database: Firestore
    private let memberID: () -> String
    private let timeout: Duration

    /// - Parameters:
    ///   - memberID: the member's id, read each time it is needed (it changes on sign-in).
    ///   - timeout: how long to wait for the database before giving up (e.g. no internet).
    init(database: Firestore = .firestore(), memberID: @escaping () -> String, timeout: Duration = .seconds(10)) {
        self.database = database
        self.memberID = memberID
        self.timeout = timeout
    }

    private var workouts: CollectionReference {
        database.collection("members").document(memberID()).collection("workouts")
    }

    func program() async throws -> Program? { SampleWorkouts.program }
    func templates() async throws -> [WorkoutPlan] { SampleWorkouts.templates }
    func exercises() async throws -> [Exercise] { SampleWorkouts.exercises }

    func history() async throws -> [CompletedWorkout] {
        let query = workouts.order(by: "startedAt", descending: true)
        return try await withDeadline(timeout) {
            // A document that doesn't match the model (e.g. edited by hand) is skipped, not fatal.
            try await query.getDocuments().documents.compactMap { try? $0.data(as: CompletedWorkout.self) }
        }
    }

    /// The workout's own id names the document, so saving twice (a retry, or an edit) replaces
    /// the document instead of adding a second one.
    func save(_ workout: CompletedWorkout) async throws {
        let document = workouts.document(workout.id.uuidString)
        let data = try Firestore.Encoder().encode(workout)
        try await withDeadline(timeout) { [data] in try await document.setData(data) }
    }

    func delete(_ id: CompletedWorkout.ID) async throws {
        let document = workouts.document(id.uuidString)
        try await withDeadline(timeout) { try await document.delete() }
    }
}
