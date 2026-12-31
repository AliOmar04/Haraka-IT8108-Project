import Foundation

/// In-memory workout service with sample data matching the mockups (Screens 4.1–4.3).
/// Saved workouts are kept until the app quits.
final class MockWorkoutService: WorkoutService {

    private var savedWorkouts: [CompletedWorkout]
    private let isOffline: Bool

    /// - Parameters:
    ///   - now: the reference date for the sample history (injectable for tests).
    ///   - isOffline: acts as if there is no internet, so saving fails.
    init(now: Date = .now, isOffline: Bool = false) {
        self.isOffline = isOffline
        savedWorkouts = SampleWorkouts.history(endingAt: now)
    }

    func program(completed: [CompletedWorkout]) async throws -> Program? {
        SampleWorkouts.program
    }

    func templates() async throws -> [WorkoutPlan] {
        SampleWorkouts.templates
    }

    func exercises() async throws -> [Exercise] {
        SampleWorkouts.exercises
    }

    func history() async throws -> [CompletedWorkout] {
        savedWorkouts.sorted { $0.startedAt > $1.startedAt }
    }

    func save(_ workout: CompletedWorkout) async throws {
        if isOffline { throw DeadlineError() }
        savedWorkouts.removeAll { $0.id == workout.id }
        savedWorkouts.append(workout)
    }

    func delete(_ id: CompletedWorkout.ID) async throws {
        savedWorkouts.removeAll { $0.id == id }
    }
}

/// Sample exercises, program, templates and history for the demo and previews.
enum SampleWorkouts {

    // MARK: Exercises

    static let overheadPress = Exercise(
        id: "overhead-press", name: "Overhead Press", muscleGroup: "Shoulders",
        formCues: [
            "Brace your core and squeeze your glutes.",
            "Press straight up until your arms are locked out over your head.",
            "Keep your ribs down and don't lean back.",
        ]
    )
    static let dumbbellBenchPress = Exercise(
        id: "dumbbell-bench-press", name: "Dumbbell Bench Press", muscleGroup: "Chest",
        formCues: [
            "Plant your feet and pull your shoulder blades back.",
            "Lower the dumbbells to chest level, elbows about 45° from your body.",
            "Press up without slamming the dumbbells together.",
        ]
    )
    static let seatedCableRow = Exercise(
        id: "seated-cable-row", name: "Seated Cable Row", muscleGroup: "Back",
        formCues: [
            "Sit tall with a slight bend in your knees.",
            "Pull the handle to your lower ribs and squeeze your shoulder blades.",
            "Let the weight back slowly without rounding your back.",
        ]
    )
    static let latPulldown = Exercise(
        id: "lat-pulldown", name: "Lat Pulldown", muscleGroup: "Back",
        formCues: [
            "Grip the bar slightly wider than your shoulders.",
            "Pull the bar to your upper chest, leading with your elbows.",
            "Control the bar on the way up.",
        ]
    )
    static let dumbbellCurl = Exercise(
        id: "dumbbell-curl", name: "Dumbbell Curl", muscleGroup: "Arms",
        formCues: [
            "Keep your elbows close to your sides.",
            "Curl up without swinging your body.",
            "Lower slowly to a full stretch.",
        ]
    )
    static let bandPullApart = Exercise(
        id: "band-pull-apart", name: "Band Pull-Apart", muscleGroup: "Shoulders",
        formCues: [
            "Hold the band at shoulder height with straight arms.",
            "Pull the band apart until it touches your chest.",
            "Return slowly, keeping tension on the band.",
        ]
    )
    static let gobletSquat = Exercise(
        id: "goblet-squat", name: "Goblet Squat", muscleGroup: "Legs",
        formCues: [
            "Hold one dumbbell upright against your chest.",
            "Sit down between your heels, knees tracking over your toes.",
            "Drive up through your whole foot.",
        ]
    )
    static let romanianDeadlift = Exercise(
        id: "romanian-deadlift", name: "Romanian Deadlift", muscleGroup: "Legs",
        formCues: [
            "Keep your knees soft and hinge at the hips.",
            "Keep the weights close to your legs and your back flat.",
            "Stand up by squeezing your glutes.",
        ]
    )
    static let dumbbellRow = Exercise(
        id: "dumbbell-row", name: "One-Arm Dumbbell Row", muscleGroup: "Back",
        formCues: [
            "Support yourself with one hand and knee on a bench.",
            "Pull the dumbbell towards your hip.",
            "Keep your back flat and your shoulders square.",
        ]
    )
    static let burpee = Exercise(
        id: "burpee", name: "Burpees", muscleGroup: "Full body",
        formCues: [
            "Squat down and place your hands on the floor.",
            "Jump your feet back into a plank, then forward again.",
            "Jump up with your arms overhead. Land softly.",
        ]
    )
    static let jumpSquat = Exercise(
        id: "jump-squat", name: "Jump Squats", muscleGroup: "Legs",
        formCues: [
            "Squat down with your chest up.",
            "Jump as high as you can.",
            "Land softly with bent knees and go straight into the next rep.",
        ]
    )
    static let mountainClimber = Exercise(
        id: "mountain-climber", name: "Mountain Climbers", muscleGroup: "Core",
        formCues: [
            "Start in a high plank with your hands under your shoulders.",
            "Drive one knee towards your chest, then switch quickly.",
            "Keep your hips level. Each knee drive counts as one rep.",
        ]
    )
    static let pushUp = Exercise(
        id: "push-up", name: "Push-ups", muscleGroup: "Chest",
        formCues: [
            "Hands slightly wider than your shoulders, body in a straight line.",
            "Lower your chest to just above the floor.",
            "Push back up without letting your hips sag.",
        ]
    )

