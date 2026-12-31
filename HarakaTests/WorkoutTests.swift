import FirebaseFirestore
import Foundation
import Testing
@testable import Haraka

// Unit tests for Feature 4 · Workout Tracking: the calculations, the Active Workout
// view model and the shared workout store.

@MainActor
struct WorkoutMathTests {
    private let bench = SampleWorkouts.dumbbellBenchPress

    @Test func volumeCountsOnlyCompletedSets() {
        let log = ExerciseLog(exercise: bench, sets: [
            LoggedSet(weight: 40, reps: 8, isDone: true),
            LoggedSet(weight: 40, reps: 8, isDone: false),
        ])

        #expect(WorkoutMath.volume(of: [log]) == 320)
        #expect(WorkoutMath.completedSets(in: [log]) == 1)
    }

    @Test func caloriesAreMETsTimesBodyWeightTimesHours() {
        // 6 METs × 70 kg × 0.5 h = 210 kcal
        #expect(WorkoutMath.calories(kind: .strength, duration: 1800) == 210)
        // 2.5 METs × 60 kg × 1 h = 150 kcal
        #expect(WorkoutMath.calories(kind: .yoga, duration: 3600, bodyWeightKg: 60) == 150)
        #expect(WorkoutMath.calories(kind: .hiit, duration: -5) == 0)
        #expect(WorkoutMath.calories(kind: .walk, duration: 3600) == 245, "A walk burns far less than a run")
    }

    @Test func heavierCompletedSetIsAPersonalRecord() {
        let log = ExerciseLog(exercise: bench, sets: [
            LoggedSet(weight: 37.5, reps: 8, isDone: true),
            LoggedSet(weight: 40, reps: 8, isDone: true),
            LoggedSet(weight: 45, reps: 5, isDone: false), // not done, so it doesn't count
        ])

        let records = WorkoutMath.personalRecords(in: [log], previousBest: [bench.id: 35])

        #expect(records == [PersonalRecord(exerciseName: "Dumbbell Bench Press", weight: 40, reps: 8)])
    }

    @Test func equalWeightOrFirstAttemptIsNotAPersonalRecord() {
        let log = ExerciseLog(exercise: bench, sets: [LoggedSet(weight: 35, reps: 12, isDone: true)])

        #expect(WorkoutMath.personalRecords(in: [log], previousBest: [bench.id: 35]).isEmpty)
        #expect(WorkoutMath.personalRecords(in: [log], previousBest: [:]).isEmpty)
    }

    @Test func bestWeightsUseTheHeaviestCompletedSet() {
        let history = SampleWorkouts.history(endingAt: .now)

        let best = WorkoutMath.bestWeights(in: history)

        #expect(best[bench.id] == 35)
        #expect(best[SampleWorkouts.latPulldown.id] == 50)
        #expect(best[SampleWorkouts.dumbbellCurl.id] == nil)
    }

    @Test func programProgressCountsFinishedDays() {
        // Week 2, day 3 of a 4-week, 3-day program: 5 of 12 days done.
        #expect(SampleWorkouts.program.progress == 5.0 / 12.0)
    }
}

