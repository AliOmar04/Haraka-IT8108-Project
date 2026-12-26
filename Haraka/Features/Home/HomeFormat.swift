import SwiftUI

/// Display formats for Home, the Wellness Score and Quick Log, so every screen shows them the same way.
enum HomeFormat {

    /// "6,240".
    static func count(_ value: Int) -> String {
        value.formatted()
    }

    /// "6h 40m" for sleep.
    static func sleep(_ minutes: Int) -> String {
        Duration.seconds(max(minutes, 0) * 60)
            .formatted(.units(allowed: [.hours, .minutes], width: .narrow))
    }

    /// "1:10 AM" for a bedtime.
    static func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    /// "41°C".
    static func temperature(_ celsius: Double) -> String {
        Measurement(value: celsius, unit: UnitTemperature.celsius).formatted(
            .measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0)))
        )
    }

    /// "Wednesday, 15 October".
    static func longDay(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    /// The data behind each pillar's score, as on Screen 3.2 (e.g. "8,240 steps · 35 active min").
    static func pillarDetail(_ pillar: Pillar, day: WellnessDay, targets: WellnessTargets) -> Text {
        switch pillar {
        case .move:
            return Text("\(count(day.steps)) steps · \(day.activeMinutes) active min")
        case .eat:
            return Text("\(count(day.caloriesEaten)) kcal · protein \(day.proteinGrams) g of \(targets.proteinGrams) g")
        case .rest:
            if let bedtime = day.bedtime {
                return Text("\(sleep(day.sleepMinutes)) sleep · bedtime \(time(bedtime))")
            }
            return day.sleepMinutes > 0 ? Text("\(sleep(day.sleepMinutes)) sleep") : Text("Sleep not logged yet")
        case .mind:
            if let mood = day.mood {
                return Text("Mood: \(Text(mood.title)) · \(day.mindfulMinutes) min breathing")
            }
            return Text("\(day.mindfulMinutes) min breathing · mood not logged yet")
        }
    }

    /// The toast after a Quick Log entry, e.g. "Water logged · 6 of 8 glasses".
    static func logged(_ entry: QuickLogEntry, today: WellnessDay, targets: WellnessTargets) -> Text {
        switch entry.kind {
        case .water:
            return Text("Water logged · \(today.waterGlasses) of \(targets.waterGlasses) glasses")
        case .sleep(let minutes):
            return Text("Sleep logged · \(sleep(minutes))")
        case .mood(let mood):
            return Text("Mood logged · \(Text(mood.title))")
        case .mindful(let minutes):
            return Text("\(minutes) mindful minutes logged")
        case .steps(let steps):
            return Text("\(count(steps)) steps logged · \(count(today.steps)) today")
        case .food(let name, let calories, _):
            return Text("\(name) logged · \(calories) kcal")
        case .walk(let name, _, _):
            return Text("\(name) logged")
        }
    }
}
