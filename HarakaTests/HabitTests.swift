import Foundation
import Testing
@testable import Haraka

// Unit tests for habits and goals: what is due, what breaks a streak, the shared wellness record,
// editing, pausing and deleting, the buddy, weigh-ins and reminders.

/// A fixed clock (Wednesday 2 December 2026, 8 PM) and helpers to make habits.
@MainActor
private enum Fixture {
    static let calendar = Calendar.current
    static let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 20)) ?? .now

    static func date(_ daysAgo: Int) -> Date {
        calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
    }

    static func key(_ daysAgo: Int) -> String { HabitDay.key(for: date(daysAgo)) }

    static func habit(
        _ kind: HabitKind = .custom, target: Int = 1, weekdays: Set<Int> = HabitMath.everyDay,
        createdDaysAgo: Int = 10, done: [Int] = []
    ) -> Habit {
        Habit(
            kind: kind, customName: "Read",
            plans: [HabitPlan(from: key(createdDaysAgo), target: target, weekdays: weekdays)],
            createdOn: key(createdDaysAgo), doneDays: Set(done.map(key))
        )
    }

    static func emptyStore(reminders: (any HabitReminderScheduling)? = nil) async -> HabitStore {
        let store = HabitStore(service: MockHabitService(now: now, isEmpty: true), reminders: reminders ?? NoHabitReminders(), now: { now })
        await store.load()
        return store
    }

    static func draft(_ kind: HabitKind, target: Int, name: String = "") -> HabitDraft {
        var draft = HabitDraft()
        draft.kind = kind
        draft.target = target
        draft.name = name
        return draft
    }
}

@MainActor
struct HabitStreakTests {

    @Test func daysInARowCount() {
        let streak = HabitMath.streaks(of: [Fixture.habit(done: [0, 1, 2])], now: Fixture.now)
        #expect(streak.current == 3)
        #expect(streak.longest == 3)
    }

    @Test func aMissedDayBreaksTheStreak() {
        let streak = HabitMath.streaks(of: [Fixture.habit(done: [0, 1, 3, 4, 5])], now: Fixture.now)
        #expect(streak.current == 2)
        #expect(streak.longest == 3)
    }

    @Test func todayDoesNotBreakTheStreakBeforeItIsOver() {
        #expect(HabitMath.streaks(of: [Fixture.habit(done: [1, 2])], now: Fixture.now).current == 2)
    }

    @Test func daysOffAreSkipped() {
        // Due every day except yesterday's weekday, which wasn't done.
        let yesterday = Fixture.calendar.component(.weekday, from: Fixture.date(1))
        let habit = Fixture.habit(weekdays: HabitMath.everyDay.subtracting([yesterday]), done: [0, 2, 3])
        #expect(HabitMath.streaks(of: [habit], now: Fixture.now).current == 3)
    }

    @Test func pausedDaysAreSkipped() {
        var habit = Fixture.habit(done: [0, 4, 5])
        habit.pauses = [HabitPause(from: Fixture.key(3), to: Fixture.key(0))]
        #expect(HabitMath.streaks(of: [habit], now: Fixture.now).current == 3)
    }

    @Test func anyHabitKeepsTheSharedStreak() {
        let habits = [Fixture.habit(done: [0, 2]), Fixture.habit(.water, target: 8, done: [1, 3])]
        #expect(HabitMath.streaks(of: habits, now: Fixture.now).current == 4)
        #expect(HabitMath.streaks(of: [habits[0]], now: Fixture.now).current == 1)
    }

    @Test func noHabitsMeansNoStreak() {
        #expect(HabitMath.streaks(of: [], now: Fixture.now) == (0, 0))
    }

    @Test func aHabitIsNotDueBeforeItWasCreatedOrAfterItWasDeleted() {
        var habit = Fixture.habit(createdDaysAgo: 5)
        habit.deletedOn = Fixture.key(1)
        #expect(!HabitMath.isDue(habit, on: Fixture.date(6)))
        #expect(HabitMath.isDue(habit, on: Fixture.date(2)))
        #expect(!HabitMath.isDue(habit, on: Fixture.date(1)))
    }

    @Test func theWeekHasSevenDaysIncludingToday() {
        let week = HabitMath.week(of: Fixture.now)
        #expect(week.count == 7)
        #expect(week.contains { Fixture.calendar.isDate($0, inSameDayAs: Fixture.now) })
    }

    @Test func dayKeysUseTheGregorianCalendar() {
        var islamic = Calendar(identifier: .islamicUmmAlQura)
        islamic.timeZone = Fixture.calendar.timeZone
        #expect(HabitDay.key(for: Fixture.now, calendar: islamic) == "2026-12-02")
    }
}

/// The first save fails, the next ones arrive.
@MainActor
private final class FlakyHabitService: HabitService {
    private(set) var savedIDs: [Habit.ID] = []

