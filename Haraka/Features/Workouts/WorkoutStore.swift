import Foundation
import Observation

/// Shared workout data for the member: their program, workout templates, the exercise library
/// and their history. Created once in `HarakaApp` and injected with `.environment(_:)`, like
/// `AppState`, so the Train tab, the active workout and (later) Home all see the same history.
@Observable
final class WorkoutStore {
    private(set) var program: Program?
    private(set) var templates: [WorkoutPlan] = []
    private(set) var exercises: [Exercise] = []
    /// Completed workouts, newest first.
    private(set) var history: [CompletedWorkout] = []
    /// A workout saved in this session, excluding preloaded sample history.
    private(set) var lastSavedWorkout: CompletedWorkout?
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false

    @ObservationIgnored private let service: any WorkoutService

    init(service: any WorkoutService = MockWorkoutService()) {
        self.service = service
    }

    /// Every workout the member can start: the program's next workout, then the templates.
    var allWorkouts: [WorkoutPlan] {
        (program.map { [$0.nextWorkout] } ?? []) + templates
    }

    /// The quick-start template for a kind of workout.
    func quickStart(_ kind: WorkoutKind) -> WorkoutPlan? {
        templates.first { $0.kind == kind }
    }

    /// Loads everything from the service. Safe to call again, e.g. to retry after a failure.
    func load() async {
        do {
            program = try await service.program()
            templates = try await service.templates()
            exercises = try await service.exercises()
            history = try await service.history()
            didFailToLoad = false
        } catch {
            didFailToLoad = true
        }
        hasLoaded = true
    }

    /// Saves a completed workout and puts it at the top of the history.
    func save(_ workout: CompletedWorkout) async throws {
        try await service.save(workout)
        history.insert(workout, at: 0)
        lastSavedWorkout = workout
    }

    /// Workouts and exercises whose name or muscle group contains `query`
    /// (ignoring case and accents, e.g. "bench" finds "Dumbbell Bench Press").
    func search(_ query: String) -> (workouts: [WorkoutPlan], exercises: [Exercise]) {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return ([], []) }

        let workouts = allWorkouts.filter { plan in
            plan.name.localizedStandardContains(query)
                || plan.exercises.contains { $0.exercise.name.localizedStandardContains(query) }
        }
        let exercises = exercises.filter {
            $0.name.localizedStandardContains(query) || $0.muscleGroup.localizedStandardContains(query)
        }
        return (workouts, exercises)
    }

    /// Heaviest weight per exercise so far, for detecting personal records.
    var bestWeights: [String: Double] {
        WorkoutMath.bestWeights(in: history)
    }
}
