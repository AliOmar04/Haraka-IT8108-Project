import Foundation
import Testing
@testable import Haraka

// Unit tests for Feature 13 · Coach Programs & Client Feedback: program editing, the coach
// dashboard's numbers and "Needs attention" list, feedback, nudges and assigning programs.

@MainActor
struct CoachProgramTests {
    private let squat = ProgramExercise.standard(SampleWorkouts.gobletSquat)
    private let row = ProgramExercise.standard(SampleWorkouts.dumbbellRow)

    @Test func newProgramStartsWithOneEmptyWeekAndCannotBeSaved() {
        let program = CoachProgram()

        #expect(program.weeks.count == 1)
        #expect(program.daysPerWeek == 1)
        #expect(program.isDraft)
        #expect(!program.canSave)
    }

    @Test func savingNeedsANameAndAnExercise() {
        var program = CoachProgram(name: "   ")
        program.add(squat, week: 0, day: 0)
        #expect(!program.canSave) // blank name

        program.name = "Beginner Strength"
        #expect(program.canSave)
    }

    @Test func addingAWeekCopiesTheLastWeekWithNewIdentities() {
        var program = CoachProgram(name: "Strength")
        program.add(squat, week: 0, day: 0)

        program.addWeek()

        #expect(program.weeks.count == 2)
        #expect(program.weeks[1].days[0].exercises.map(\.exercise) == [SampleWorkouts.gobletSquat])
        #expect(program.weeks[1].id != program.weeks[0].id)
        #expect(program.weeks[1].days[0].exercises[0].id != squat.id)

        // Editing the copy leaves week 1 unchanged.
        var heavier = program.weeks[1].days[0].exercises[0]
        heavier.target = 12
        program.update(heavier, week: 1, day: 0)
        #expect(program.weeks[0].days[0].exercises[0].target == 10)
    }

    @Test func theLastWeekCannotBeRemoved() {
        var program = CoachProgram()
        program.removeWeek(at: 0)
        #expect(program.weeks.count == 1)

        program.addWeek()
        program.removeWeek(at: 1)
        #expect(program.weeks.count == 1)
    }

    @Test func exercisesMoveWithinTheirDayAndStopAtTheEnds() {
        var program = CoachProgram()
        program.add(squat, week: 0, day: 0)
        program.add(row, week: 0, day: 0)

        program.move(row.id, by: -1, week: 0, day: 0)
        #expect(program.weeks[0].days[0].exercises.map(\.id) == [row.id, squat.id])

        program.move(row.id, by: -1, week: 0, day: 0) // already first
        #expect(program.weeks[0].days[0].exercises.map(\.id) == [row.id, squat.id])

        program.remove(row.id, week: 0, day: 0)
        #expect(program.weeks[0].days[0].exercises.map(\.id) == [squat.id])
    }

    @Test func outOfRangeEditsAreIgnored() {
        var program = CoachProgram()
        program.add(squat, week: 3, day: 0)
        program.add(squat, week: 0, day: 5)
        program.addDay(toWeek: 9)

        #expect(program.exerciseCount == 0)
        #expect(program.daysPerWeek == 1)
    }

    @Test func feedbackNeedsACueOrText() {
        #expect(!CoachFeedback.canSend(cues: [], message: "  \n"))
        #expect(CoachFeedback.canSend(cues: [.kneesOut], message: ""))
        #expect(CoachFeedback.canSend(cues: [], message: "Nice work"))
    }

    @Test func averageHeartRateMatchesTheMockup() throws {
        let fatima = try #require(SampleCoaching.clientWorkouts(endingAt: .now).first { $0.clientID == SampleCoaching.fatima.id })

        #expect(fatima.averageHeartRate == 132)
        #expect(fatima.workout.completedSets == 9)
        #expect(fatima.plannedSets == 9)
        #expect(ClientWorkout(clientID: "x", workout: fatima.workout, plannedSets: 1, heartRate: []).averageHeartRate == nil)
    }
}

@MainActor
struct CoachStoreTests {
    /// A fixed "now" at 2 pm, so "today" and "next session" don't depend on when the tests run.
    private let now = Calendar.current.date(bySettingHour: 14, minute: 10, second: 0, of: .now) ?? .now

