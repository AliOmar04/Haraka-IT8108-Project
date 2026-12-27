import Foundation

/// Loads and saves the member's daily wellness data. `WellnessStore` depends on this protocol,
/// never on a concrete implementation, so the in-memory mock can later be replaced by a
/// Firestore-backed service without changing any screen.
protocol WellnessService {
    /// The last `count` days ending on the day of `date`, oldest first.
    /// Days with nothing logged are included, empty.
    func days(endingAt date: Date, count: Int) async throws -> [WellnessDay]

    /// The rest of what Home shows: the weather, the habit summary and "Log again" suggestions.
    func context(at date: Date) async throws -> WellnessContext

    /// Saves (replaces) one day.
    func save(_ day: WellnessDay) async throws
}

/// Home's extra information around the Wellness Score.
struct WellnessContext: Hashable, Sendable {
    /// "Feels like" temperature in °C, or `nil` when the weather is unknown.
    var feelsLikeCelsius: Double?
    /// Today's habits (Feature 6), or `nil` until the member has habits.
    var habits: HabitSummary?
    /// Recent entries the member can log again in one tap (Quick Log).
    var logAgain: [QuickLogEntry]
}

/// Today's habit progress, shown on the Home habits card.
struct HabitSummary: Hashable, Sendable, Codable {
    var done: Int
    var total: Int
    var streakDays: Int
    /// A habit still to do today, e.g. "Drink water".
    var nextHabit: String?
}

/// Something logged from Quick Log (Screen 3.3).
struct QuickLogEntry: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case water(glasses: Int)
        case sleep(minutes: Int)
        case mood(Mood)
        /// Minutes of breathing or meditation, from the Mindful goal (Screen 6.1).
        case mindful(minutes: Int)
        case steps(Int)
        /// A food eaten, e.g. "Laban · 1 cup".
        case food(name: String, calories: Int, proteinGrams: Int)
        /// A walk, e.g. "Morning walk · 20 min".
        case walk(name: String, minutes: Int, steps: Int)
    }

    var id = UUID()
    var kind: Kind

    /// The pillar the entry counts towards (for its colour and icon).
    var pillar: Pillar {
        switch kind {
        case .water, .food: .eat
        case .sleep: .rest
        case .mood, .mindful: .mind
        case .steps, .walk: .move
        }
    }

    /// The day with this entry added.
    func applied(to day: WellnessDay) -> WellnessDay {
        var day = day
        switch kind {
        case .water(let glasses):
            day.waterGlasses = max(day.waterGlasses + glasses, 0)
        case .sleep(let minutes):
            // Last night's sleep is one number, so logging it replaces it.
            day.sleepMinutes = max(minutes, 0)
        case .mood(let mood):
            day.mood = mood
        case .mindful(let minutes):
            day.mindfulMinutes = max(day.mindfulMinutes + minutes, 0)
        case .steps(let steps):
            day.steps = max(day.steps + steps, 0)
        case .food(_, let calories, let protein):
            day.caloriesEaten += calories
            day.proteinGrams += protein
        case .walk(_, let minutes, let steps):
            day.activeMinutes += minutes
            day.steps += steps
        }
        return day
    }
}
