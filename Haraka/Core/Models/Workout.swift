import Foundation

// Workout models (Feature 4 · Workout Tracking). Plain value types, `Codable` so they can be
// stored in Firestore later without changes.
//
// A `WorkoutPlan` is what the member is about to do (from their coach program or a quick-start
// template). While training, each planned exercise becomes an `ExerciseLog` whose sets are
// edited and ticked off. Finishing produces a `CompletedWorkout`, which is saved to History.

/// The kinds of workout on the Train Hub quick-start tiles.
/// Strength and HIIT are logged set by set; Outdoor Run and Yoga are timed sessions.
enum WorkoutKind: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case outdoorRun
    case strength
    case hiit
    case yoga

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .outdoorRun: "Outdoor Run"
        case .strength: "Strength"
        case .hiit: "HIIT"
        case .yoga: "Yoga & Mobility"
        }
    }

    /// One-line description on the quick-start tile.
    var subtitle: LocalizedStringResource {
        switch self {
        case .outdoorRun: "Timed run"
        case .strength: "Log sets & reps"
        case .hiit: "Interval timer"
        case .yoga: "Timed session"
        }
    }

    var symbol: AppSymbol {
        switch self {
        case .outdoorRun: .outdoorRun
        case .strength: .train
        case .hiit: .move
        case .yoga: .mind
        }
    }
}

/// An exercise from the library, e.g. "Dumbbell Bench Press".
struct Exercise: Identifiable, Hashable, Sendable, Codable {
    /// Stable identifier, e.g. "dumbbell-bench-press". Personal records are matched on it.
    let id: String
    var name: String
    var muscleGroup: String
    /// Short form tips shown in the form guide sheet.
    var formCues: [String]
}

/// One planned set: the target weight and reps.
struct PlannedSet: Hashable, Sendable, Codable {
    var weight: Double
    var reps: Int
}

/// An exercise inside a plan, with its target sets.
struct PlannedExercise: Identifiable, Hashable, Sendable, Codable {
    var exercise: Exercise
    var sets: [PlannedSet]

    var id: String { exercise.id }

    /// `count` identical sets.
    init(_ exercise: Exercise, sets count: Int, reps: Int, weight: Double = 0) {
        self.exercise = exercise
        self.sets = Array(repeating: PlannedSet(weight: weight, reps: reps), count: count)
    }

    /// Sets with different targets, e.g. a pyramid.
    init(_ exercise: Exercise, sets: [PlannedSet]) {
        self.exercise = exercise
        self.sets = sets
    }
}

/// A workout the member can start.
struct WorkoutPlan: Identifiable, Hashable, Sendable, Codable {
    let id: String
    var name: String
    var kind: WorkoutKind
    /// Empty for timed sessions (Outdoor Run, Yoga).
    var exercises: [PlannedExercise]
    /// Rest that starts automatically after each completed set.
    var restSeconds: Int
    var estimatedMinutes: Int

    var isTimedSession: Bool { exercises.isEmpty }
}

/// The member's current coach program (the "Continue program" card).
struct Program: Hashable, Sendable, Codable {
    var name: String
    var coachName: String
    var totalWeeks: Int
    var daysPerWeek: Int
    /// 1-based week and day of the next workout.
    var currentWeek: Int
    var currentDay: Int
    var nextWorkout: WorkoutPlan

    /// Share of the program already done, from 0 to 1.
    var progress: Double {
        let total = totalWeeks * daysPerWeek
        guard total > 0 else { return 0 }
        let done = (currentWeek - 1) * daysPerWeek + (currentDay - 1)
        return min(max(Double(done) / Double(total), 0), 1)
    }
}

/// A set as logged during the workout. Weight and reps start at the plan's targets.
struct LoggedSet: Identifiable, Hashable, Sendable, Codable {
    var id = UUID()
    var weight: Double
    var reps: Int
    var isDone = false

    /// Weight × reps, counted only once the set is ticked off.
    var volume: Double { isDone ? weight * Double(reps) : 0 }
}

/// An exercise as logged during the workout.
struct ExerciseLog: Identifiable, Hashable, Sendable, Codable {
    var exercise: Exercise
    var sets: [LoggedSet]

    var id: String { exercise.id }

    init(exercise: Exercise, sets: [LoggedSet]) {
        self.exercise = exercise
        self.sets = sets
    }

    /// Starts from the plan's target sets, none done yet.
    init(planned: PlannedExercise) {
        self.exercise = planned.exercise
        self.sets = planned.sets.map { LoggedSet(weight: $0.weight, reps: $0.reps) }
    }
}

/// A new best weight for an exercise, shown on the Workout Summary.
struct PersonalRecord: Hashable, Sendable, Codable {
    var exerciseName: String
    var weight: Double
    var reps: Int
}

/// A finished workout, as saved to History.
struct CompletedWorkout: Identifiable, Hashable, Sendable, Codable {
    var id = UUID()
    var name: String
    var kind: WorkoutKind
    var startedAt: Date
    var duration: TimeInterval
    var calories: Int
    /// Only exercises with at least one completed set, and only their completed sets.
    var exercises: [ExerciseLog]
    var personalRecords: [PersonalRecord] = []
    /// Rate of perceived exertion from 1 (easy) to 5 (max), if the member rated it.
    var effort: Int?
    var notes = ""
    var isSharedToCommunity = false

    /// Total weight lifted: the sum of weight × reps over all completed sets.
    var volume: Double { WorkoutMath.volume(of: exercises) }

    var completedSets: Int { WorkoutMath.completedSets(in: exercises) }
}
