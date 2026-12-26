import Foundation

/// The name of a day in the database, "2026-12-26". Plain logic, covered by `WellnessTests`.
enum WellnessDayKey {
    /// Always the Gregorian date with western digits, whatever calendar the phone uses (e.g. Hijri),
    /// so the names sort by date.
    static func key(for date: Date, calendar: Calendar = .current) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        return [(parts.year ?? 0, 4), (parts.month ?? 0, 2), (parts.day ?? 0, 2)]
            .map { value, length in
                let text = String(value)
                return String(repeating: "0", count: max(length - text.count, 0)) + text
            }
            .joined(separator: "-")
    }

    /// The start of each of the last `count` days, oldest first, ending on the day of `date`.
    static func dates(endingAt date: Date, count: Int, calendar: Calendar = .current) -> [Date] {
        let last = calendar.startOfDay(for: date)
        return (0..<max(count, 0)).reversed().map { offset in
            calendar.date(byAdding: .day, value: -offset, to: last) ?? last
        }
    }

    /// One `WellnessDay` for every date: the saved one, or an empty day when nothing was logged.
    static func fill(_ dates: [Date], with saved: [String: WellnessDay], calendar: Calendar = .current) -> [WellnessDay] {
        dates.map { date in
            var day = saved[key(for: date, calendar: calendar)] ?? WellnessDay(date: date)
            day.date = date
            return day
        }
    }
}
