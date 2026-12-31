import Foundation
import Testing
@testable import Haraka

// Unit tests for achievements: XP, levels, what unlocks each badge, milestones and records.

@MainActor
struct XPTests {

    @Test func everyActionEarnsItsXP() {
        let stats = ActivityStats(workouts: 2, personalRecords: 1, habitsDone: 3, challengesFinished: 1)
        #expect(XPMath.xp(for: stats, badges: [Badge]()) == 2 * 50 + 25 + 3 * 10 + 100)
        #expect(XPMath.xp(for: stats, badges: [.firstRun]) == 255 + Badge.firstRun.xp)
    }

    @Test(arguments: [(0, 1), (99, 1), (100, 2), (299, 2), (300, 3), (2_340, 7), (4_500, 10)])
    func levels(xp: Int, level: Int) {
        #expect(XPMath.level(for: xp) == level)
    }

    @Test func theBarFillsWithinALevel() {
        #expect(XPMath.share(of: 100) == 0)
        #expect(XPMath.share(of: 200) == 0.5)
    }
}

@MainActor
struct ActivityStatsTests {
    private let calendar = Calendar.current
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 20)) ?? .now }

    private func workout(hour: Int, kind: WorkoutKind = .strength) -> CompletedWorkout {
        CompletedWorkout(
            name: "Workout", kind: kind,
            startedAt: calendar.date(bySettingHour: hour, minute: 0, second: 0, of: now) ?? now,
            duration: 1_800, calories: 200, exercises: []
        )
    }

    private func stats(workouts: [CompletedWorkout] = [], habits: [Habit] = [], challenges: [Challenge] = []) -> ActivityStats {
        ActivityStats(workouts: workouts, habits: habits, activitiesJoined: 0, challenges: challenges, memberID: "me", now: now)
    }

    @Test func workoutsAreCountedByKindAndTime() {
        let result = stats(workouts: [workout(hour: 6), workout(hour: 7), workout(hour: 18, kind: .outdoorRun)])
        #expect(result.workouts == 3)
        #expect(result.earlyWorkouts == 1)
        #expect(result.runs == 1)
    }

    @Test func aDayCountsOnceForAKindEvenWithTwoGoals() {
        func water(_ days: Set<String>) -> Habit {
            Habit(kind: .water, plans: [], createdOn: "2026-11-20", deletedOn: "2026-11-30", doneDays: days)
        }
        let result = stats(habits: [water(["2026-11-21", "2026-11-22"]), water(["2026-11-22"])])
        #expect(result.waterDays == 2)
        #expect(result.habitsDone == 3)
    }

    @Test func ramadanDaysAreRecognised() {
        // Ramadan 1447 began on 18 February 2026.
        #expect(ActivityStats.isInRamadan("2026-02-25"))
        #expect(!ActivityStats.isInRamadan("2026-02-10"))
        #expect(!ActivityStats.isInRamadan("not a day"))
    }

    @Test func onlyAFinishedChallengeInFirstPlaceIsWon() {
        func challenge(startDaysAgo: Int, mine: Int, ali: Int = 5) -> Challenge {
            Challenge(
                id: "\(startDaysAgo)-\(mine)-\(ali)", name: "Steps", kind: .steps,
                startDate: calendar.date(byAdding: .day, value: -startDaysAgo, to: calendar.startOfDay(for: now)) ?? now,
                durationDays: 3, hostName: "Me",
                participants: [
                    ChallengeParticipant(id: "me", name: "Me", dailyScores: [mine]),
                    ChallengeParticipant(id: "ali", name: "Ali", dailyScores: [ali]),
                ]
            )
        }
        let result = stats(challenges: [
            challenge(startDaysAgo: 10, mine: 9), challenge(startDaysAgo: 10, mine: 1), challenge(startDaysAgo: 1, mine: 9),
        ])
        #expect(result.challengesFinished == 2)
        #expect(result.challengesWon == 1)

        let nobodyScored = stats(challenges: [challenge(startDaysAgo: 10, mine: 0, ali: 0)])
        #expect(nobodyScored.challengesFinished == 1)
        #expect(nobodyScored.challengesWon == 0)
    }

    /// Every new account starts with the sample challenges, and one of them is already won.
    @Test func sampleChallengesEarnNothing() {
        let me = Friend(id: "me", name: "Me")
        let samples = SampleChallenges.challenges(around: now, calendar: calendar, member: me)
        let later = calendar.date(byAdding: .day, value: 30, to: now) ?? now
        for date in [now, later] {
            let result = ActivityStats(
                workouts: [], habits: [], activitiesJoined: 0, challenges: samples, memberID: "me", now: date
            )
            #expect(result == ActivityStats())
        }
    }
}

