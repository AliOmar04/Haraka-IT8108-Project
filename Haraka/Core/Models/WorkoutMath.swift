import Foundation

/// Workout calculations, kept as pure functions so they are easy to unit test.
enum WorkoutMath {

    /// Body weight used for calorie estimates, which the app shows as estimates for a 70 kg person.
    static let defaultBodyWeightKg = 70.0

    /// Total weight lifted: weight × reps over every completed set.
    static func volume(of logs: [ExerciseLog]) -> Double {
        logs.reduce(0) { total, log in
            total + log.sets.reduce(0) { $0 + $1.volume }
        }
    }

    static func completedSets(in logs: [ExerciseLog]) -> Int {
        logs.reduce(0) { total, log in
            total + log.sets.count(where: \.isDone)
        }
    }

    /// Energy cost of each kind of workout in METs (multiples of resting energy use), from the
    /// Compendium of Physical Activities: weight lifting, vigorous effort (6.0); circuit
    /// training, vigorous (8.0); running at 6 mph / 9.7 km/h (9.8); hatha yoga (2.5); walking at
    /// a moderate pace (3.5); cycling at 12–13.9 mph / 19–22 km/h (8.0).
    static func met(for kind: WorkoutKind) -> Double {
        switch kind {
        case .strength: 6.0
        case .hiit: 8.0
        case .outdoorRun: 9.8
        case .yoga: 2.5
        case .walk: 3.5
        case .cycle: 8.0
        }
    }

    /// Estimated calories burned: METs × body weight (kg) × hours.
    static func calories(
        kind: WorkoutKind,
        duration: TimeInterval,
        bodyWeightKg: Double = defaultBodyWeightKg
    ) -> Int {
        let hours = max(duration, 0) / 3600
        return Int((met(for: kind) * bodyWeightKg * hours).rounded())
    }

    /// The heaviest completed set for each exercise in the history, keyed by exercise id.
    static func bestWeights(in history: [CompletedWorkout]) -> [String: Double] {
        var best: [String: Double] = [:]
        for log in history.flatMap(\.exercises) {
            for set in log.sets where set.isDone {
                best[log.exercise.id] = max(best[log.exercise.id] ?? 0, set.weight)
            }
        }
        return best
    }

    /// Exercises where today's heaviest completed set beats the previous best.
    /// Exercises never done before don't count: a first attempt has nothing to beat.
    static func personalRecords(
        in logs: [ExerciseLog],
        previousBest: [String: Double]
    ) -> [PersonalRecord] {
        logs.compactMap { log in
            guard let previous = previousBest[log.exercise.id] else { return nil }
            // Heaviest completed set; on equal weight, the one with more reps.
            let best = log.sets
                .filter(\.isDone)
                .max { ($0.weight, $0.reps) < ($1.weight, $1.reps) }
            guard let best, best.weight > previous else { return nil }
            return PersonalRecord(exerciseName: log.exercise.name, weight: best.weight, reps: best.reps)
        }
    }
}