    func habits() async throws -> [Habit] { [] }
    func save(_ habit: Habit) async throws {
        savedIDs.append(habit.id)
        if savedIDs.count == 1 { throw DeadlineError() }
    }
    func weights() async throws -> [WeightEntry] { [] }
    func save(_ entry: WeightEntry) async throws {}
    func deleteWeight(_ id: WeightEntry.ID) async throws {}
    func buddy() async throws -> HabitBuddy? { nil }
    func setBuddy(_ buddy: HabitBuddy?) async throws {}
    func progress(of buddy: HabitBuddy) async throws -> BuddyProgress? { nil }
    func share(_ progress: BuddyProgress) async throws {}
}

@MainActor
struct HabitStoreTests {

    @Test func waterFromTheSharedRecordCompletesTheGoal() async throws {
        let store = await Fixture.emptyStore()
        try await store.add(Fixture.draft(.water, target: 6))
        var day = WellnessDay(date: Fixture.calendar.startOfDay(for: Fixture.now))

        day.waterGlasses = 5
        await store.sync(with: [day])
        #expect(store.progress(on: Fixture.now) == (0, 1))

        day.waterGlasses = 6
        await store.sync(with: [day])
        #expect(store.progress(on: Fixture.now) == (1, 1))

        // Undo in Quick Log takes the goal back too.
        day.waterGlasses = 5
        await store.sync(with: [day])
        #expect(store.progress(on: Fixture.now) == (0, 1))
    }

    @Test func daysBeforeTheGoalExistedNeverCount() async throws {
        let store = await Fixture.emptyStore()
        try await store.add(Fixture.draft(.water, target: 1))
        await store.sync(with: [WellnessDay(date: Fixture.date(1), waterGlasses: 8)])
        #expect(store.habits.first?.doneDays.isEmpty == true)
    }

    @Test func aCustomHabitCountsUpToItsTarget() async throws {
        let store = await Fixture.emptyStore()
        try await store.add(Fixture.draft(.custom, target: 2, name: "Stretch"))
        let habit = try #require(store.habits.first)

        try await store.count(habit, by: 1)
        #expect(!store.isDone(habit, on: Fixture.now))
        try await store.count(habit, by: 1)
        #expect(store.isDone(try #require(store.habit(id: habit.id)), on: Fixture.now))
        try await store.count(habit, by: -1)
        #expect(!store.isDone(try #require(store.habit(id: habit.id)), on: Fixture.now))
    }

    @Test func invalidGoalsAreRefused() async throws {
        let store = await Fixture.emptyStore()
        #expect(throws: HabitError.missingName) { try store.validate(Fixture.draft(.custom, target: 1, name: "  ")) }

        var noDays = Fixture.draft(.water, target: 8)
        noDays.weekdays = []
        #expect(throws: HabitError.noDays) { try store.validate(noDays) }

        try await store.add(Fixture.draft(.water, target: 8))
        await #expect(throws: HabitError.alreadyTracked(.water)) { try await store.add(Fixture.draft(.water, target: 6)) }
        #expect(store.habits.count == 1)
    }

