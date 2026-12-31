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
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false
    /// Only the history couldn't be loaded (no internet). The member can still start a workout.
    private(set) var didFailToLoadHistory = false

    @ObservationIgnored private let service: any WorkoutService
    /// Changes when the member signs out, so an answer that arrives afterwards is thrown away
    /// instead of showing up as the next account's workouts.
    @ObservationIgnored private var session = 0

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
        let session = session
        do {
            templates = try await service.templates()
            exercises = try await service.exercises()
            didFailToLoad = false
        } catch {
            didFailToLoad = true
        }
        guard session == self.session else { return }
        await loadHistory()
        await loadProgram()
        guard session == self.session else { return }
        hasLoaded = true
    }

    /// The coach's program at its next unfinished day. If it can't be loaded the last one stays, and
    /// the member can still start any other workout.
    func loadProgram() async {
        // Without the finished workouts, the program would wrongly start again at day 1.
        guard !didFailToLoadHistory else { return }
        let session = session
        do {
            let loaded = try await service.program(completed: history)
            guard session == self.session else { return }
            program = loaded
        } catch {}
    }

    func loadHistory() async {
        let session = session
        do {
            let loaded = try await service.history()
            guard session == self.session else { return }
            // A workout saved while this was loading may not be in the answer yet.
            let missing = history.filter { workout in !loaded.contains { $0.id == workout.id } }
            history = (missing + loaded).sorted { $0.startedAt > $1.startedAt }
            didFailToLoadHistory = false
        } catch {
            guard session == self.session else { return }
            didFailToLoadHistory = true
        }
    }

    /// Forgets the member's workouts when they sign out, so the next account doesn't see them.
    func reset() {
        session += 1
        program = nil
        history = []
        hasLoaded = false
        didFailToLoadHistory = false
    }

    func workout(id: CompletedWorkout.ID) -> CompletedWorkout? {
        history.first { $0.id == id }
    }

    /// Saves a completed workout and puts it at the top of the history.
    func save(_ workout: CompletedWorkout) async throws {
        let session = session
        try await service.save(workout)
        guard session == self.session else { return }
        history.removeAll { $0.id == workout.id }
        history.insert(workout, at: 0)
        await loadProgram()
    }

    /// Saves changes to a workout that is already in the history.
    func update(_ workout: CompletedWorkout) async throws {
        try await service.save(workout)
        if let index = history.firstIndex(where: { $0.id == workout.id }) {
            history[index] = workout
        }
    }

    func delete(_ workout: CompletedWorkout) async throws {
        try await service.delete(workout.id)
        history.removeAll { $0.id == workout.id }
        await loadProgram()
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
