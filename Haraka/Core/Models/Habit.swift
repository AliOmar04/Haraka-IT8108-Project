import Foundation

// Habit models (Goals, Habits & Achievements · Screens 6.1 and 6.2). Plain value types, `Codable`
// so they are stored in Firestore as they are.
//
// Water, sleep, steps and mindful minutes are read from the day's `WellnessDay`, the same record
// Quick Log writes, so nothing is logged twice. A habit itself only remembers which days it was
// done, and its own count for the kinds nothing else records (eating and custom).

/// What a habit is about: the goal type tiles on Screen 6.2.
enum HabitKind: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case water, sleep, steps, mindful, eating, custom

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .water: "Water"
        case .sleep: "Sleep"
        case .steps: "Steps"
        case .mindful: "Mindful"
        case .eating: "Eating"
        case .custom: "Custom"
        }
    }

    /// The daily target to start from. Sleep is in minutes.
    var defaultTarget: Int {
        switch self {
        case .water: 8
        case .sleep: 450
        case .steps: 8_000
        case .mindful: 10
        case .eating: 3
        case .custom: 1
        }
    }

    /// The lowest and highest target, and how much − and + change it.
    var targetRange: ClosedRange<Int> {
        switch self {
        case .water: 1...20
        case .sleep: 240...720
        case .steps: 1_000...40_000
        case .mindful: 5...120
        case .eating: 1...6
        case .custom: 1...50
        }
    }

    var targetStep: Int {
        switch self {
        case .sleep: 30
        case .steps: 500
        case .mindful: 5
        case .water, .eating, .custom: 1
        }
    }

    /// The day's value from the shared wellness record, or `nil` when the habit counts by itself.
    func value(in day: WellnessDay) -> Int? {
        switch self {
        case .water: day.waterGlasses
        case .sleep: day.sleepMinutes
        case .steps: day.steps
        case .mindful: day.mindfulMinutes
        case .eating, .custom: nil
        }
    }

    var countsByItself: Bool { self == .eating || self == .custom }
}

/// The target and weekdays of a habit from one day on. Editing a habit adds a new plan, so the
/// days before the edit are still judged by the target they had.
struct HabitPlan: Hashable, Sendable, Codable {
    /// The first day it applies to (`HabitDay` key).
    var from: String
    var target: Int
    /// `Calendar` weekday numbers: 1 is Sunday.
    var weekdays: Set<Int>
}

/// Days the member put the habit on hold. `to` is the day it started again, or `nil` while paused.
struct HabitPause: Hashable, Sendable, Codable {
    var from: String
    var to: String?

    func contains(_ day: String) -> Bool {
        guard day >= from else { return false }
        return to.map { day < $0 } ?? true
    }
}

/// When the daily reminder arrives.
struct HabitReminder: Hashable, Sendable, Codable {
    var hour: Int
    var minute: Int
}

struct Habit: Identifiable, Hashable, Sendable, Codable {
    var id = UUID()
    var kind: HabitKind
    /// The member's own name for a custom habit.
    var customName = ""
    /// Oldest first, never empty.
    var plans: [HabitPlan]
    var reminder: HabitReminder?
    /// The accountability buddy sees whether it is done.
    var isShared = false
    var createdOn: String
    var pauses: [HabitPause] = []
    /// Deleted habits are hidden but kept, so the XP and the streak they earned stay.
    var deletedOn: String?
    var doneDays: Set<String> = []
    /// Amount per day, only for the kinds that count by themselves.
    var counts: [String: Int] = [:]

    func plan(on day: String) -> HabitPlan? {
        plans.last { $0.from <= day } ?? plans.first
    }

    var target: Int { plans.last?.target ?? kind.defaultTarget }
    var weekdays: Set<Int> { plans.last?.weekdays ?? HabitMath.everyDay }
    var isPaused: Bool { pauses.last.map { $0.to == nil } ?? false }
}

/// A person who keeps the member going. They see the member's shared habits.
struct HabitBuddy: Identifiable, Hashable, Sendable, Codable {
    let id: String
    var name: String
}

/// What a member shares with their buddy about one day.
struct BuddyProgress: Hashable, Sendable, Codable {
    /// Who may see it.
    var buddyID: String
    var day: String
    var done: Int
    var total: Int
}

/// One weigh-in. There is one per day; weighing again on the same day replaces it.
struct WeightEntry: Identifiable, Hashable, Sendable, Codable {
    /// `HabitDay` key.
    var id: String
    var date: Date
    var kilograms: Double

    static let allowedRange = 25.0...350.0
}

/// Names a day as "2026-12-27", so days can be saved, compared and sorted as text.
enum HabitDay {
    static func key(for date: Date, calendar: Calendar = .current) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

/// The habit rules, as pure functions so they are easy to unit test.
///
/// **What breaks a streak:** a day with habits due and none of them done. Days off (a weekday the
/// habit doesn't repeat on) and paused days are skipped: they neither add to a streak nor break it.
/// Today only counts once something is done, so a streak isn't lost before the day is over.
enum HabitMath {
    nonisolated static let everyDay = Set(1...7)

    /// The days that aren't the weekend where the member lives (Sunday to Thursday in Bahrain).
    static func workdays(calendar: Calendar = .current) -> Set<Int> {
        let week = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: .now) }
        return Set(week.filter { !calendar.isDateInWeekend($0) }.map { calendar.component(.weekday, from: $0) })
    }

    /// Whether the habit is expected on this day. A day it was done always counts.
    static func isDue(_ habit: Habit, on date: Date, calendar: Calendar = .current) -> Bool {
        let day = HabitDay.key(for: date, calendar: calendar)
        if habit.doneDays.contains(day) { return true }
        guard day >= habit.createdOn, habit.deletedOn.map({ day < $0 }) ?? true,
              !habit.pauses.contains(where: { $0.contains(day) }) else { return false }
        return habit.plan(on: day)?.weekdays.contains(calendar.component(.weekday, from: date)) ?? false
    }

    /// How many habits were due on a day, and how many of them were done.
    static func progress(of habits: [Habit], on date: Date, calendar: Calendar = .current) -> (done: Int, total: Int) {
        let day = HabitDay.key(for: date, calendar: calendar)
        let due = habits.filter { isDue($0, on: date, calendar: calendar) }
        return (due.count { $0.doneDays.contains(day) }, due.count)
    }

    /// The streak today and the longest one ever, for one habit (`[habit]`) or for all of them.
    static func streaks(of habits: [Habit], now: Date, calendar: Calendar = .current) -> (current: Int, longest: Int) {
        let today = HabitDay.key(for: now, calendar: calendar)
        let firstDay = habits.flatMap { [$0.createdOn] + $0.doneDays }.min() ?? today
        // Walk back to the first day, then count forward.
        var dates: [Date] = []
        var date = calendar.startOfDay(for: now)
        while HabitDay.key(for: date, calendar: calendar) >= firstDay {
            dates.append(date)
            guard let previous = calendar.date(byAdding: .day, value: -1, to: date) else { break }
            date = previous
        }

        var current = 0
        var longest = 0
        for (offset, date) in dates.enumerated().reversed() {
            let progress = progress(of: habits, on: date, calendar: calendar)
            if progress.done > 0 {
                current += 1
                longest = max(longest, current)
            } else if progress.total > 0, offset > 0 {
                current = 0
            }
        }
        return (current, longest)
    }

    /// The seven days of the week that contains `date`, starting on the calendar's first weekday.
    static func week(of date: Date, calendar: Calendar = .current) -> [Date] {
        guard let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }
}