@MainActor
struct ActiveWorkoutViewModelTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    /// A session of the sample program workout "Upper Body A".
    private func session() -> ActiveWorkoutViewModel {
        session(SampleWorkouts.upperBodyA)
    }

    private func session(_ plan: WorkoutPlan) -> ActiveWorkoutViewModel {
        ActiveWorkoutViewModel(plan: plan, startedAt: start)
    }

    /// The date `seconds` after the workout started.
    private func at(_ seconds: TimeInterval) -> Date {
        start.addingTimeInterval(seconds)
    }

    @Test func startsWithThePlannedSetsNotDone() {
        let session = session()

        #expect(session.logs.count == 6)
        #expect(session.totalSets == 16)
        #expect(session.completedSets == 0)
        #expect(session.currentLog?.exercise.name == "Band Pull-Apart")
        #expect(session.restRemaining(at: at(10)) == nil)
    }

    @Test func elapsedTimeLeavesOutPauses() {
        let session = session()
        #expect(session.elapsed(at: at(60)) == 60)

        session.togglePause(at: at(60))
        #expect(session.isPaused)
        #expect(session.elapsed(at: at(100)) == 60, "The timer stops while paused")

        session.togglePause(at: at(100))
        #expect(!session.isPaused)
        #expect(session.elapsed(at: at(130)) == 90, "40 s of pause are not counted")
    }

    @Test func completingASetStartsTheRestTimer() {
        let session = session()

        session.toggleSet(0, at: at(10))

        #expect(session.completedSets == 1)
        #expect(session.restRemaining(at: at(10)) == 90)
        #expect(session.restRemaining(at: at(70)) == 30)
        #expect(session.restRemaining(at: at(100)) == nil, "Rest is over after 90 s")
    }

    @Test func plusFifteenAddsToTheRestTimer() {
        let session = session()
        session.toggleSet(0, at: at(10))

        session.extendRest(at: at(40))

        #expect(session.restRemaining(at: at(40)) == 75)
    }

    @Test func restIsFrozenWhilePaused() {
        let session = session()
        session.toggleSet(0, at: at(10)) // rest ends at 100

        session.togglePause(at: at(40)) // 60 s of rest left
        #expect(session.restRemaining(at: at(200)) == 60)

        session.togglePause(at: at(200))
        #expect(session.restRemaining(at: at(230)) == 30)
    }

    @Test func addSetCopiesTheLastSet() {
        let session = session()
        session.nextExercise()
        session.nextExercise() // Dumbbell Bench Press: 35×10, 37.5×8, 40×8

        session.addSet()

        let sets = session.currentLog?.sets ?? []
        #expect(sets.count == 4)
        #expect(sets.last?.weight == 40)
        #expect(sets.last?.reps == 8)
        #expect(sets.last?.isDone == false)
    }

    @Test func nextExerciseStopsAtTheLastOne() {
        let session = session()

        for _ in 0..<10 { session.nextExercise() }

        #expect(session.isLastExercise)
        #expect(session.currentLog?.exercise.name == "Dumbbell Curl")
    }

    @Test func finishKeepsCompletedSetsAndFindsPersonalRecords() {
        let session = session()
        session.nextExercise()
        session.nextExercise()
        session.toggleSet(2, at: at(600)) // 40 kg × 8 on the bench press

        let workout = session.finish(
            at: at(1800),
            previousBest: [SampleWorkouts.dumbbellBenchPress.id: 35]
        )

        #expect(workout.name == "Upper Body A")
        #expect(workout.duration == 1800)
        #expect(workout.calories == 210)
        #expect(workout.exercises.count == 1, "Exercises with no completed sets are left out")
        #expect(workout.completedSets == 1)
        #expect(workout.volume == 320)
        #expect(workout.personalRecords.map(\.weight) == [40])
    }

    @Test func timedSessionHasNoSets() throws {
        let run = try #require(SampleWorkouts.templates.first { $0.kind == .outdoorRun })
        let session = session(run)

        #expect(run.isTimedSession)
        #expect(session.currentLog == nil)

        let workout = session.finish(at: at(1800), previousBest: [:])
        #expect(workout.exercises.isEmpty)
        #expect(workout.calories == 343) // 9.8 METs × 70 kg × 0.5 h
    }
}

/// The program a coach assigned, shown on the "Continue program" card.
@MainActor
struct AssignedProgramTests {
    private let press = SampleWorkouts.overheadPress

    /// Two weeks with two days each.
    private var assigned: CoachProgram {
        let day = ProgramDay(name: "Push", exercises: [ProgramExercise(exercise: press, sets: 3, target: 8, restSeconds: 80)])
        let week = ProgramWeek(days: [day, ProgramDay(exercises: day.exercises)])
        return CoachProgram(name: "Strong Start", weeks: [week, week.duplicated()], assignedClientIDs: ["me"])
    }

    private func finished(_ planID: String?) -> CompletedWorkout {
        CompletedWorkout(
            name: "Push", kind: .strength, startedAt: .now, duration: 600, calories: 50, exercises: [], planID: planID
        )
    }

    @Test func startsAtTheFirstDay() throws {
        let program = try #require(Program(assigned, coachName: "Coach Tariq", completed: [finished(nil)]))
        #expect(program.name == "Strong Start")
        #expect(program.coachName == "Coach Tariq")
        #expect(program.currentWeek == 1 && program.currentDay == 1)
        #expect(program.progress == 0)
        #expect(program.nextWorkout.name == "Push")
        #expect(program.nextWorkout.exercises.first?.sets.map(\.reps) == [8, 8, 8])
        #expect(program.nextWorkout.restSeconds == 80)
        #expect(program.nextWorkout.estimatedMinutes == 6)
    }