    private func loadedStore() async -> CoachStore {
        let store = CoachStore(service: MockCoachService(now: now), now: { now })
        await store.load()
        return store
    }

    @Test func loadsTheSampleData() async {
        let store = await loadedStore()

        #expect(store.hasLoaded)
        #expect(!store.didFailToLoad)
        #expect(store.clients.count == 8)
        #expect(store.programs.count == 4)
        #expect(store.exerciseLibrary.contains(SampleCoaching.plank))
        #expect(store.exerciseLibrary.contains(SampleWorkouts.gobletSquat))
    }

    @Test func dashboardNumbersComeFromTheData() async {
        let store = await loadedStore()

        #expect(store.activeClientCount == 8)
        // Fatima's and Yusuf's workouts (Layla's is reviewed) plus Hassan's AI plan.
        #expect(store.toReviewCount == 3)
        #expect(store.sessionsToday.count == 4)
        #expect(store.enrolledClientCount == 8)
    }

    @Test func nextSessionIsNoorasUpcomingOnlineSession() async throws {
        let store = await loadedStore()
        let next = try #require(store.nextSession)

        #expect(next.clientID == SampleCoaching.noora.id)
        #expect(next.mode == .online)
        #expect(next.start > now)
        // At least 30 minutes away, on the half hour.
        #expect(next.start.timeIntervalSince(now) >= 30 * 60)
        #expect(Calendar.current.component(.minute, from: next.start) % 30 == 0)
    }

    @Test func needsAttentionIsInPriorityOrder() async {
        let store = await loadedStore()
        let items = store.attentionItems

        #expect(items.map(\.client.name) == ["Fatima K.", "Omar B.", "Hassan A.", "Yusuf M."])
        #expect(items[0].detail == "Goblet squat")
        #expect(items[0].hasFormVideo)
        #expect(items[3].detail == "Full Body A")
        #expect(!items[3].hasFormVideo)
        #expect(items[1].kind == .missedWorkouts(3))
        #expect(items[2].kind == .aiPlan)
    }

    @Test func sendingFeedbackReviewsTheWorkout() async throws {
        let store = await loadedStore()
        guard case .reviewWorkout(let workoutID) = store.attentionItems[0].kind else {
            Issue.record("Fatima's workout should be first")
            return
        }

        try await store.sendFeedback(cues: [.slowDown, .kneesOut], message: "  Push knees out.  ", for: workoutID)

        let feedback = try #require(store.clientWorkout(id: workoutID)?.feedback)
        #expect(feedback.cues == [.kneesOut, .slowDown]) // chip order, not tap order
        #expect(feedback.message == "Push knees out.")
        #expect(feedback.sentAt == now)
        #expect(!store.attentionItems.contains { $0.client.id == SampleCoaching.fatima.id })
        #expect(store.toReviewCount == 2)
    }

    @Test func emptyFeedbackIsNotSent() async throws {
        let store = await loadedStore()
        guard case .reviewWorkout(let workoutID) = store.attentionItems[0].kind else { return }

        try await store.sendFeedback(cues: [], message: " ", for: workoutID)

        #expect(store.clientWorkout(id: workoutID)?.isReviewed == false)
    }

    @Test func nudgingRemovesTheMissedWorkoutsTask() async throws {
        let store = await loadedStore()

        try await store.nudge(SampleCoaching.omar.id)

        #expect(!store.attentionItems.contains { $0.kind == .missedWorkouts(3) })
    }

    @Test func savingANewProgramAddsItAndEditingReplacesIt() async throws {
        let store = await loadedStore()
        var program = CoachProgram(name: "Core Basics")
        program.add(.standard(SampleCoaching.plank), week: 0, day: 0)

        try await store.save(program)
        #expect(store.programs.count == 5)
        #expect(store.program(id: program.id)?.isDraft == true)

        program.level = .advanced
        try await store.save(program)
        #expect(store.programs.count == 5)
        #expect(store.program(id: program.id)?.level == .advanced)
    }

