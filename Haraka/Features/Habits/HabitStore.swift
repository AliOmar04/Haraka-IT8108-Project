import Foundation
import Observation

/// Why a goal can't be saved. `errorDescription` is shown under the form.
enum HabitError: LocalizedError, Equatable {
    case missingName
    case noDays
    /// Water, sleep, steps… have one shared record per day, so there can be one habit of each.
    case alreadyTracked(HabitKind)

    var errorDescription: String? {
        switch self {
        case .missingName: String(localized: "Give your goal a name.")
        case .noDays: String(localized: "Choose at least one day.")
        case .alreadyTracked(let kind):
            String(localized: "You already have a \(String(localized: kind.title)) goal. Open it in Habits to change it.")
        }
    }
}

/// The New Goal form's fields (Screen 6.2), for a new habit or one being edited.
struct HabitDraft: Equatable {
    /// The new habit's id. Pressing Add again after a failed save writes the same habit, not a second one.
    var id = UUID()
    var kind: HabitKind = .water
    var name = ""
    var target = HabitKind.water.defaultTarget
    var weekdays = HabitMath.everyDay
    var hasReminder = false
    var reminder = HabitReminder(hour: 9, minute: 0)
    var isShared = false

    init() {}

    init(_ habit: Habit) {
        id = habit.id
        kind = habit.kind
        name = habit.customName
        target = habit.target
        weekdays = habit.weekdays
        hasReminder = habit.reminder != nil
        reminder = habit.reminder ?? HabitReminder(hour: 9, minute: 0)
        isShared = habit.isShared
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Shared habit data: the habits, weigh-ins and accountability buddy. Created once in `HarakaApp`
/// and injected with `.environment(_:)`, so Home, Habits and Achievements see the same habits.
@Observable
final class HabitStore {
    /// Every habit, including deleted ones. Screens show `active` and `paused`.
    private(set) var habits: [Habit] = []
    /// Oldest first.
    private(set) var weights: [WeightEntry] = []
    private(set) var buddy: HabitBuddy?
    private(set) var buddyProgress: BuddyProgress?
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false
    /// A goal has a reminder but notifications are switched off for Haraka.
    var areNotificationsOff = false

    @ObservationIgnored private let service: any HabitService
    @ObservationIgnored private let reminders: any HabitReminderScheduling
    @ObservationIgnored private let clock: () -> Date
    @ObservationIgnored private let calendar: Calendar
    /// What the buddy was last shown, so the same progress isn't sent twice.
    @ObservationIgnored private var lastShared: BuddyProgress?

    init(
        service: any HabitService = MockHabitService(),
        reminders: any HabitReminderScheduling = NoHabitReminders(),
        now: @escaping () -> Date = { .now },
        calendar: Calendar = .current
    ) {
        self.service = service
        self.reminders = reminders
        self.clock = now
        self.calendar = calendar
    }

    var now: Date { clock() }
    var todayKey: String { HabitDay.key(for: now, calendar: calendar) }

    func load() async {
        do {
            let loadedHabits = try await service.habits()
            weights = try await service.weights().sorted { $0.id < $1.id }
            buddy = try await service.buddy()
            habits = loadedHabits.sorted { $0.createdOn < $1.createdOn }
            didFailToLoad = false
        } catch {
            didFailToLoad = true
        }
        hasLoaded = true
        // Signing out removed this phone's reminders, and another phone never had them.
        for habit in active where habit.reminder != nil { await updateReminder(for: habit) }
        await refreshBuddy()
    }

    /// Signing out: the next account must not get this member's reminders.
    func cancelReminders() async {
        await reminders.cancelAll()
    }

    // MARK: Reading

    var active: [Habit] { habits.filter { $0.deletedOn == nil && !$0.isPaused } }
    var paused: [Habit] { habits.filter { $0.deletedOn == nil && $0.isPaused } }

    func habit(id: Habit.ID) -> Habit? { habits.first { $0.id == id } }

    /// The habits to show for a day: the ones due then.
    func due(on date: Date) -> [Habit] {
        habits.filter { $0.deletedOn == nil && HabitMath.isDue($0, on: date, calendar: calendar) }
    }

    /// Running goals that aren't expected today, such as a weekday goal on a Saturday.
    var notDueToday: [Habit] {
        active.filter { !HabitMath.isDue($0, on: now, calendar: calendar) }
    }

    func progress(on date: Date) -> (done: Int, total: Int) {
        HabitMath.progress(of: habits.filter { $0.deletedOn == nil }, on: date, calendar: calendar)
    }

    var streak: (current: Int, longest: Int) {
        HabitMath.streaks(of: habits, now: now, calendar: calendar)
    }

    func streak(of habit: Habit) -> (current: Int, longest: Int) {
        HabitMath.streaks(of: [habit], now: now, calendar: calendar)
    }

    func isDone(_ habit: Habit, on date: Date) -> Bool {
        habit.doneDays.contains(HabitDay.key(for: date, calendar: calendar))
    }

    /// The Home card, or `nil` until the member has a goal.
    var summary: HabitSummary? {
        guard !active.isEmpty else { return nil }
        let today = progress(on: now)
        let next = due(on: now).first { !isDone($0, on: now) }
        return HabitSummary(
            done: today.done, total: today.total, streakDays: streak.current, nextHabit: next.map { HabitFormat.title($0) }
        )
    }

    // MARK: Today's progress

    /// Marks each day's habits done or not from the shared wellness record, so water logged in
    /// Quick Log completes the water goal too. Called whenever that record changes.
    func sync(with days: [WellnessDay]) async {
        for id in active.filter({ !$0.kind.countsByItself }).map(\.id) {
            // The latest copy: it may have been edited while the one before it was saving.
            guard let habit = habit(id: id) else { continue }
            var updated = habit
            for day in days {
                let key = HabitDay.key(for: day.date, calendar: calendar)
                guard let value = habit.kind.value(in: day), let plan = habit.plan(on: key) else { continue }
                if value >= plan.target, HabitMath.isDue(habit, on: day.date, calendar: calendar) {
                    updated.doneDays.insert(key)
                } else if key == todayKey {
                    updated.doneDays.remove(key)
                }
            }
            // If saving fails it is worked out again from the same record next time.
            if updated != habit { try? await save(updated) }
        }
        await shareProgress()
    }

    /// Adds to (or takes from) today's count of an eating or custom habit.
    func count(_ habit: Habit, by amount: Int) async throws {
        guard var updated = self.habit(id: habit.id), updated.kind.countsByItself else { return }
        let count = max((updated.counts[todayKey] ?? 0) + amount, 0)
        updated.counts[todayKey] = count
        if count >= updated.target {
            updated.doneDays.insert(todayKey)
        } else {
            updated.doneDays.remove(todayKey)
        }
        try await save(updated)
        await shareProgress()
    }

    // MARK: Goals

    func validate(_ draft: HabitDraft, editing: Habit? = nil) throws {
        if draft.kind == .custom, draft.trimmedName.isEmpty { throw HabitError.missingName }
        if draft.weekdays.isEmpty { throw HabitError.noDays }
        let isTaken = habits.contains { $0.deletedOn == nil && $0.kind == draft.kind && $0.id != editing?.id }
        if draft.kind != .custom, isTaken { throw HabitError.alreadyTracked(draft.kind) }
    }

    func add(_ draft: HabitDraft) async throws {
        try validate(draft)
        var habit = Habit(id: draft.id, kind: draft.kind, plans: [], createdOn: todayKey)
        apply(draft, to: &habit)
        try await save(habit)
        await updateReminder(for: habit)
        await shareProgress()
    }

    /// Saves an edit. A new target or new days count from today, never for days that have passed.
    func update(_ habit: Habit, with draft: HabitDraft) async throws {
        try validate(draft, editing: habit)
        guard var updated = self.habit(id: habit.id) else { return }
        apply(draft, to: &updated)
        if updated.kind.countsByItself {
            if (updated.counts[todayKey] ?? 0) >= updated.target {
                updated.doneDays.insert(todayKey)
            } else {
                updated.doneDays.remove(todayKey)
            }
        }
        try await save(updated)
        await updateReminder(for: updated)
        await shareProgress()
    }

    func pause(_ habit: Habit) async throws {
        guard var updated = self.habit(id: habit.id), !updated.isPaused else { return }
        updated.pauses.append(HabitPause(from: todayKey))
        try await save(updated)
        await updateReminder(for: updated)
        await shareProgress()
    }

    func resume(_ habit: Habit) async throws {
        guard var updated = self.habit(id: habit.id), let last = updated.pauses.indices.last, updated.isPaused else { return }
        updated.pauses[last].to = todayKey
        try await save(updated)
        await updateReminder(for: updated)
        await shareProgress()
    }

    /// Removes the goal from every screen. The XP and streak days it earned stay.
    func delete(_ habit: Habit) async throws {
        guard var updated = self.habit(id: habit.id) else { return }
        updated.deletedOn = todayKey
        try await save(updated)
        await updateReminder(for: updated)
        await shareProgress()
    }

    private func apply(_ draft: HabitDraft, to habit: inout Habit) {
        habit.customName = draft.kind == .custom ? draft.trimmedName : ""
        habit.reminder = draft.hasReminder ? draft.reminder : nil
        habit.isShared = draft.isShared
        guard habit.plans.isEmpty || habit.target != draft.target || habit.weekdays != draft.weekdays else { return }
        habit.plans.removeAll { $0.from == todayKey }
        habit.plans.append(HabitPlan(from: todayKey, target: draft.target, weekdays: draft.weekdays))
    }

    private func save(_ habit: Habit) async throws {
        let before = habits
        // On screen first, so two quick taps on +1 both count. Put back if saving fails.
        if let index = habits.firstIndex(where: { $0.id == habit.id }) {
            habits[index] = habit
        } else {
            habits.append(habit)
        }
        do {
            try await service.save(habit)
        } catch {
            habits = before
            throw error
        }
    }

    private func updateReminder(for habit: Habit) async {
        if await !reminders.update(for: habit, title: HabitFormat.title(habit)) { areNotificationsOff = true }
    }

    // MARK: Weight

    /// Saves today's weight, replacing an earlier one from today.
    func logWeight(_ kilograms: Double) async throws {
        let entry = WeightEntry(id: todayKey, date: now, kilograms: kilograms)
        try await service.save(entry)
        weights.removeAll { $0.id == entry.id }
        weights.append(entry)
    }

    func delete(_ entry: WeightEntry) async throws {
        try await service.deleteWeight(entry.id)
        weights.removeAll { $0.id == entry.id }
    }

    // MARK: Accountability buddy

    func chooseBuddy(_ buddy: HabitBuddy?) async throws {
        try await service.setBuddy(buddy)
        self.buddy = buddy
        buddyProgress = nil
        lastShared = nil
        await shareProgress()
        await refreshBuddy()
    }

    /// Reads what the buddy shared today. Yesterday's progress isn't shown as today's.
    func refreshBuddy() async {
        guard let buddy else { return }
        let progress = try? await service.progress(of: buddy)
        buddyProgress = progress?.day == todayKey ? progress : nil
    }

    /// Shows the buddy how many of the shared goals are done today.
    private func shareProgress() async {
        guard hasLoaded, let buddy else { return }
        let shared = habits.filter { $0.isShared && $0.deletedOn == nil }
        let today = HabitMath.progress(of: shared, on: now, calendar: calendar)
        let progress = BuddyProgress(buddyID: buddy.id, day: todayKey, done: today.done, total: today.total)
        guard progress != lastShared else { return }
        do {
            try await service.share(progress)
            lastShared = progress
        } catch {
            // Tried again with the next change.
        }
    }
}
