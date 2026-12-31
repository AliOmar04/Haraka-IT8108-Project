import Foundation
import Observation

/// View model for Screen 4.2 Active Workout: the workout timer, the set log, the automatic
/// rest timer and pause.
///
/// Times are stored as dates instead of being counted by a `Timer`: elapsed time is
/// "now − start − time spent paused", and rest ends at a fixed date. The view redraws once a
/// second with a `TimelineView` and asks for the values at that moment, so nothing drifts if the
/// app is busy, and tests can pass any date they like.
@Observable
final class ActiveWorkoutViewModel {
    let plan: WorkoutPlan
    let startedAt: Date

    /// One log per planned exercise. The set table binds to it to edit weight and reps.
    var logs: [ExerciseLog]

    /// Index of the exercise on screen.
    private(set) var currentIndex = 0
    /// When the workout was paused, or `nil` while it is running.
    private(set) var pausedAt: Date?
    /// When the current rest period ends, or `nil` if no rest has been started.
    private(set) var restEndsAt: Date?
    /// Total time spent paused so far (not counting a pause still in progress).
    private var pausedTotal: TimeInterval = 0

    init(plan: WorkoutPlan, startedAt: Date = .now) {
        self.plan = plan
        self.startedAt = startedAt
        self.logs = plan.exercises.map { ExerciseLog(planned: $0) }
    }

    // MARK: State

    var isPaused: Bool { pausedAt != nil }

    var currentLog: ExerciseLog? {
        logs.indices.contains(currentIndex) ? logs[currentIndex] : nil
    }

    var isLastExercise: Bool { currentIndex >= logs.count - 1 }

    var completedSets: Int { WorkoutMath.completedSets(in: logs) }

    /// Weight lifted so far, in kilograms.
    var volume: Double { WorkoutMath.volume(of: logs) }

    /// Reps done so far, for workouts without weights (HIIT).
    var completedReps: Int {
        logs.flatMap(\.sets).filter(\.isDone).reduce(0) { $0 + $1.reps }
    }

    var usesWeights: Bool { plan.exercises.contains { $0.sets.contains { $0.weight > 0 } } }

    var totalSets: Int { logs.reduce(0) { $0 + $1.sets.count } }

    // MARK: Time

    /// Workout time at `date`, not counting time spent paused.
    func elapsed(at date: Date) -> TimeInterval {
        let end = pausedAt ?? date
        return max(end.timeIntervalSince(startedAt) - pausedTotal, 0)
    }

    /// Rest time left at `date`, or `nil` when not resting. Frozen while paused.
    func restRemaining(at date: Date) -> TimeInterval? {
        guard let restEndsAt else { return nil }
        let remaining = restEndsAt.timeIntervalSince(pausedAt ?? date)
        return remaining > 0 ? remaining : nil
    }

    /// Estimated calories burned so far.
    func calories(at date: Date) -> Int {
        WorkoutMath.calories(kind: plan.kind, duration: elapsed(at: date))
    }

    // MARK: Actions

    /// Ticks a set of the current exercise on or off. Ticking it on starts the rest timer.
    func toggleSet(_ index: Int, at date: Date = .now) {
        guard logs.indices.contains(currentIndex),
              logs[currentIndex].sets.indices.contains(index) else { return }

        logs[currentIndex].sets[index].isDone.toggle()

        if logs[currentIndex].sets[index].isDone, plan.restSeconds > 0 {
            // While paused, rest starts from the pause; resuming shifts it forward (see `togglePause`).
            restEndsAt = (pausedAt ?? date).addingTimeInterval(TimeInterval(plan.restSeconds))
        }
    }

    /// Adds a set to the current exercise, copying the last set's weight and reps.
    func addSet() {
        guard logs.indices.contains(currentIndex) else { return }
        let last = logs[currentIndex].sets.last
        logs[currentIndex].sets.append(LoggedSet(weight: last?.weight ?? 0, reps: last?.reps ?? 10))
    }

    /// Adds time to the rest period that is running ("+15s").
    func extendRest(by seconds: TimeInterval = 15, at date: Date = .now) {
        guard let restEndsAt, restRemaining(at: date) != nil else { return }
        self.restEndsAt = restEndsAt.addingTimeInterval(seconds)
    }

    /// Pauses or resumes the workout and rest timers.
    func togglePause(at date: Date = .now) {
        if let pausedAt {
            let pauseLength = date.timeIntervalSince(pausedAt)
            pausedTotal += pauseLength
            restEndsAt = restEndsAt?.addingTimeInterval(pauseLength)
            self.pausedAt = nil
        } else {
            pausedAt = date
        }
    }

    func nextExercise() {
        guard !isLastExercise else { return }
        currentIndex += 1
    }

    /// The finished workout: completed sets only, with any personal records beaten.
    func finish(at date: Date, previousBest: [String: Double]) -> CompletedWorkout {
        let duration = elapsed(at: date)
        let completed = logs.compactMap { log -> ExerciseLog? in
            let doneSets = log.sets.filter(\.isDone)
            return doneSets.isEmpty ? nil : ExerciseLog(exercise: log.exercise, sets: doneSets)
        }
        return CompletedWorkout(
            name: plan.name,
            kind: plan.kind,
            startedAt: startedAt,
            duration: duration,
            calories: WorkoutMath.calories(kind: plan.kind, duration: duration),
            exercises: completed,
            personalRecords: WorkoutMath.personalRecords(in: completed, previousBest: previousBest),
            // A day of a coach's program counts once at least one set is done.
            planID: completed.isEmpty && !plan.isTimedSession ? nil : plan.id
        )
    }
}