    static let exercises: [Exercise] = [
        bandPullApart, burpee, dumbbellBenchPress, dumbbellCurl, dumbbellRow, gobletSquat,
        jumpSquat, latPulldown, mountainClimber, overheadPress, pushUp, romanianDeadlift,
        seatedCableRow,
    ]

    // MARK: Program

    /// "Upper Body A" from the mockups: exercise 3 is the Dumbbell Bench Press pyramid.
    static let upperBodyA = WorkoutPlan(
        id: "program-upper-body-a",
        name: "Upper Body A",
        kind: .strength,
        exercises: [
            PlannedExercise(bandPullApart, sets: 2, reps: 15),
            PlannedExercise(overheadPress, sets: 3, reps: 10, weight: 20),
            PlannedExercise(dumbbellBenchPress, sets: [
                PlannedSet(weight: 35, reps: 10),
                PlannedSet(weight: 37.5, reps: 8),
                PlannedSet(weight: 40, reps: 8),
            ]),
            PlannedExercise(seatedCableRow, sets: 3, reps: 10, weight: 45),
            PlannedExercise(latPulldown, sets: 3, reps: 10, weight: 50),
            PlannedExercise(dumbbellCurl, sets: 2, reps: 12, weight: 10),
        ],
        restSeconds: 90,
        estimatedMinutes: 45
    )

    static let program = Program(
        name: "4-Week Strength Builder",
        coachName: "Coach Sara",
        totalWeeks: 4,
        daysPerWeek: 3,
        currentWeek: 2,
        currentDay: 3,
        nextWorkout: upperBodyA
    )

    // MARK: Quick-start templates

    static let templates: [WorkoutPlan] = [
        WorkoutPlan(
            id: "template-outdoor-run", name: "Outdoor Run", kind: .outdoorRun,
            exercises: [], restSeconds: 0, estimatedMinutes: 30
        ),
        WorkoutPlan(
            id: "template-full-body-strength", name: "Full Body Strength", kind: .strength,
            exercises: [
                PlannedExercise(gobletSquat, sets: 3, reps: 10, weight: 20),
                PlannedExercise(dumbbellBenchPress, sets: 3, reps: 10, weight: 30),
                PlannedExercise(dumbbellRow, sets: 3, reps: 10, weight: 22.5),
                PlannedExercise(romanianDeadlift, sets: 3, reps: 10, weight: 25),
            ],
            restSeconds: 90, estimatedMinutes: 40
        ),
        WorkoutPlan(
            id: "template-hiit", name: "20-min HIIT", kind: .hiit,
            exercises: [
                PlannedExercise(burpee, sets: 4, reps: 10),
                PlannedExercise(jumpSquat, sets: 4, reps: 15),
                PlannedExercise(mountainClimber, sets: 4, reps: 30),
                PlannedExercise(pushUp, sets: 4, reps: 12),
            ],
            restSeconds: 20, estimatedMinutes: 20
        ),
        WorkoutPlan(
            id: "template-yoga", name: "Yoga & Mobility", kind: .yoga,
            exercises: [], restSeconds: 0, estimatedMinutes: 20
        ),
    ]

    // MARK: History

    /// Three past workouts in the days before `now`. "Upper Body B" sets a 35 kg bench press,
    /// so lifting 40 kg in "Upper Body A" shows a personal record, as in the mockup.
    static func history(endingAt now: Date) -> [CompletedWorkout] {
        func daysAgo(_ days: Double, hour: Int) -> Date {
            let day = Calendar.current.startOfDay(for: now.addingTimeInterval(-days * 86_400))
            return Calendar.current.date(bySettingHour: hour, minute: 30, second: 0, of: day) ?? day
        }
        func done(_ exercise: Exercise, sets: Int, reps: Int, weight: Double = 0) -> ExerciseLog {
            ExerciseLog(
                exercise: exercise,
                sets: (0..<sets).map { _ in LoggedSet(weight: weight, reps: reps, isDone: true) }
            )
        }
        func workout(
            _ name: String, _ kind: WorkoutKind, at date: Date, minutes: Double,
            effort: Int, _ exercises: [ExerciseLog]
        ) -> CompletedWorkout {
            CompletedWorkout(
                name: name, kind: kind, startedAt: date, duration: minutes * 60,
                calories: WorkoutMath.calories(kind: kind, duration: minutes * 60),
                exercises: exercises, effort: effort
            )
        }

        return [
            workout("Lower Body A", .strength, at: daysAgo(2, hour: 19), minutes: 38, effort: 4, [
                done(gobletSquat, sets: 3, reps: 10, weight: 20),
                done(romanianDeadlift, sets: 3, reps: 10, weight: 25),
            ]),
            workout("Upper Body B", .strength, at: daysAgo(4, hour: 19), minutes: 41, effort: 3, [
                done(dumbbellBenchPress, sets: 3, reps: 10, weight: 35),
                done(overheadPress, sets: 3, reps: 10, weight: 20),
                done(latPulldown, sets: 3, reps: 10, weight: 50),
            ]),
            workout("20-min HIIT", .hiit, at: daysAgo(6, hour: 7), minutes: 21, effort: 5, [
                done(burpee, sets: 4, reps: 10),
                done(jumpSquat, sets: 4, reps: 15),
            ]),
        ]
    }
}
