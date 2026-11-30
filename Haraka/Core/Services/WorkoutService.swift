import Foundation

/// Loads and saves workouts. `WorkoutStore` depends on this protocol, never on a concrete
/// implementation, so the in-memory mock can later be replaced by a Firestore-backed service
/// without changing any screen.
protocol WorkoutService {
    /// The member's current coach program, or `nil` if they don't follow one.
    func program() async throws -> Program?

    /// Workouts that can be started from the quick-start tiles and the Library.
    func templates() async throws -> [WorkoutPlan]

    /// The exercise library.
    func exercises() async throws -> [Exercise]

    /// Completed workouts, newest first.
    func history() async throws -> [CompletedWorkout]

    /// Saves a completed workout to the history.
    func save(_ workout: CompletedWorkout) async throws
}
