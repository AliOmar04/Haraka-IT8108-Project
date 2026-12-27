import Foundation

// AI Personalisation & Privacy (Feature 2 · Screen 2.3). What Haraka AI may use, how it speaks,
// and the daily check-in. Saved per account on the phone by `HarakaAIStore`.

/// One kind of personal data Haraka AI can use. The member can switch each one off.
enum AIDataSource: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case activity
    case meals
    case sleepAndMood
    case weather

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .activity: "Workouts & steps"
        case .meals: "Meals & nutrition"
        case .sleepAndMood: "Sleep & mood"
        case .weather: "Location & weather"
        }
    }

    /// The short name on the chips in the chat.
    var chipTitle: LocalizedStringResource {
        switch self {
        case .activity: "Activity"
        case .meals: "Meals"
        case .sleepAndMood: "Sleep & mood"
        case .weather: "Weather"
        }
    }

    var symbol: AppSymbol {
        switch self {
        case .activity: .train
        case .meals: .food
        case .sleepAndMood: .rest
        case .weather: .heat
        }
    }
}

enum AICoachTone: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case motivating
    case calm
    case direct

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .motivating: "Motivating"
        case .calm: "Calm"
        case .direct: "Direct"
        }
    }

    /// Added to the system prompt.
    var instruction: String {
        switch self {
        case .motivating: "Sound encouraging and energetic, and point out what the member has already done well."
        case .calm: "Sound calm, gentle and reassuring. Avoid pressure and exclamation marks."
        case .direct: "Be direct and brief: the answer first, then the next step, with no small talk."
        }
    }
}

enum AICoachLanguage: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case english
    case arabic

    var id: Self { self }

    /// Each language is written in its own language, as in the system's language list.
    var title: String {
        switch self {
        case .english: "English"
        case .arabic: "العربية"
        }
    }

    /// Added to the system prompt.
    var instruction: String {
        switch self {
        case .english: "Answer in English, unless the member writes in another language; then use theirs."
        case .arabic:
            // Without the second part, the model sometimes got a number wrong in Arabic answers.
            "Always answer in simple Arabic, even when the member writes in English. "
                + "Write only in Arabic, with no English words, and copy every number exactly as it is in the data."
        }
    }
}

struct AISettings: Hashable, Sendable, Codable {
    var allowedSources: Set<AIDataSource> = Set(AIDataSource.allCases)
    var tone: AICoachTone = .motivating
    var language: AICoachLanguage = .english
    /// An evening notification that asks the member to look back on their day.
    var dailyCheckIn = false

    func allows(_ source: AIDataSource) -> Bool { allowedSources.contains(source) }

    /// The allowed sources in the order they are listed on the screen.
    var sourcesInOrder: [AIDataSource] { AIDataSource.allCases.filter(allows) }

    /// The tone and language rules added after a system prompt.
    var styleInstructions: String {
        """
        Style:
        - \(tone.instruction)
        - \(language.instruction)
        """
    }
}
