import Foundation

// Wellness models (Feature 3 · Home, Wellness Score & Quick Log). Plain value types, `Codable`
// so they can be stored in Firestore later without changes.
//
// A `WellnessDay` holds what the member did on one day (steps, meals, water, sleep, mood…).
// `WellnessMath` turns a day into the four pillar scores and the Wellness Score.

/// The mood check-in, from 1 (awful) to 5 (great).
enum Mood: Int, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case awful = 1
    case low
    case okay
    case good
    case great

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .awful: "Awful"
        case .low: "Low"
        case .okay: "Okay"
        case .good: "Good"
        case .great: "Great"
        }
    }

    /// From 0 (awful) to 1 (great).
    var share: Double { Double(rawValue - 1) / 4 }
}

/// The member's daily targets. Each pillar is scored against these.
struct WellnessTargets: Hashable, Sendable, Codable {
    var steps = 8_000
    var activeMinutes = 30
    var calories = 1_950
    var proteinGrams = 120
    var waterGlasses = 8
    /// 7 h 30 min.
    var sleepMinutes = 450
    var mindfulMinutes = 10

    static let standard = WellnessTargets()
}

/// What the member did on one day.
struct WellnessDay: Identifiable, Hashable, Sendable, Codable {
    /// The start of the day.
    var date: Date
    var steps = 0
    var activeMinutes = 0
    var caloriesBurned = 0
    var caloriesEaten = 0
    var proteinGrams = 0
    var waterGlasses = 0
    /// Sleep the night before this day.
    var sleepMinutes = 0
    var bedtime: Date?
    var mood: Mood?
    var mindfulMinutes = 0

    var id: Date { date }
}

/// The four pillar scores of one day, each from 0 to 100.
struct PillarScores: Hashable, Sendable {
    var move: Int
    var eat: Int
    var rest: Int
    var mind: Int

    subscript(pillar: Pillar) -> Int {
        switch pillar {
        case .move: move
        case .eat: eat
        case .rest: rest
        case .mind: mind
        }
    }

    /// The Wellness Score: the average of the four pillars, 25% each (Design Document).
    var overall: Int {
        Int((Double(move + eat + rest + mind) / 4).rounded())
    }

    /// The pillar with the lowest score (the first one on a tie), which the AI tip targets.
    var weakest: Pillar {
        Pillar.allCases.min { self[$0] < self[$1] } ?? .move
    }
}

/// One point on the Wellness Score trend chart.
struct ScorePoint: Identifiable, Hashable, Sendable {
    var date: Date
    var score: Int

    var id: Date { date }
}

/// The Day / Week / Month control on Screen 3.2.
enum ScoreRange: String, CaseIterable, Identifiable, Sendable {
    case day
    case week
    case month

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .day: "Day"
        case .week: "Week"
        case .month: "Month"
        }
    }

    /// How many days the trend chart covers (Day shows today's pillars instead of a trend).
    var dayCount: Int {
        switch self {
        case .day: 1
        case .week: 7
        case .month: 30
        }
    }
}

/// A short, actionable suggestion for the weakest pillar (the "Tip from Haraka AI").
struct WellnessTip: Equatable, Sendable {
    var pillar: Pillar
    var message: LocalizedStringResource
}

/// The part of the day, for the greeting on Home.
enum DayPart: Sendable {
    case morning
    case afternoon
    case evening

    var greeting: LocalizedStringResource {
        switch self {
        case .morning: "Good morning"
        case .afternoon: "Good afternoon"
        case .evening: "Good evening"
        }
    }
}
