import FirebaseAILogic
import FirebaseCore
import Foundation

/// Calls Google Gemini for Haraka AI (Feature 2) and Meal Scan (Feature 7) through Firebase AI Logic.
///
/// The app has no Gemini API key: the request goes to the team's Firebase project (from
/// `GoogleService-Info.plist`), and Firebase adds the key on Google's servers. So everyone who
/// runs the app gets Gemini, with nothing to set up.
///
/// If Firebase doesn't answer (no internet, the free limit is used up), `HarakaAI` uses the
/// on-device model or the offline coach instead.
final class FirebaseGemini {
    static let modelName = "gemini-3.5-flash-lite"
    /// How many earlier messages are sent with each question, so answers follow the conversation.
    static let historyLimit = 6
    /// Seconds to wait before trying the next option.
    static let timeout: TimeInterval = 20
    /// A photo takes longer to upload and read.
    static let photoTimeout: TimeInterval = 30

    private let ai: FirebaseAI

    private init(ai: FirebaseAI) {
        self.ai = ai
    }

    /// Nil when Firebase hasn't started, for example in previews.
    static func ifConfigured() -> FirebaseGemini? {
        guard FirebaseApp.app() != nil else { return nil }
        return FirebaseGemini(ai: FirebaseAI.firebaseAI(backend: .googleAI()))
    }

    enum GeminiError: Error {
        case empty
    }

    /// Sends the prompt (built by `AIGuard.prompt`) with the system prompt and the last few
    /// messages, and returns the model's text.
    func reply(prompt: String, history: [AIChatMessage], system: String) async throws -> String {
        try await send(
            Self.turns(prompt: prompt, history: history),
            system: system,
            configuration: GenerationConfig(maxOutputTokens: 400)
        )
    }

    /// Asks for a JSON answer (the AI Weekly Plan) and returns the JSON as text.
    func planJSON(prompt: String, system: String) async throws -> String {
        try await send(
            Self.turns(prompt: prompt, history: []),
            system: system,
            configuration: GenerationConfig(
                maxOutputTokens: 1_500, responseMIMEType: "application/json", responseSchema: Self.planSchema
            )
        )
    }

    /// Asks which foods are in a meal photo (Feature 7) and returns the JSON as text.
    func mealJSON(photo: Data, system: String) async throws -> String {
        let parts: [any Part] = [
            InlineDataPart(data: photo, mimeType: "image/jpeg"), TextPart("Which foods are in this photo?"),
        ]
        return try await send(
            [ModelContent(role: "user", parts: parts)],
            system: system,
            configuration: GenerationConfig(
                temperature: 0.2, maxOutputTokens: 1_500, responseMIMEType: "application/json", responseSchema: Self.mealSchema
            ),
            timeout: Self.photoTimeout
        )
    }

    private func send(_ turns: [Turn], system: String, configuration: GenerationConfig) async throws -> String {
        try await send(
            turns.map { ModelContent(role: $0.role, parts: $0.text) }, system: system, configuration: configuration
        )
    }

    /// Throws if Gemini blocked the question or the answer.
    private func send(
        _ contents: [ModelContent], system: String, configuration: GenerationConfig, timeout: TimeInterval = FirebaseGemini.timeout
    ) async throws -> String {
        let model = ai.generativeModel(
            modelName: Self.modelName,
            generationConfig: configuration,
            safetySettings: Self.safetySettings,
            systemInstruction: ModelContent(role: "system", parts: system),
            requestOptions: RequestOptions(timeout: timeout)
        )

        let answer: String?
        do {
            answer = try await model.generateContent(contents).text
        } catch GenerateContentError.responseStoppedEarly(let reason, let response) where reason == .maxTokens {
            // A long answer that was cut off is still useful.
            answer = response.text
        }
        guard let text = answer, !text.isEmpty else { throw GeminiError.empty }
        return text
    }

    // MARK: Request

    /// One message of the conversation, as Gemini expects it.
    struct Turn: Equatable {
        var role: String
        var text: String
    }

    /// Earlier questions are sanitized again and wrapped like the new one, so an old message can't
    /// carry instructions either.
    static func turns(prompt: String, history: [AIChatMessage]) -> [Turn] {
        let earlier = history.suffix(historyLimit).map { message in
            message.isFromMember
                ? Turn(role: "user", text: "<member_question>\n\(AIGuard.sanitized(message.text))\n</member_question>")
                : Turn(role: "model", text: message.text)
        }
        return earlier + [Turn(role: "user", text: prompt)]
    }

    /// The exact shape of the plan (`WeeklyPlanDraft`). Without it the model sometimes puts the
    /// nutrition targets inside each day, and the plan can't be read.
    private static var planSchema: Schema {
        let day = Schema.object(properties: [
            "activity": .enumeration(values: PlanActivity.allCases.map(\.rawValue)),
            "name": .string(),
            "minutes": .integer(),
            "intensity": .enumeration(values: PlanIntensity.allCases.map(\.rawValue)),
            "time": .enumeration(values: PlanTime.allCases.map(\.rawValue)),
            "steps": .integer(),
        ])
        return .object(properties: [
            "days": .array(items: day, minItems: WeeklyPlanRules.dayCount, maxItems: WeeklyPlanRules.dayCount),
            "calories": .integer(),
            "protein": .integer(),
            "water": .integer(),
            "why": .string(),
        ])
    }

    /// The exact shape of `MealPhotoDraft`.
    private static var mealSchema: Schema {
        let food = Schema.object(properties: [
            "catalogID": .enumeration(values: NutritionFood.catalog.map(\.id) + [MealPhotoRules.otherFood]),
            "name": .string(),
            "portion": .string(),
            "count": .double(),
            "calories": .double(),
            "protein": .double(),
            "carbs": .double(),
            "fat": .double(),
        ])
        return .object(properties: ["foods": .array(items: food, maxItems: MealPhotoRules.maximumFoods)])
    }

    private static var safetySettings: [SafetySetting] {
        [HarmCategory.harassment, .hateSpeech, .sexuallyExplicit, .dangerousContent].map {
            SafetySetting(harmCategory: $0, threshold: .blockMediumAndAbove)
        }
    }
}
