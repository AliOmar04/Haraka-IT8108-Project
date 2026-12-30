import Foundation

/// In-memory coach service with sample data matching the mockups (Screens 13.1–13.3).
/// Changes are kept until the app quits. Never fails.
final class MockCoachService: CoachService {

    private var storedPrograms: [CoachProgram]
    private var storedWorkouts: [ClientWorkout]
    private let storedSessions: [CoachSession]
    private var storedReviews: [PlanReview] = []

    /// - Parameter now: the reference date for the sample workouts and sessions (injectable for tests).
    init(now: Date = .now) {
        storedPrograms = SampleCoaching.programs
        storedWorkouts = SampleCoaching.clientWorkouts(endingAt: now)
        storedSessions = SampleCoaching.sessions(around: now)
    }

    func clients() async throws -> [Client] {
        SampleCoaching.clients
    }

    func programs() async throws -> [CoachProgram] {
        storedPrograms
    }

    func clientWorkouts() async throws -> [ClientWorkout] {
        storedWorkouts.sorted { $0.workout.startedAt > $1.workout.startedAt }
    }

    func sessions() async throws -> [CoachSession] {
        storedSessions.sorted { $0.start < $1.start }
    }

    func exerciseLibrary() async throws -> [Exercise] {
        SampleCoaching.exerciseLibrary
    }

    func save(_ program: CoachProgram) async throws {
        if let index = storedPrograms.firstIndex(where: { $0.id == program.id }) {
            storedPrograms[index] = program
        } else {
            storedPrograms.append(program)
        }
    }

    func send(_ feedback: CoachFeedback, for workoutID: ClientWorkout.ID) async throws {
        guard let index = storedWorkouts.firstIndex(where: { $0.id == workoutID }) else { return }
        storedWorkouts[index].feedback = feedback
    }

    func attachFormVideo(_ url: URL, exercise: String, to workoutID: ClientWorkout.ID) async throws {
        guard let index = storedWorkouts.firstIndex(where: { $0.id == workoutID }) else { return }
        storedWorkouts[index].formVideoURL = url
        storedWorkouts[index].formVideoExercise = exercise
    }

    func nudge(_ clientID: Client.ID) async throws {}

    func planReviews() async throws -> [PlanReview] {
        storedReviews.sorted { $0.sentAt > $1.sentAt }
    }

    func approve(_ review: PlanReview) async throws {
        guard let index = storedReviews.firstIndex(where: { $0.id == review.id }) else { return }
        storedReviews[index].status = .approved
    }

    /// One phone plays both roles, so the plan comes from the client the member role is.
    func sendPlan(_ plan: WeeklyPlan, to coachID: Expert.ID) async throws {
        storedReviews.removeAll { $0.id == plan.id }
        storedReviews.append(PlanReview(
            plan: plan, memberID: SampleCoaching.fatima.id, memberName: SampleCoaching.fatima.name,
            coachID: coachID, sentAt: .now
        ))
    }

    func isPlanApproved(_ planID: UUID) async throws -> Bool {
        storedReviews.contains { $0.id == planID && $0.status == .approved }
    }
}

/// Sample clients, programs, workouts and sessions for the demo and previews.
enum SampleCoaching {

    // MARK: Clients

    static let fatima = Client(id: "client-fatima", name: "Fatima K.", goal: "Build strength")
    static let omar = Client(id: "client-omar", name: "Omar B.", goal: "Lose 5 kg", missedWorkoutsThisWeek: 3)
    static let hassan = Client(id: "client-hassan", name: "Hassan A.", goal: "Run a 10K", hasAIPlanToReview: true)
    static let noora = Client(id: "client-noora", name: "Noora K.", goal: "Gain muscle")
    static let layla = Client(id: "client-layla", name: "Layla R.", goal: "Build strength")
    static let yusuf = Client(id: "client-yusuf", name: "Yusuf M.", goal: "Stay active in Ramadan")
    static let maryam = Client(id: "client-maryam", name: "Maryam A.", goal: "Improve mobility")
    static let ahmed = Client(id: "client-ahmed", name: "Ahmed S.", goal: "Gain muscle")

    static let clients = [fatima, omar, hassan, noora, layla, yusuf, maryam, ahmed]

    // MARK: Exercise library