    @Test func aGoalWithADayOffTodayIsStillListed() async throws {
        let store = await Fixture.emptyStore()
        let today = Fixture.calendar.component(.weekday, from: Fixture.now)
        var draft = Fixture.draft(.water, target: 8)
        draft.weekdays = HabitMath.everyDay.subtracting([today])
        try await store.add(draft)

        #expect(store.due(on: Fixture.now).isEmpty)
        #expect(store.notDueToday.map(\.kind) == [.water])

        try await store.pause(try #require(store.habits.first))
        #expect(store.notDueToday.isEmpty, "A paused goal is in its own list")
    }

    /// With no internet the first save can still reach the database later.
    @Test func addingAgainAfterAFailedSaveWritesTheSameGoal() async throws {
        let service = FlakyHabitService()
        let store = HabitStore(service: service, now: { Fixture.now })
        await store.load()
        let draft = Fixture.draft(.water, target: 8)

        await #expect(throws: DeadlineError.self) { try await store.add(draft) }
        #expect(store.habits.isEmpty)
        try await store.add(draft)

        #expect(store.habits.count == 1)
        #expect(Set(service.savedIDs).count == 1)
        #expect(service.savedIDs.count == 2)
    }

    @Test func aNewTargetDoesNotChangeEarlierDays() async throws {
        let service = MockHabitService(now: Fixture.now, isEmpty: true)
        try await service.save(Fixture.habit(.water, target: 6, done: [1]))
        let store = HabitStore(service: service, now: { Fixture.now })
        await store.load()

        try await store.update(try #require(store.habits.first), with: Fixture.draft(.water, target: 10))
        await store.sync(with: [
            WellnessDay(date: Fixture.date(2), waterGlasses: 7), WellnessDay(date: Fixture.date(1), waterGlasses: 6),
            WellnessDay(date: Fixture.now, waterGlasses: 7),
        ])

        let habit = try #require(store.habits.first)
        #expect(habit.target == 10)
        #expect(habit.doneDays == [Fixture.key(1), Fixture.key(2)], "Judged by the target they had; today by the new one")
    }

    @Test func pausingAndStartingAgain() async throws {
        let store = await Fixture.emptyStore()
        try await store.add(Fixture.draft(.custom, target: 1, name: "Read"))
        let habit = try #require(store.habits.first)

        try await store.pause(habit)
        #expect(store.active.isEmpty)
        #expect(store.paused.count == 1)
        #expect(store.due(on: Fixture.now).isEmpty)

        try await store.resume(habit)
        #expect(store.active.count == 1)
        #expect(store.due(on: Fixture.now).count == 1)
    }

    @Test func deletingHidesTheGoalButKeepsWhatItEarned() async throws {
        let service = MockHabitService(now: Fixture.now, isEmpty: true)
        try await service.save(Fixture.habit(done: [1, 2, 3]))
        let store = HabitStore(service: service, now: { Fixture.now })
        await store.load()

        try await store.delete(try #require(store.habits.first))
        #expect(store.active.isEmpty)
        #expect(store.summary == nil)
        #expect(store.streak.current == 3)
        #expect(store.habits.first?.doneDays.count == 3)
    }

    @Test func theSummaryNamesTheNextHabit() async throws {
        let store = await Fixture.emptyStore()
        #expect(store.summary == nil)
        try await store.add(Fixture.draft(.custom, target: 1, name: "Read"))
        #expect(store.summary == HabitSummary(done: 0, total: 1, streakDays: 0, nextHabit: "Read"))
    }

    @Test func theBuddySeesOnlySharedGoals() async throws {
        let service = MockHabitService(now: Fixture.now, isEmpty: true)
        let store = HabitStore(service: service, now: { Fixture.now })
        await store.load()
        var shared = Fixture.draft(.custom, target: 1, name: "Read")
        shared.isShared = true
        try await store.add(shared)
        try await store.add(Fixture.draft(.water, target: 8))
        #expect(service.sharedProgress == nil, "Nothing is shared before there is a buddy")

        try await store.chooseBuddy(SampleHabits.buddy)
        #expect(service.sharedProgress == BuddyProgress(
            buddyID: SampleHabits.buddy.id, day: Fixture.key(0), done: 0, total: 1
        ))
        #expect(store.buddyProgress?.done == 5)
    }

    @Test func weighingTwiceOnOneDayKeepsTheLast() async throws {
        let store = await Fixture.emptyStore()
        try await store.logWeight(80)
        try await store.logWeight(79.5)
        #expect(store.weights.map(\.kilograms) == [79.5])
        try await store.delete(try #require(store.weights.first))
        #expect(store.weights.isEmpty)
    }

    @Test func aFailedSaveIsUndoneOnScreen() async throws {
        let store = HabitStore(service: FailingHabitService(), now: { Fixture.now })
        await store.load()
        await #expect(throws: URLError.self) { try await store.add(Fixture.draft(.water, target: 8)) }
        #expect(store.habits.isEmpty)
    }

    @Test func remindersFollowTheGoal() async throws {
        let reminders = RecordingReminders()
        let store = await Fixture.emptyStore(reminders: reminders)
        var draft = Fixture.draft(.custom, target: 1, name: "Read")
        draft.hasReminder = true
        draft.reminder = HabitReminder(hour: 21, minute: 15)
        try await store.add(draft)
        #expect(reminders.updates.last?.reminder == HabitReminder(hour: 21, minute: 15))
        #expect(store.areNotificationsOff, "The member is told when notifications are off")

        try await store.pause(try #require(store.habits.first))
        #expect(reminders.updates.last?.isPaused == true)
    }
}

/// Remembers what it was asked to schedule, and acts as if notifications are off.
private final class RecordingReminders: HabitReminderScheduling {
    private(set) var updates: [Habit] = []

    func update(for habit: Habit, title: String) async -> Bool {
        updates.append(habit)
        return false
    }

    func cancelAll() async {}
}

/// Loads nothing and can't save, like a phone without internet.
private final class FailingHabitService: HabitService {
    func habits() async throws -> [Habit] { [] }
    func save(_ habit: Habit) async throws { throw URLError(.notConnectedToInternet) }
    func weights() async throws -> [WeightEntry] { [] }
    func save(_ entry: WeightEntry) async throws { throw URLError(.notConnectedToInternet) }
    func deleteWeight(_ id: WeightEntry.ID) async throws { throw URLError(.notConnectedToInternet) }
    func buddy() async throws -> HabitBuddy? { nil }
    func setBuddy(_ buddy: HabitBuddy?) async throws { throw URLError(.notConnectedToInternet) }
    func progress(of buddy: HabitBuddy) async throws -> BuddyProgress? { nil }
    func share(_ progress: BuddyProgress) async throws { throw URLError(.notConnectedToInternet) }
}

struct HabitFormatTests {
    @Test func oneIsWrittenInTheSingular() {
        #expect(HabitFormat.amount(1, .custom) == "1 time")
        #expect(HabitFormat.amount(2, .custom) == "2 times")
        #expect(HabitFormat.amount(1, .water) == "1 glass")
        #expect(HabitFormat.amount(1, .eating) == "1 meal")
        #expect(HabitFormat.progress(0, of: 1, .custom) == "0 of 1 time")
    }
}
