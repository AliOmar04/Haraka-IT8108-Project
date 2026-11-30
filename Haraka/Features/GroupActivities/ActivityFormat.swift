import CoreLocation
import Foundation

/// Display formats for group activities, so the map and details screens match.
enum ActivityFormat {

    /// "Today, 6:30 PM", "Tomorrow, 6:00 AM" or "Wed 2 Dec, 6:00 PM".
    static func when(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDate(date, inSameDayAs: now) {
            return String(localized: "Today, \(time)")
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(date, inSameDayAs: tomorrow) {
            return String(localized: "Tomorrow, \(time)")
        }
        let day = date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        return "\(day), \(time)"
    }

    /// "1.2 km" or "800 m", in the units the member's region uses.
    static func distance(_ metres: CLLocationDistance) -> String {
        Measurement(value: metres, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
    }

    /// "5 km".
    static func routeLength(_ kilometres: Double) -> String {
        Measurement(value: kilometres, unit: UnitLength.kilometers)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0...1))))
    }
}
