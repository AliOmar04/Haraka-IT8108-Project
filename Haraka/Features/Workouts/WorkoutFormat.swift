import Foundation

/// Display formats for workout numbers, so every screen shows them the same way.
enum WorkoutFormat {

    /// "42:10", or "1:02:10" from one hour.
    static func duration(_ seconds: TimeInterval) -> String {
        let whole = Int(max(seconds, 0).rounded(.down))
        let pattern: Duration.TimeFormatStyle.Pattern = whole >= 3600 ? .hourMinuteSecond : .minuteSecond
        return Duration.seconds(whole).formatted(.time(pattern: pattern))
    }

    /// Spoken form for VoiceOver, e.g. "24 minutes, 13 seconds".
    static func spokenDuration(_ seconds: TimeInterval) -> String {
        Duration.seconds(Int(max(seconds, 0).rounded(.down)))
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
    }

    /// "37.5" or "40": the number only, for the kg column.
    static func weight(_ kilograms: Double) -> String {
        kilograms.formatted(.number.precision(.fractionLength(0...1)))
    }

    /// "2,860 kg".
    static func volume(_ kilograms: Double) -> String {
        Measurement(value: kilograms, unit: UnitMass.kilograms).formatted(
            .measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0)))
        )
    }

    /// "2.45 km".
    static func distance(_ kilometres: Double) -> String {
        Measurement(value: kilometres, unit: UnitLength.kilometers).formatted(
            .measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(2)))
        )
    }

    /// "Wed 15 Oct".
    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }
}