    @Test func finishingEachDayMovesOnUntilNoneIsLeft() throws {
        let coachProgram = assigned
        var completed: [CompletedWorkout] = []
        var seen: [String] = []
        while let program = Program(coachProgram, coachName: "Coach", completed: completed), seen.count < 10 {
            seen.append("\(program.currentWeek).\(program.currentDay)")
            let session = ActiveWorkoutViewModel(plan: program.nextWorkout)
            session.toggleSet(0)
            completed.append(session.finish(at: .now, previousBest: [:]))
        }
        #expect(seen == ["1.1", "1.2", "2.1", "2.2"])
    }

    @Test func aRepeatedOrHeldExerciseIsShownOnce() {
        let day = ProgramDay(exercises: [
            ProgramExercise(exercise: press, sets: 2, target: 10),
            ProgramExercise(exercise: SampleCoaching.plank, sets: 3, target: 30, isTimed: true, restSeconds: 0),
            ProgramExercise(exercise: press, sets: 1, target: 6),
        ])
        let plan = WorkoutPlan(day, id: "day", dayNumber: 2)
        #expect(plan.name == "Day 2")
        #expect(plan.exercises.map(\.exercise.name) == ["Overhead Press", "Plank (seconds)"])
        #expect(plan.exercises.first?.sets.map(\.reps) == [10, 10, 6])
    }

    @Test func aWorkoutSavedBeforeProgramsStillLoads() throws {
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(finished("x"))) as? [String: Any])
        json["planID"] = nil
        let data = try JSONSerialization.data(withJSONObject: json)
        #expect(try JSONDecoder().decode(CompletedWorkout.self, from: data).planID == nil)
    }

    @Test func theStoreMovesOnAfterSavingAndForgetsAnUnassignedProgram() async throws {
        let service = AssignedProgramService(assigned: assigned)
        let store = WorkoutStore(service: service)
        await store.load()
        let first = try #require(store.program)
        #expect(first.currentDay == 1)

        // Ending the workout without doing anything doesn't count as the day.
        let session = ActiveWorkoutViewModel(plan: first.nextWorkout)
        try await store.save(session.finish(at: .now, previousBest: [:]))
        #expect(store.program?.currentDay == 1)

        session.toggleSet(0)
        try await store.save(session.finish(at: .now, previousBest: [:]))
        #expect(store.program?.currentDay == 2)

        service.isOffline = true
        await store.loadProgram()
        #expect(store.program?.currentDay == 2)

        service.isOffline = false
        service.assigned = nil
        await store.loadProgram()
        #expect(store.program == nil)
    }
}

/// Keeps workouts in memory and follows one coach program, which can be taken away.
@MainActor
private final class AssignedProgramService: WorkoutService {
    var assigned: CoachProgram?
    var isOffline = false
    private var saved: [CompletedWorkout] = []

    init(assigned: CoachProgram) { self.assigned = assigned }

    func program(completed: [CompletedWorkout]) async throws -> Program? {
        if isOffline { throw DeadlineError() }
        return assigned.flatMap { Program($0, coachName: "Coach", completed: completed) }
    }
    func templates() async throws -> [WorkoutPlan] { [] }
    func exercises() async throws -> [Exercise] { [] }
    func history() async throws -> [CompletedWorkout] { saved }
    func save(_ workout: CompletedWorkout) async throws { saved.append(workout) }
    func delete(_ id: CompletedWorkout.ID) async throws { saved.removeAll { $0.id == id } }
}

@MainActor
struct WorkoutStoreTests {

    @Test func loadsTheSampleData() async {
        let store = WorkoutStore()

        await store.load()

        #expect(store.hasLoaded)
        #expect(!store.didFailToLoad)
        #expect(store.program?.name == "4-Week Strength Builder")
        #expect(store.templates.count == 4)
        #expect(store.exercises == ExerciseLibrary.all)
        #expect(store.history.map(\.name) == ["Lower Body A", "Upper Body B", "20-min HIIT"])
    }

    @Test func everyQuickStartTileHasAWorkout() async {
        let store = WorkoutStore()
        await store.load()

        for kind in [WorkoutKind.outdoorRun, .strength, .hiit, .yoga] {
            #expect(store.quickStart(kind)?.kind == kind)
        }
    }

    @Test func savingPutsTheWorkoutFirstInHistory() async throws {
        let store = WorkoutStore()
        await store.load()
        let workout = CompletedWorkout(
            name: "Upper Body A", kind: .strength, startedAt: .now, duration: 60, calories: 7, exercises: []
        )

        try await store.save(workout)

        #expect(store.history.first == workout)
        #expect(store.history.count == 4)
    }