    /// Feature 4's exercises plus two the Program Builder mockup uses.
    static let plank = Exercise(
        id: "plank", name: "Plank", muscleGroup: "Core",
        formCues: [
            "Forearms under your shoulders, body in a straight line.",
            "Squeeze your glutes and brace your core.",
            "Don't let your hips sag or rise.",
        ]
    )
    static let kneePushUp = Exercise(
        id: "push-up-knee", name: "Push-ups (knee option)", muscleGroup: "Chest",
        formCues: [
            "Knees on the floor, hands slightly wider than your shoulders.",
            "Keep a straight line from your knees to your head.",
            "Lower your chest towards the floor and push back up.",
        ]
    )

    static let exerciseLibrary: [Exercise] = (SampleWorkouts.exercises + [plank, kneePushUp])
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

    // MARK: Programs

    /// The program on the Program Builder mockup (Screen 13.2).
    static let beginnerStrength: CoachProgram = {
        let fullBodyA = ProgramDay(name: "Full Body A", exercises: [
            ProgramExercise(exercise: SampleWorkouts.gobletSquat, sets: 3, target: 10, restSeconds: 60),
            ProgramExercise(exercise: kneePushUp, sets: 3, target: 8, restSeconds: 60),
            ProgramExercise(exercise: SampleWorkouts.dumbbellRow, sets: 3, target: 10, restSeconds: 0, note: "each side"),
            ProgramExercise(exercise: plank, sets: 3, target: 30, isTimed: true, restSeconds: 0),
        ])
        let fullBodyB = ProgramDay(name: "Full Body B", exercises: [
            ProgramExercise(exercise: SampleWorkouts.romanianDeadlift, sets: 3, target: 10),
            ProgramExercise(exercise: SampleWorkouts.dumbbellBenchPress, sets: 3, target: 10),
            ProgramExercise(exercise: SampleWorkouts.latPulldown, sets: 3, target: 10),
        ])
        let week = ProgramWeek(days: [fullBodyA, fullBodyB])
        return CoachProgram(
            name: "4-Week Beginner Strength",
            level: .beginner,
            weeks: [week, week.duplicated(), week.duplicated(), week.duplicated()],
            assignedClientIDs: [fatima.id, layla.id, yusuf.id]
        )
    }()

    static let strengthBuilder: CoachProgram = {
        let upper = ProgramDay(name: "Upper Body A", exercises: SampleWorkouts.upperBodyA.exercises.map {
            ProgramExercise(exercise: $0.exercise, sets: $0.sets.count, target: $0.sets.first?.reps ?? 10, restSeconds: 90)
        })
        let lower = ProgramDay(name: "Lower Body B", exercises: [
            ProgramExercise(exercise: SampleWorkouts.gobletSquat, sets: 3, target: 10, restSeconds: 90),
            ProgramExercise(exercise: SampleWorkouts.romanianDeadlift, sets: 3, target: 10, restSeconds: 90),
            ProgramExercise(exercise: SampleWorkouts.jumpSquat, sets: 3, target: 12, restSeconds: 60),
        ])
        let week = ProgramWeek(days: [upper, lower, ProgramDay(name: "Conditioning", exercises: [
            ProgramExercise(exercise: SampleWorkouts.burpee, sets: 4, target: 10, restSeconds: 30),
            ProgramExercise(exercise: SampleWorkouts.mountainClimber, sets: 4, target: 30, restSeconds: 30),
        ])])
        return CoachProgram(
            name: "4-Week Strength Builder",
            level: .intermediate,
            weeks: [week, week.duplicated(), week.duplicated(), week.duplicated()],
            assignedClientIDs: [omar.id, noora.id, maryam.id, ahmed.id]
        )
    }()

    static let tenKPrep = CoachProgram(
        name: "10K Run Prep",
        level: .intermediate,
        weeks: [ProgramWeek(days: [
            ProgramDay(name: "Strength for runners", exercises: [
                ProgramExercise(exercise: SampleWorkouts.gobletSquat, sets: 3, target: 12),
                ProgramExercise(exercise: plank, sets: 3, target: 45, isTimed: true, restSeconds: 30),
            ]),
        ])],
        assignedClientIDs: [hassan.id]
    )

    static let mobilityReset = CoachProgram(
        name: "Mobility Reset",
        level: .beginner,
        weeks: [ProgramWeek(days: [
            ProgramDay(name: "Full body", exercises: [
                ProgramExercise(exercise: SampleWorkouts.bandPullApart, sets: 2, target: 15, restSeconds: 30),
                ProgramExercise(exercise: plank, sets: 2, target: 30, isTimed: true, restSeconds: 30),
            ]),
        ])]
    )

    static let programs = [beginnerStrength, strengthBuilder, tenKPrep, mobilityReset]

