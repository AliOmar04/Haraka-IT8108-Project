import Foundation

/// Loads and saves the member's habits, weigh-ins and accountability buddy. `HabitStore` depends on
/// this protocol, so the in-memory sample service and the Firestore service are interchangeable.
protocol HabitService {
    /// Every habit, including deleted ones (they still count for XP).
    func habits() async throws -> [Habit]
    func save(_ habit: Habit) async throws

    func weights() async throws -> [WeightEntry]
    func save(_ entry: WeightEntry) async throws
    func deleteWeight(_ id: WeightEntry.ID) async throws

    func buddy() async throws -> HabitBuddy?
    /// Chooses a buddy, or removes them with `nil`.
    func setBuddy(_ buddy: HabitBuddy?) async throws
    /// What the buddy shared with this member, or `nil` when they share nothing.
    func progress(of buddy: HabitBuddy) async throws -> BuddyProgress?
    /// Shows the member's own progress to their buddy.
    func share(_ progress: BuddyProgress) async throws
}

/// In-memory habits with sample data based on the mockup (Screen 6.1). Never fails.
final class MockHabitService: HabitService {
    private var storedHabits: [Habit]
    private var storedWeights: [WeightEntry]
    private var storedBuddy: HabitBuddy?
    private(set) var sharedProgress: BuddyProgress?
    private let now: Date

    /// - Parameter isEmpty: starts with nothing, like a new account.
    init(now: Date = .now, isEmpty: Bool = false) {
        self.now = now
        storedHabits = isEmpty ? [] : SampleHabits.habits(now: now)
        storedWeights = isEmpty ? [] : SampleHabits.weights(now: now)
        storedBuddy = isEmpty ? nil : SampleHabits.buddy
    }

    func habits() async throws -> [Habit] { storedHabits }

    func save(_ habit: Habit) async throws {
        if let index = storedHabits.firstIndex(where: { $0.id == habit.id }) {
            storedHabits[index] = habit
        } else {
            storedHabits.append(habit)
        }
    }

    func weights() async throws -> [WeightEntry] { storedWeights }

    func save(_ entry: WeightEntry) async throws {
        storedWeights.removeAll { $0.id == entry.id }
        storedWeights.append(entry)
    }

    func deleteWeight(_ id: WeightEntry.ID) async throws {
        storedWeights.removeAll { $0.id == id }
    }

    func buddy() async throws -> HabitBuddy? { storedBuddy }
    func setBuddy(_ buddy: HabitBuddy?) async throws { storedBuddy = buddy }

    /// Only the sample buddy shares anything.
    func progress(of buddy: HabitBuddy) async throws -> BuddyProgress? {
        guard buddy.id == SampleHabits.buddy.id else { return nil }
        return BuddyProgress(buddyID: "", day: HabitDay.key(for: now), done: 5, total: 5)
    }

    func share(_ progress: BuddyProgress) async throws { sharedProgress = progress }
}

/// Sample habits for the demo, tests and previews: five habits kept for about six weeks. The water
/// target was reached on 6 days, so reaching it today unlocks the Hydrated badge live.
enum SampleHabits {
    static let buddy = HabitBuddy(id: "sample-khalid", name: "Khalid")

    static func habits(now: Date, calendar: Calendar = .current) -> [Habit] {
        func day(_ offset: Int) -> String {
            HabitDay.key(for: calendar.date(byAdding: .day, value: -offset, to: now) ?? now, calendar: calendar)
        }
        func habit(_ kind: HabitKind, target: Int, shared: Bool = false, doneDaysAgo: [Int], counts: [String: Int] = [:]) -> Habit {
            Habit(
                kind: kind,
                plans: [HabitPlan(from: day(40), target: target, weekdays: HabitMath.everyDay)],
                isShared: shared, createdOn: day(40),
                doneDays: Set(doneDaysAgo.map(day)), counts: counts
            )
        }
        return [
            habit(.water, target: 8, shared: true, doneDaysAgo: [2, 4, 7, 9, 15, 22]),
            habit(.sleep, target: 420, doneDaysAgo: [3, 4, 8, 9, 24, 29, 34]),
            habit(.mindful, target: 10, shared: true, doneDaysAgo: Array(0...11)),
            habit(.steps, target: 8_000, shared: true, doneDaysAgo: [1, 5, 9, 20, 27, 33]),
            habit(.eating, target: 3, doneDaysAgo: [3, 6, 10, 25], counts: [day(0): 2, day(3): 3, day(6): 3, day(10): 3, day(25): 3]),
        ]
    }

    /// One weigh-in a week, slowly going down.
    static func weights(now: Date, calendar: Calendar = .current) -> [WeightEntry] {
        [78.4, 78.0, 77.6, 77.7, 77.1, 76.6, 76.0].enumerated().map { index, kilograms in
            let date = calendar.date(byAdding: .day, value: -7 * (6 - index) - 1, to: now) ?? now
            return WeightEntry(id: HabitDay.key(for: date, calendar: calendar), date: date, kilograms: kilograms)
        }
    }
}