    @Test func assigningMovesClientsFromTheirOldProgram() async throws {
        let store = await loadedStore()
        let mobility = SampleCoaching.mobilityReset

        try await store.assign(mobility, to: [SampleCoaching.fatima.id, SampleCoaching.omar.id])

        #expect(store.program(id: mobility.id)?.assignedClientIDs == [SampleCoaching.fatima.id, SampleCoaching.omar.id])
        #expect(store.program(for: SampleCoaching.fatima.id)?.id == mobility.id)
        #expect(store.program(id: SampleCoaching.beginnerStrength.id)?.assignedClientIDs.contains(SampleCoaching.fatima.id) == false)
        #expect(store.program(id: SampleCoaching.strengthBuilder.id)?.assignedClientIDs.contains(SampleCoaching.omar.id) == false)
        #expect(store.enrolledClientCount == 8)
    }

    @Test func removingAClientKeepsTheProgramAndTheirHistory() async throws {
        let store = await loadedStore()
        let fatima = SampleCoaching.fatima.id
        let before = store.progress(for: fatima)
        #expect(before.workouts > 0)

        try await store.unassign(fatima)

        #expect(store.program(for: fatima) == nil)
        let program = try #require(store.program(id: SampleCoaching.beginnerStrength.id))
        #expect(!program.assignedClientIDs.contains(fatima))
        #expect(program.assignedClientIDs.count == 2)
        #expect(store.progress(for: fatima) == before)
    }

    @Test func removingTheLastClientTurnsTheProgramBackIntoADraft() async throws {
        let store = await loadedStore()
        try await store.unassign(SampleCoaching.hassan.id)
        let program = try #require(store.program(id: SampleCoaching.tenKPrep.id))
        #expect(program.isDraft)
    }

    @Test func progressComparesSetsDoneWithSetsPlanned() async {
        let store = await loadedStore()
        let progress = store.progress(for: SampleCoaching.fatima.id)
        #expect(progress.plannedSets == 9)
        #expect(progress.completedSets <= progress.plannedSets)
        #expect((0...1).contains(progress.fraction))
        #expect(store.progress(for: SampleCoaching.omar.id).fraction == 0)
    }

    @Test func memberSeesOnlyTheirOwnWorkoutsAndTheCoachsFeedback() async throws {
        let store = await loadedStore()
        let me = CoachStore.demoMemberClientID
        let mine = store.workouts(forMember: me)
        #expect(!mine.isEmpty)
        #expect(mine.allSatisfy { $0.clientID == me })
        #expect(store.feedback(forMember: me).isEmpty)

        let workout = try #require(mine.first)
        try await store.sendFeedback(cues: [.greatDepth], message: "Nice work", for: workout.id)
        let received = store.feedback(forMember: me)
        #expect(received.count == 1)
        #expect(received.first?.feedback.message == "Nice work")
    }

    @Test func uploadedFormVideoIsSavedOnTheWorkout() async throws {
        let store = await loadedStore()
        let workout = try #require(store.workouts(forMember: CoachStore.demoMemberClientID).first)
        let url = try #require(URL(string: "https://res.cloudinary.com/sample/video/upload/squat"))
        try await store.attachFormVideo(url, exercise: "Romanian deadlift", to: workout.id)
        let saved = try #require(store.clientWorkout(id: workout.id))
        #expect(saved.formVideoURL == url)
        #expect(saved.formVideoExercise == "Romanian deadlift")
    }

    @Test func failedLoadIsReported() async {
        let store = CoachStore(service: FailingCoachService())
        await store.load()

        #expect(store.hasLoaded)
        #expect(store.didFailToLoad)
        #expect(store.attentionItems.isEmpty)
    }
}

/// A coach service whose loads always fail, to check the error state.
private final class FailingCoachService: CoachService {
    struct LoadError: Error {}

    func clients() async throws -> [Client] { throw LoadError() }
    func programs() async throws -> [CoachProgram] { throw LoadError() }
    func clientWorkouts() async throws -> [ClientWorkout] { throw LoadError() }
    func sessions() async throws -> [CoachSession] { throw LoadError() }
    func exerciseLibrary() async throws -> [Exercise] { throw LoadError() }
    func save(_ program: CoachProgram) async throws { throw LoadError() }
    func send(_ feedback: CoachFeedback, for workoutID: ClientWorkout.ID) async throws { throw LoadError() }
    func attachFormVideo(_ url: URL, exercise: String, to workoutID: ClientWorkout.ID) async throws { throw LoadError() }
    func nudge(_ clientID: Client.ID) async throws { throw LoadError() }
}
