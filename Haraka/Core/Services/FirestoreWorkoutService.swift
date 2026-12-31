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

    /// The program a coach assigned to the member (Feature 13 saves it in `coachPrograms`).
    /// The coach writes a copy to `members/{memberID}/assignedProgram/current` when assigning it;
    /// programs assigned before that copy existed are found in `coachPrograms`.
    func program(completed: [CompletedWorkout]) async throws -> Program? {
        let copy = database.collection("members").document(memberID()).collection("assignedProgram").document("current")
        let saved = try? await withDeadline(timeout) { try await copy.getDocument() }
        if let snapshot = saved,
           let assigned = try? snapshot.data(as: CoachProgram.self) {
            let coachName = snapshot.get("coachName") as? String ?? String(localized: "Your coach")
            return Program(assigned, coachName: coachName, completed: completed)
        }
        let query = database.collection("coachPrograms").whereField("assignedClientIDs", arrayContains: memberID())
        // An older program the rules don't let this member search for is simply not shown.
        let found = try? await withDeadline(timeout) { try await query.getDocuments().documents }
        guard let documents = found else {
            return nil
        }
        for document in documents {
            guard let assigned = try? document.data(as: CoachProgram.self) else { continue }
            let coachName = document.get("coachName") as? String ?? String(localized: "Your coach")
            if let program = Program(assigned, coachName: coachName, completed: completed) { return program }
        }
        return nil
    }

    func templates() async throws -> [WorkoutPlan] { SampleWorkouts.templates }
    func exercises() async throws -> [Exercise] { ExerciseLibrary.all }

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
