import Foundation
import Testing
@testable import Haraka

// Unit tests for Feature 10 · Friend Challenges: dates and ranking, invitations, creating,
// live rank changes and scoring saved workouts.

/// A fixed clock (midday, so adding hours never crosses a day) and stores that use it.
@MainActor
private enum Fixture {
    static let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12)) ?? .now

    static func day(_ offset: Int) -> Date {
        let today = Calendar.current.startOfDay(for: now)
        return Calendar.current.date(byAdding: .day, value: offset, to: today) ?? today
    }

    static func store() async -> ChallengeStore {
        let service = MockChallengeService(now: { now }, liveDelay: .zero)
        let store = ChallengeStore(service: service, now: { now })
        await store.load()
        return store
    }

    static func challenge(startingIn offset: Int, days: Int, scores: [(String, [Int])] = []) -> Challenge {
        Challenge(
            id: "test", name: "Test", kind: .steps, startDate: day(offset), durationDays: days,
            stakes: nil, habitGoal: nil, hostName: "A", invitedGroupName: nil,
            participants: scores.map { ChallengeParticipant(id: $0.0, name: $0.0, dailyScores: $0.1) }
        )
    }
}

@MainActor
struct ChallengeModelTests {

    @Test func phaseAndDaysLeftFollowTheCalendar() {
        let upcoming = Fixture.challenge(startingIn: 1, days: 7)
        let active = Fixture.challenge(startingIn: -3, days: 7)
        let lastDay = Fixture.challenge(startingIn: -6, days: 7)
        let ended = Fixture.challenge(startingIn: -7, days: 7)

        #expect(upcoming.phase(at: Fixture.now) == .upcoming)
        #expect(upcoming.elapsedDays(at: Fixture.now) == 0)
        #expect(active.phase(at: Fixture.now) == .active)
        #expect(active.daysLeft(at: Fixture.now) == 4)
        #expect(active.elapsedDays(at: Fixture.now) == 4)
        #expect(lastDay.daysLeft(at: Fixture.now) == 1)
        #expect(ended.phase(at: Fixture.now) == .ended)
        #expect(ended.daysLeft(at: Fixture.now) == 0)
    }

    @Test func equalScoresShareARank() {
        let challenge = Fixture.challenge(startingIn: 0, days: 3, scores: [
            ("Dana", [10]), ("Bo", [20]), ("Cy", [20]), ("Al", [30]),
        ])

        let standings = challenge.standings(.overall, at: Fixture.now)

        #expect(standings.map(\.participant.name) == ["Al", "Bo", "Cy", "Dana"])
        #expect(standings.map(\.rank) == [1, 2, 2, 4])
    }

    @Test func todayRanksOnlyTodaysScores() {
        let challenge = Fixture.challenge(startingIn: -1, days: 3, scores: [
            ("Al", [100, 1]), ("Bo", [1, 50]),
        ])

        #expect(challenge.standings(.overall, at: Fixture.now).first?.participant.name == "Al")
        #expect(challenge.standings(.today, at: Fixture.now).first?.participant.name == "Bo")
    }

    @Test func peopleWhoHaveNotAcceptedAreNotRanked() {
        var challenge = Fixture.challenge(startingIn: 0, days: 3, scores: [("Al", [5]), ("Bo", [])])
        challenge.participants[1].hasAccepted = false

        #expect(challenge.standings(.overall, at: Fixture.now).map(\.id) == ["Al"])
        #expect(challenge.pendingParticipants.map(\.id) == ["Bo"])
    }

    @Test func teamDaysCountOnlyWhenEveryoneMetTheGoal() {
        let challenge = Fixture.challenge(startingIn: -3, days: 7, scores: [
            ("Al", [1, 1, 0, 1]), ("Bo", [1, 0, 1, 1]),
        ])

        #expect(challenge.teamDaysMet(at: Fixture.now) == 2)
    }

