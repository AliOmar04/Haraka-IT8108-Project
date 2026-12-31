import Foundation

/// Loads and saves workouts. `WorkoutStore` depends on this protocol, never on a concrete
/// implementation, so the in-memory mock and the Firestore-backed service are
/// interchangeable.
protocol WorkoutService {
    /// The program the member's coach assigned, at the day after the ones in `completed`, or `nil`
    /// if they don't follow one.
    func program(completed: [CompletedWorkout]) async throws -> Program?

    /// Workouts that can be started from the quick-start tiles and the Library.
    func templates() async throws -> [WorkoutPlan]

    /// The exercise library.
    func exercises() async throws -> [Exercise]

    /// Completed workouts, newest first.
    func history() async throws -> [CompletedWorkout]

    /// Saves a completed workout to the history, replacing it if it is already there.
    func save(_ workout: CompletedWorkout) async throws

    /// Removes a workout from the history.
    func delete(_ id: CompletedWorkout.ID) async throws
}