    @Test func searchMatchesNamesExercisesAndMuscleGroups() async {
        let store = WorkoutStore()
        await store.load()

        let bench = store.search("bench")
        #expect(bench.workouts.map(\.name).contains("Upper Body A"), "Found through its exercises")
        #expect(bench.workouts.map(\.name).contains("Full Body Strength"))
        #expect(bench.exercises.map(\.name).contains("Dumbbell Bench Press"))
        #expect(bench.exercises.allSatisfy { $0.name.localizedCaseInsensitiveContains("bench") })

        // Every back exercise is found by its body part, case-insensitively.
        let back = store.search("BACK")
        let backExercises = ExerciseLibrary.all.filter { $0.muscleGroup == "Back" }
        #expect(backExercises.allSatisfy { exercise in back.exercises.contains(exercise) })

        #expect(store.search("   ").workouts.isEmpty)
        #expect(store.search("zzz").exercises.isEmpty)
    }

    @Test func editingASavedWorkoutReplacesItInsteadOfAddingAnother() async throws {
        let service = MockWorkoutService()
        let store = WorkoutStore(service: service)
        await store.load()
        let count = store.history.count
        var workout = try #require(store.history.last)
        workout.effort = 2
        workout.notes = "Easier than last time"

        try await store.update(workout)

        #expect(store.workout(id: workout.id) == workout)
        #expect(store.history.count == count)
        #expect(try await service.history().count == count)
    }

    @Test func deletingAWorkoutRemovesItAndItsBestWeight() async throws {
        let service = MockWorkoutService()
        let store = WorkoutStore(service: service)
        await store.load()
        let upperBody = try #require(store.history.first { $0.name == "Upper Body B" })
        #expect(store.bestWeights[SampleWorkouts.latPulldown.id] == 50)

        try await store.delete(upperBody)

        #expect(store.workout(id: upperBody.id) == nil)
        #expect(store.bestWeights[SampleWorkouts.latPulldown.id] == nil)
        #expect(try await service.history().allSatisfy { $0.id != upperBody.id })
    }

    @Test func aFailedDeleteKeepsTheWorkout() async throws {
        let store = WorkoutStore(service: HistoryFailsService(failsHistory: false))
        await store.load()
        let workout = try #require(store.history.first)

        await #expect(throws: (any Error).self) { try await store.delete(workout) }

        #expect(store.workout(id: workout.id) != nil)
    }

    @Test func workoutsCanStillBeStartedWhenOnlyTheHistoryFails() async {
        let store = WorkoutStore(service: HistoryFailsService(failsHistory: true))

        await store.load()

        #expect(!store.didFailToLoad)
        #expect(store.didFailToLoadHistory)
        #expect(!store.allWorkouts.isEmpty)
    }

    @Test func signingOutForgetsTheHistory() async {
        let store = WorkoutStore()
        await store.load()

        store.reset()

        #expect(store.history.isEmpty)
        #expect(!store.hasLoaded, "The next account loads its own")
    }

    @Test func aHistoryThatArrivesAfterSigningOutIsThrownAway() async {
        let service = SlowHistoryService()
        let store = WorkoutStore(service: service)
        // The member signs out while the database is still answering.
        service.whileLoading = { store.reset() }

        await store.load()

        #expect(store.history.isEmpty, "The next account must not get these workouts")
        #expect(!store.hasLoaded, "The next account loads its own")

        service.whileLoading = {}
        await store.load()
        #expect(!store.history.isEmpty)
        #expect(store.hasLoaded)
    }

    @Test func aWorkoutSavedWhileSigningOutStaysOutOfTheNextHistory() async throws {
        let service = SlowHistoryService()
        let store = WorkoutStore(service: service)
        service.whileSaving = { store.reset() }

        try await store.save(SampleWorkouts.history(endingAt: .now)[0])

        #expect(store.history.isEmpty)
    }

    @Test func theHistoryCanBeLoadedAgainAfterItFailed() async {
        let service = SlowHistoryService()
        let store = WorkoutStore(service: service)
        service.whileLoading = { throw DeadlineError() }
        await store.load()
        #expect(store.didFailToLoadHistory)
        #expect(store.history.isEmpty)

        service.whileLoading = {}
        await store.loadHistory()

        #expect(!store.didFailToLoadHistory)
        #expect(!store.history.isEmpty)
    }

    @Test func aWorkoutSurvivesBeingEncodedForTheDatabase() throws {
        let workout = SampleWorkouts.history(endingAt: .now)[1]
        let copy = try Firestore.Decoder().decode(CompletedWorkout.self, from: Firestore.Encoder().encode(workout))
        #expect(copy.id == workout.id)
        #expect(copy.exercises == workout.exercises)
        #expect(copy.effort == workout.effort)
    }