    @Test func draftNeedsANameAndSomeoneToInvite() {
        var draft = ChallengeDraft()
        #expect(!draft.isValid)

        draft.name = "   "
        draft.friendIDs = ["ali"]
        #expect(!draft.isValid, "A name of spaces is empty")

        draft.name = "Walk off"
        #expect(draft.isValid)

        draft.friendIDs = []
        #expect(!draft.isValid)

        draft.groupID = "morning-runners"
        #expect(draft.isValid, "A whole group can be invited instead of friends")
    }
}

@MainActor
struct ChallengeStoreTests {

    @Test func sampleDataIsSortedIntoTheThreeFilters() async {
        let store = await Fixture.store()

        #expect(store.challenges(in: .active).map(\.id) == ["hydration-hero", SampleChallenges.stepsBattleID])
        #expect(store.challenges(in: .invites).map(\.id) == ["thirty-minute-workouts", "active-week"])
        #expect(store.challenges(in: .completed).map(\.id) == ["weekend-step-off"])
        #expect(store.challenge(id: "hydration-hero")?.teamDaysMet(at: Fixture.now) == 9)
    }

    @Test func acceptingMovesAnInvitationToActive() async throws {
        let store = await Fixture.store()
        let invitation = try #require(store.challenge(id: "active-week"))

        try await store.accept(invitation)

        #expect(store.challenges(in: .active).contains { $0.id == invitation.id })
        #expect(!store.challenges(in: .invites).contains { $0.id == invitation.id })
    }

    @Test func decliningRemovesTheInvitation() async throws {
        let store = await Fixture.store()
        let invitation = try #require(store.challenge(id: "active-week"))

        try await store.decline(invitation)

        #expect(store.challenge(id: invitation.id) == nil)
    }

    @Test func aMemberCanLeaveSomeoneElsesChallengeButNotCancelIt() async throws {
        let service = MockChallengeService(now: { Fixture.now }, liveDelay: nil)
        let store = ChallengeStore(service: service, now: { Fixture.now })
        await store.load()
        let battle = try #require(store.challenge(id: SampleChallenges.stepsBattleID))
        #expect(!store.isHost(of: battle))
        #expect(store.canLeave(battle))

        await #expect(throws: ChallengeError.notAllowed) { try await store.cancel(battle) }
        #expect(store.challenge(id: battle.id) != nil, "Nothing changed")

        try await store.leave(battle)
        #expect(store.challenge(id: battle.id) == nil)
        await store.load()
        #expect(store.challenge(id: battle.id) == nil, "It doesn't come back")
    }

    @Test func theHostCancelsButCannotLeave() async throws {
        let store = await Fixture.store()
        var draft = ChallengeDraft()
        draft.name = "Office Walk"
        draft.friendIDs = ["ali"]
        let created = try await store.create(draft)
        #expect(store.isHost(of: created))

        await #expect(throws: ChallengeError.notAllowed) { try await store.leave(created) }

        try await store.cancel(created)
        #expect(store.challenge(id: created.id) == nil)
    }

    @Test func invitationsAndFinishedChallengesCannotBeLeft() async throws {
        let store = await Fixture.store()
        let invitation = try #require(store.challenge(id: "active-week"))
        let finished = try #require(store.challenge(id: "weekend-step-off"))

        #expect(!store.canLeave(invitation), "It is declined instead")
        #expect(!store.canLeave(finished))
    }

    @Test func aChallengeTheHostCancelledLeavesTheOpenLeaderboard() async throws {
        let store = ChallengeStore(service: CancelledChallengeService(), now: { Fixture.now })
        await store.load()
        #expect(store.challenge(id: "test") != nil)

        await store.observe("test")

        #expect(store.challenge(id: "test") == nil)
    }

    @Test func anInvitationTheHostCancelledGoesAway() async throws {
        let store = ChallengeStore(service: CancelledChallengeService(), now: { Fixture.now })
        await store.load()
        let challenge = try #require(store.challenge(id: "test"))

        await #expect(throws: ChallengeError.notFound, "The member is told") { try await store.accept(challenge) }
        #expect(store.challenges.isEmpty)

        await store.load()
        try await store.decline(challenge)
        #expect(store.challenges.isEmpty, "Declining it is simply done")
    }

