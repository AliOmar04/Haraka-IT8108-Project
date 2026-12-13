import Foundation

/// In-memory wellness service with sample data based on the mockups (Screens 3.1–3.3).
/// Saved days are kept until the app quits. Never fails.
final class MockWellnessService: WellnessService {

    private var stored: [Date: WellnessDay] = [:]
    private let calendar: Calendar

    /// - Parameters:
    ///   - now: the reference date for the sample history (injectable for tests).
    init(now: Date = .now, calendar: Calendar = .current) {
        self.calendar = calendar
        for day in SampleWellness.days(endingAt: now, count: 30, calendar: calendar) {
            stored[day.date] = day
        }
    }

    func days(endingAt date: Date, count: Int) async throws -> [WellnessDay] {
        let last = calendar.startOfDay(for: date)
        return (0..<max(count, 0)).reversed().map { offset in
            let day = calendar.date(byAdding: .day, value: -offset, to: last) ?? last
            return stored[day] ?? WellnessDay(date: day)
        }
    }

    func context(at date: Date) async throws -> WellnessContext {
        SampleWellness.context
    }

    func save(_ day: WellnessDay) async throws {
        stored[calendar.startOfDay(for: day.date)] = day
    }
}

/// Sample wellness data for the demo and previews.
enum SampleWellness {

    /// Today, close to the Home mockup (6,240 steps, 410 kcal, 5 of 8 glasses, 6 h 40 m of sleep).
    static func today(_ date: Date, calendar: Calendar = .current) -> WellnessDay {
        let day = calendar.startOfDay(for: date)
        return WellnessDay(
            date: day,
            steps: 6_240,
            activeMinutes: 25,
            caloriesBurned: 410,
            caloriesEaten: 1_840,
            proteinGrams: 92,
            waterGlasses: 5,
            sleepMinutes: 400,
            bedtime: calendar.date(byAdding: .minute, value: 70, to: day),
            mood: .good,
            mindfulMinutes: 10
        )
    }

    /// The last `count` days ending today: a gently rising week, so the trend chart has a shape.
    static func days(endingAt date: Date, count: Int, calendar: Calendar = .current) -> [WellnessDay] {
        let today = calendar.startOfDay(for: date)
        return (0..<max(count, 0)).reversed().map { offset in
            guard offset > 0 else { return Self.today(date, calendar: calendar) }
            let day = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
            // A repeating pattern: some better days, some worse, slowly improving.
            let wave = [0, 600, -900, 400, -300, 900, -500][offset % 7]
            let improving = max(0, 30 - offset) * 40
            return WellnessDay(
                date: day,
                steps: max(3_000, 5_200 + wave + improving),
                activeMinutes: 15 + (offset % 3) * 8,
                caloriesBurned: 300 + (offset % 4) * 40,
                caloriesEaten: 1_700 + (offset % 5) * 90,
                proteinGrams: 75 + (offset % 4) * 10,
                waterGlasses: 4 + offset % 4,
                sleepMinutes: 360 + (offset % 5) * 20,
                mood: Mood(rawValue: 3 + offset % 3),
                mindfulMinutes: offset % 2 == 0 ? 10 : 0
            )
        }
    }

    static let context = WellnessContext(
        feelsLikeCelsius: 41,
        habits: HabitSummary(done: 4, total: 5, streakDays: 12, nextHabit: "Drink water"),
        logAgain: [
            QuickLogEntry(kind: .food(name: "Laban · 1 cup", calories: 90, proteinGrams: 8)),
            QuickLogEntry(kind: .walk(name: "Morning walk · 20 min", minutes: 20, steps: 1_900)),
        ]
    )
}