    @Test func failedLoadIsReported() async {
        let store = WorkoutStore(service: FailingWorkoutService())

        await store.load()

        #expect(store.hasLoaded)
        #expect(store.didFailToLoad)
        #expect(store.history.isEmpty)
    }
}

/// Workout service that always fails, to check the store reports load errors.
@MainActor
private struct FailingWorkoutService: WorkoutService {
    struct LoadError: Error {}

    func program(completed: [CompletedWorkout]) async throws -> Program? { throw LoadError() }
    func templates() async throws -> [WorkoutPlan] { throw LoadError() }
    func exercises() async throws -> [Exercise] { throw LoadError() }
    func history() async throws -> [CompletedWorkout] { throw LoadError() }
    func save(_ workout: CompletedWorkout) async throws { throw LoadError() }
    func delete(_ id: CompletedWorkout.ID) async throws { throw LoadError() }
}

/// Runs something while the history is loading or a workout is being saved, e.g. signing out.
@MainActor
private final class SlowHistoryService: WorkoutService {
    var whileLoading: () throws -> Void = {}
    var whileSaving: () -> Void = {}

    func program(completed: [CompletedWorkout]) async throws -> Program? { SampleWorkouts.program }
    func templates() async throws -> [WorkoutPlan] { SampleWorkouts.templates }
    func exercises() async throws -> [Exercise] { SampleWorkouts.exercises }
    func history() async throws -> [CompletedWorkout] {
        try whileLoading()
        return SampleWorkouts.history(endingAt: .now)
    }
    func save(_ workout: CompletedWorkout) async throws { whileSaving() }
    func delete(_ id: CompletedWorkout.ID) async throws {}
}

/// The built-in workouts load, but the database can't be reached for the history or a delete.
@MainActor
private struct HistoryFailsService: WorkoutService {
    let failsHistory: Bool

    func program(completed: [CompletedWorkout]) async throws -> Program? { SampleWorkouts.program }
    func templates() async throws -> [WorkoutPlan] { SampleWorkouts.templates }
    func exercises() async throws -> [Exercise] { SampleWorkouts.exercises }
    func history() async throws -> [CompletedWorkout] {
        if failsHistory { throw DeadlineError() }
        return SampleWorkouts.history(endingAt: .now)
    }
    func save(_ workout: CompletedWorkout) async throws { throw DeadlineError() }
    func delete(_ id: CompletedWorkout.ID) async throws { throw DeadlineError() }
}

/// The exercise library coaches build programs from and members add exercises from.
struct ExerciseLibraryTests {
    @Test func hasMoreThanFiftyRealExercisesWithUniqueIDs() {
        let all = ExerciseLibrary.all
        #expect(all.count >= 50)
        #expect(Set(all.map(\.id)).count == all.count)
        #expect(Set(all.map { $0.name.lowercased() }).count == all.count)
    }

    @Test func everyExerciseHasABodyPartAndFormCues() {
        for exercise in ExerciseLibrary.all {
            #expect(ExerciseLibrary.bodyParts.contains(exercise.muscleGroup), "\(exercise.name)")
            #expect(!exercise.formCues.isEmpty, "\(exercise.name)")
        }
    }

    @Test func mostBodyPartsHaveAtLeastTwelveExercises() {
        let sections = ExerciseLibrary.sections(of: ExerciseLibrary.all)
        #expect(sections.map(\.bodyPart) == ExerciseLibrary.bodyParts)
        // Calves have only a handful of genuinely different exercises.
        for section in sections where section.bodyPart != "Calves" {
            #expect(section.exercises.count >= 12, "\(section.bodyPart)")
        }
    }

    @Test func theOriginalExercisesKeepTheirIDs() {
        let ids = Set(ExerciseLibrary.all.map(\.id))
        for exercise in SampleWorkouts.exercises + [SampleCoaching.plank, SampleCoaching.kneePushUp] {
            #expect(ids.contains(exercise.id))
        }
    }

    @Test func theFullProgramTravelsWithTheAssignedProgram() throws {
        var program = CoachProgram(name: "Strong Start")
        program.weeks[0].days[0].exercises = [ProgramExercise(exercise: SampleWorkouts.gobletSquat, sets: 3, target: 10)]
        let assigned = try #require(Program(program, coachName: "Coach", completed: []))
        let isSamePlan = assigned.plan == program
        #expect(isSamePlan)
    }
}