    @Test func aFailedRefreshKeepsTheList() async throws {
        let service = CancelledChallengeService()
        let store = ChallengeStore(service: service, now: { Fixture.now })
        await store.load()

        service.isOffline = true
        await store.load()

        #expect(!store.didFailToLoad)
        #expect(store.challenges.count == 1)
    }

    @Test func friendsWithUnknownStepsAreSuggestedInTheirOrder() async {
        let store = ChallengeStore(service: CancelledChallengeService(), now: { Fixture.now })
        await store.load()

        #expect(store.suggestedFriends().map(\.id) == ["b", "a"])
    }

    @Test func creatingStartsTodayWithFriendsStillToAnswer() async throws {
        let store = await Fixture.store()
        var draft = ChallengeDraft()
        draft.name = "  Office Walk  "
        draft.duration = .twoWeeks
        draft.friendIDs = ["ali", "tariq"]

        let created = try await store.create(draft)

        #expect(created.name == "Office Walk")
        #expect(created.durationDays == 14)
        #expect(created.stakes == nil)
        #expect(created.startDate == Fixture.day(0))
        #expect(created.acceptedParticipants.map(\.id) == [store.member.id])
        #expect(created.pendingParticipants.map(\.id) == ["ali", "tariq"])
        #expect(store.challenges(in: .active).contains { $0.id == created.id })
    }