    // MARK: Client workouts

    /// Fatima's "Lower Body B · yesterday" from the Client Workout Review mockup (Screen 13.3),
    /// plus a few more to review and one already reviewed.
    static func clientWorkouts(endingAt now: Date) -> [ClientWorkout] {
        func daysAgo(_ days: Double, hour: Int) -> Date {
            let day = Calendar.current.startOfDay(for: now.addingTimeInterval(-days * 86_400))
            return Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
        }
        func done(_ exercise: Exercise, sets: Int, reps: Int, weight: Double = 0) -> ExerciseLog {
            ExerciseLog(exercise: exercise, sets: (0..<sets).map { _ in LoggedSet(weight: weight, reps: reps, isDone: true) })
        }
        func workout(_ name: String, at date: Date, minutes: Double, effort: Int, _ exercises: [ExerciseLog]) -> CompletedWorkout {
            CompletedWorkout(
                name: name, kind: .strength, startedAt: date, duration: minutes * 60,
                calories: WorkoutMath.calories(kind: .strength, duration: minutes * 60),
                exercises: exercises, effort: effort
            )
        }
        func heartRate(_ values: [Int], every minutes: Double) -> [HeartRateSample] {
            values.enumerated().map { HeartRateSample(minute: Double($0.offset) * minutes, bpm: $0.element) }
        }

        return [
            ClientWorkout(
                clientID: fatima.id,
                workout: workout("Lower Body B", at: daysAgo(1, hour: 18), minutes: 48, effort: 4, [
                    done(SampleWorkouts.gobletSquat, sets: 3, reps: 10, weight: 20),
                    done(SampleWorkouts.romanianDeadlift, sets: 3, reps: 10, weight: 25),
                    done(SampleWorkouts.jumpSquat, sets: 3, reps: 12),
                ]),
                plannedSets: 9,
                // Eight readings across 48 minutes, averaging 132 bpm as on the mockup.
                heartRate: heartRate([118, 127, 131, 134, 130, 139, 136, 141], every: 48.0 / 7),
                formVideoExercise: "Goblet squat"
            ),
            ClientWorkout(
                clientID: yusuf.id,
                workout: workout("Full Body A", at: daysAgo(2, hour: 21), minutes: 36, effort: 3, [
                    done(SampleWorkouts.gobletSquat, sets: 3, reps: 10, weight: 16),
                    done(kneePushUp, sets: 3, reps: 8),
                    done(SampleWorkouts.dumbbellRow, sets: 2, reps: 10, weight: 12.5),
                ]),
                plannedSets: 12,
                heartRate: heartRate([110, 121, 125, 128, 124, 122], every: 36.0 / 5)
            ),
            ClientWorkout(
                clientID: layla.id,
                workout: workout("Full Body B", at: daysAgo(3, hour: 7), minutes: 41, effort: 3, [
                    done(SampleWorkouts.romanianDeadlift, sets: 3, reps: 10, weight: 20),
                    done(SampleWorkouts.dumbbellBenchPress, sets: 3, reps: 10, weight: 15),
                    done(SampleWorkouts.latPulldown, sets: 3, reps: 10, weight: 30),
                ]),
                plannedSets: 9,
                heartRate: heartRate([112, 124, 129, 127, 131, 126], every: 41.0 / 5),
                feedback: CoachFeedback(
                    cues: [.greatDepth], message: "Strong session, keep the same weights next week.",
                    sentAt: daysAgo(2, hour: 9)
                )
            ),
        ]
    }

    // MARK: Sessions

    /// Two sessions earlier today and two still to come. The next one is Noora's online session
    /// (as on the Coach Dashboard mockup), starting at the next half hour at least 30 minutes away.
    static func sessions(around now: Date) -> [CoachSession] {
        let halfHour: TimeInterval = 30 * 60
        let soon = now.addingTimeInterval(halfHour).timeIntervalSinceReferenceDate
        let next = Date(timeIntervalSinceReferenceDate: (soon / halfHour).rounded(.up) * halfHour)

        return [
            CoachSession(clientID: layla.id, start: now.addingTimeInterval(-3 * 3600), minutes: 60, mode: .inPerson),
            CoachSession(clientID: ahmed.id, start: now.addingTimeInterval(-90 * 60), minutes: 45, mode: .online),
            CoachSession(clientID: noora.id, start: next, minutes: 45, mode: .online),
            CoachSession(clientID: yusuf.id, start: next.addingTimeInterval(2 * 3600), minutes: 60, mode: .inPerson),
        ]
    }
}