@MainActor
struct AchievementStoreTests {

    @Test func reachingABadgeUnlocksItOnce() async throws {
        let service = MockAchievementService(earned: [:])
        let store = AchievementStore(service: service)
        await store.load()

        await store.update(with: ActivityStats(runs: 1))
        #expect(store.celebrations == [.firstRun])
        #expect(try await service.earnedBadges().keys.contains(.firstRun))

        store.finishCelebration()
        await store.update(with: ActivityStats(runs: 2))
        #expect(store.celebrations.isEmpty)
    }

    @Test func nothingUnlocksBeforeTheEarnedBadgesAreKnown() async {
        let store = AchievementStore(service: MockAchievementService(earned: [.firstRun: .now]))
        await store.update(with: ActivityStats(runs: 1))
        #expect(store.celebrations.isEmpty)
        await store.load()
        #expect(store.celebrations.isEmpty, "It was already earned")
    }

    @Test func aBadgeUnlockedWhileLoadingIsSavedSoItIsCelebratedOnce() async throws {
        let service = MockAchievementService(earned: [:])
        let store = AchievementStore(service: service)
        await store.update(with: ActivityStats(runs: 1))
        await store.load()
        #expect(store.celebrations == [.firstRun])

        // The next launch.
        let relaunched = AchievementStore(service: service)
        await relaunched.update(with: ActivityStats(runs: 1))
        await relaunched.load()
        #expect(relaunched.celebrations.isEmpty)
    }

    @Test func badgesStayWhenTheStreakEnds() async {
        let store = AchievementStore(service: MockAchievementService(earned: [:]))
        await store.load()
        await store.update(with: ActivityStats(longestStreak: 7))
        await store.update(with: ActivityStats(longestStreak: 0))
        #expect(store.earned[.weekStreak] != nil)
        #expect(store.progress(of: .weekStreak) == 7)
    }

    @Test func badgeXPCanCompleteLevel10() async {
        let store = AchievementStore(service: MockAchievementService(earned: [:]))
        await store.load()
        // 4,450 XP is level 9; the First Run badge adds the last 50.
        await store.update(with: ActivityStats(runs: 1, habitsDone: 445))
        #expect(store.celebrations == [.firstRun, .level10])
    }

    @Test func theNextBadgeIsTheClosestLockedOne() async {
        let store = AchievementStore(service: MockAchievementService(earned: [.weekStreak: .now]))
        await store.load()
        await store.update(with: ActivityStats(longestStreak: 7, waterDays: 6, mindfulDays: 3))
        #expect(store.nextBadge == .hydrated)
    }

    /// The sample member must not be met by a celebration when the demo opens.
    @Test func sampleDataUnlocksNothingAtLaunch() async throws {
        let habits = HabitStore(), wellness = WellnessStore(), workouts = WorkoutStore(), challenges = ChallengeStore()
        await habits.load()
        await wellness.load()
        await workouts.load()
        await challenges.load()
        await habits.sync(with: wellness.days)
        let store = AchievementStore()
        await store.load()
        await store.update(with: ActivityStats(
            workouts: workouts.history, habits: habits.habits, activitiesJoined: 0,
            challenges: challenges.challenges, memberID: challenges.member.id, now: .now
        ))
        #expect(store.celebrations.isEmpty)
        #expect(store.nextBadge == .hydrated)

        // Three more glasses reach the water target for the seventh time.
        try await wellness.log(QuickLogEntry(kind: .water(glasses: 3)))
        await habits.sync(with: wellness.days)
        await store.update(with: ActivityStats(
            workouts: workouts.history, habits: habits.habits, activitiesJoined: 0,
            challenges: challenges.challenges, memberID: challenges.member.id, now: .now
        ))
        #expect(store.celebrations == [.hydrated])
    }
}

@MainActor
struct MilestoneTests {

    @Test func milestonesAimForTheNextTotal() {
        let all = Milestone.all(for: ActivityStats(workouts: 10, habitsDone: 9, challengesFinished: 80))
        #expect(all.first { $0.kind == .workouts }?.goal == 25)
        #expect(all.first { $0.kind == .habits }?.goal == 10)
        #expect(all.first { $0.kind == .challenges }?.goal == 50, "Past the last one, it stays")
    }

    @Test func recordsKeepTheHeaviestSetAndItsFirstDate() async {
        let store = WorkoutStore()
        await store.load()
        let records = ExerciseRecord.all(in: store.history)
        let best = WorkoutMath.bestWeights(in: store.history).filter { $0.value > 0 }
        #expect(records.count == best.count)
        for record in records { #expect(record.weight == best[record.id]) }
    }
}