    @Test func anIncompleteDraftIsRejected() async {
        let store = await Fixture.store()

        await #expect(throws: ChallengeError.invalidDraft) {
            try await store.create(ChallengeDraft())
        }
    }

    @Test func newStepsMoveTheMemberUpAndReportTheGap() async throws {
        let store = await Fixture.store()
        let id = SampleChallenges.stepsBattleID
        let before = try #require(store.challenge(id: id))
        #expect(store.myStanding(in: before)?.rank == 3)

        await store.observe(id)

        let after = try #require(store.challenge(id: id))
        #expect(store.myStanding(in: after)?.rank == 2)
        #expect(store.myStanding(in: after)?.score == 41_200)
        let change = try #require(store.rankChange)
        #expect(change.movedUp)
        #expect(change.previousRank == 3)
        #expect(change.aheadName == "Khalid A.")
        #expect(change.gap == 4_680)

        // The sample change arrives once only.
        store.clearRankChange()
        await store.observe(id)
        #expect(store.rankChange == nil)
    }

    @Test func savedWorkoutsScoreOnTheDayTheyWereDone() async throws {
        let store = await Fixture.store()
        var draft = ChallengeDraft()
        draft.name = "Gym week"
        draft.kind = .workouts
        draft.friendIDs = ["ali"]
        let created = try await store.create(draft)

        await store.recordActivity([
            workout(at: Fixture.now, minutes: 40),
            workout(at: Fixture.now, minutes: 20),
            workout(at: Fixture.day(-1), minutes: 30),
        ])

        let updated = try #require(store.challenge(id: created.id))
        #expect(updated.participant(id: store.member.id)?.dailyScores == [2], "Yesterday was before the start")
    }

    @Test func activeMinutesAddUpWorkoutDurations() async throws {
        let store = await Fixture.store()
        var draft = ChallengeDraft()
        draft.name = "Move more"
        draft.kind = .activeMinutes
        draft.friendIDs = ["ali"]
        let created = try await store.create(draft)

        await store.recordActivity([
            workout(at: Fixture.now, minutes: 40),
            workout(at: Fixture.now, minutes: 20),
        ])

        #expect(store.challenge(id: created.id)?.participant(id: store.member.id)?.total == 60)
    }

    @Test func invitedFriendsReplyWhileTheLeaderboardIsOpen() async throws {
        let store = await Fixture.store()
        var draft = ChallengeDraft()
        draft.name = "Walk off"
        draft.friendIDs = ["ali", "tariq"]
        let created = try await store.create(draft)

        await store.observe(created.id)

        let updated = try #require(store.challenge(id: created.id))
        #expect(updated.pendingParticipants.isEmpty)
        #expect(updated.acceptedParticipants.count == 3)
        #expect(updated.participant(id: "ali")?.total == 4_440)
    }

    @Test func invitingAGroupInvitesItsMembers() async throws {
        let store = await Fixture.store()
        var draft = ChallengeDraft()
        draft.name = "Group walk"
        draft.groupID = "morning-runners"

        let created = try await store.create(draft)

        #expect(created.pendingParticipants.map(\.id) == ["mohammed", "fatima"])
        #expect(created.invitedGroupName == "Morning Runners")
    }

    @Test func aHabitChallengeKeepsItsDailyGoal() async throws {
        let store = await Fixture.store()
        var draft = ChallengeDraft()
        draft.name = "Hydrate"
        draft.kind = .habit
        draft.habitGoal = "  8 glasses  "
        draft.friendIDs = ["ali"]

        let created = try await store.create(draft)

        #expect(created.habitGoal == "8 glasses")
    }

    @Test func loggingStepsReplacesTodaysTotal() async throws {
        let store = await Fixture.store()
        var draft = ChallengeDraft()
        draft.name = "Steps"
        draft.friendIDs = ["ali"]
        let created = try await store.create(draft)

        try await store.logToday(5_000, in: created)
        let first = try #require(store.challenge(id: created.id))
        try await store.logToday(6_000, in: first)

        let updated = try #require(store.challenge(id: created.id))
        #expect(store.todayScore(in: updated) == 6_000)
        #expect(updated.participant(id: store.member.id)?.total == 6_000)
    }

    @Test func aHabitCountsOncePerDay() async throws {
        let store = await Fixture.store()
        let habit = try #require(store.challenge(id: "hydration-hero"))
        #expect(store.todayScore(in: habit) == 0)

        try await store.logToday(5, in: habit)

        let updated = try #require(store.challenge(id: habit.id))
        #expect(store.todayScore(in: updated) == 1)
        #expect(updated.teamDaysMet(at: Fixture.now) == 9, "The others haven't done today yet")
    }

    @Test func workoutChallengesCannotBeLoggedByHand() async throws {
        let store = await Fixture.store()
        var draft = ChallengeDraft()
        draft.name = "Gym"
        draft.kind = .workouts
        draft.friendIDs = ["ali"]
        let created = try await store.create(draft)

        #expect(!store.canLogToday(created))
    }

    @Test func suggestionsAreTheFriendsClosestToTheMembersLevel() async {
        let store = await Fixture.store()

        #expect(store.suggestedFriends().map(\.id) == ["mohammed", "khalid", "ali"])
    }

    @Test func failedLoadIsReported() async {
        let store = ChallengeStore(service: FailingChallengeService())

        await store.load()

        #expect(store.hasLoaded)
        #expect(store.didFailToLoad)
        #expect(store.challenges.isEmpty)
    }

    private func workout(at date: Date, minutes: Int) -> CompletedWorkout {
        CompletedWorkout(
            name: "Test", kind: .strength, startedAt: date, duration: TimeInterval(minutes * 60),
            calories: 100, exercises: [], effort: 3
        )
    }
}

@MainActor
struct ChallengeFormatTests {

    @Test func rankToastNamesThePersonAhead() {
        let change = RankChange(challengeID: "test", previousRank: 3, rank: 2, aheadName: "Khalid A.", gap: 4_680)

        let text = ChallengeFormat.rankChange(change, kind: .steps)

        #expect(text.contains("#2"))
        #expect(text.contains(4_680.formatted()))
        #expect(text.hasSuffix("behind Khalid"))
    }

    @Test func typedStepsIgnoreSeparatorsAndAcceptArabicDigits() {
        #expect(ChallengeFormat.steps(from: "9,000") == 9_000)
        #expect(ChallengeFormat.steps(from: "٩٠٠٠") == 9_000)
        #expect(ChallengeFormat.steps(from: "") == nil)
    }

    @Test func titlesFollowTheMockups() {
        var challenge = Fixture.challenge(startingIn: 0, days: 7)
        challenge.name = "Steps Battle"
        #expect(ChallengeFormat.cardTitle(challenge) == "Steps Battle · Weekly")
        #expect(ChallengeFormat.headline(challenge) == "Weekly Steps Battle")

        challenge.name = "Active Week"
        #expect(ChallengeFormat.headline(challenge) == "Active Week")

        challenge.durationDays = 14
        #expect(ChallengeFormat.cardTitle(challenge) == "Active Week · 14 days")
    }

    @Test func cardNamesTheFirstTwoOthersThenCountsTheRest() {
        let challenge = Fixture.challenge(startingIn: 0, days: 3, scores: [
            ("Khalid", []), ("me", []), ("Ali", []), ("Tariq", []), ("Mohammed", []), ("Fatima", []),
        ])

        #expect(ChallengeFormat.names(in: challenge, excluding: "me") == "Khalid, Ali +4")
    }
}

/// One challenge, which its host cancels while the leaderboard is open. Real friends, so no steps.
@MainActor
private final class CancelledChallengeService: ChallengeService {
    let member = Friend(id: "me", name: "Me")
    var isOffline = false

    func challenges() async throws -> [Challenge] {
        if isOffline { throw DeadlineError() }
        return [Fixture.challenge(startingIn: 0, days: 3, scores: [("me", [1]), ("b", [2])])]
    }
    func friends() async throws -> [Friend] { [Friend(id: "b", name: "Bo"), Friend(id: "a", name: "Al")] }
    func friendGroups() async throws -> [FriendGroup] { [] }
    func create(_ draft: ChallengeDraft) async throws -> Challenge { throw ChallengeError.invalidDraft }
    func accept(_ challengeID: Challenge.ID) async throws -> Challenge { throw ChallengeError.notFound }
    func decline(_ challengeID: Challenge.ID) async throws { throw ChallengeError.notFound }
    func leave(_ challengeID: Challenge.ID) async throws {}
    func cancel(_ challengeID: Challenge.ID) async throws {}
    func record(_ dailyScores: [Int], for challengeID: Challenge.ID) async throws -> Challenge {
        throw ChallengeError.notFound
    }
    func sendCheer(to challengeID: Challenge.ID) async throws {}
    func liveUpdates(for challengeID: Challenge.ID) -> AsyncStream<Challenge?> {
        AsyncStream {
            $0.yield(nil)
            $0.finish()
        }
    }
}

/// Challenge service that always fails, to check the store reports load errors.
@MainActor
private struct FailingChallengeService: ChallengeService {
    struct LoadError: Error {}

    let member = Friend(id: "me", name: "Me", level: 1, averageDailySteps: 0)

    func challenges() async throws -> [Challenge] { throw LoadError() }
    func friends() async throws -> [Friend] { throw LoadError() }
    func friendGroups() async throws -> [FriendGroup] { throw LoadError() }
    func create(_ draft: ChallengeDraft) async throws -> Challenge { throw LoadError() }
    func accept(_ challengeID: Challenge.ID) async throws -> Challenge { throw LoadError() }
    func decline(_ challengeID: Challenge.ID) async throws { throw LoadError() }
    func leave(_ challengeID: Challenge.ID) async throws { throw LoadError() }
    func cancel(_ challengeID: Challenge.ID) async throws { throw LoadError() }
    func record(_ dailyScores: [Int], for challengeID: Challenge.ID) async throws -> Challenge { throw LoadError() }
    func sendCheer(to challengeID: Challenge.ID) async throws { throw LoadError() }
    func liveUpdates(for challengeID: Challenge.ID) -> AsyncStream<Challenge?> { AsyncStream { $0.finish() } }
}
