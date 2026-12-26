import Foundation

/// Calls Google's Gemini API for Haraka AI (Feature 2).
///
/// The API key is read from `Secrets.plist`, which is in `.gitignore` and must never be committed:
/// the repo is public, and Google disables any key it finds on GitHub. Copy `Secrets.example.plist`
/// to `Secrets.plist` in the same folder and paste your own key from https://aistudio.google.com/apikey.
/// Without a working key, Haraka AI uses the on-device model or the offline coach instead.
///
/// Note: a key inside an app can be pulled out of the app file. For the App Store the request
/// should go through a small server (for example a Firebase Cloud Function) that holds the key.
final class GeminiClient {
    let model: String
    private let apiKey: String
    private let session: URLSession
    /// How many earlier messages are sent with each question, so answers follow the conversation.
    static let historyLimit = 6

    init(apiKey: String, model: String = "gemini-3.5-flash-lite", session: URLSession = .shared) {
        self.apiKey = apiKey
        self.model = model
        self.session = session
    }

    /// A client using the key in `Secrets.plist`, or nil if there is no key.
    static func fromSecrets(bundle: Bundle = .main) -> GeminiClient? {
        guard
            let url = bundle.url(forResource: "Secrets", withExtension: "plist"),
            let data = try? Data(contentsOf: url),
            let values = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
            let key = (values["GEMINI_API_KEY"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
            isUsableKey(key)
        else { return nil }
        let model = (values["GEMINI_MODEL"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "gemini-3.5-flash-lite"
        return GeminiClient(apiKey: key, model: model)
    }

    /// Rejects an empty key or the placeholder from `Secrets.example.plist`.
    static func isUsableKey(_ key: String) -> Bool {
        !key.isEmpty && !key.uppercased().contains("PASTE") && key.count >= 20
    }

    enum GeminiError: Error {
        case badResponse(status: Int)
        case blocked
        case empty
    }

    /// Sends the prompt (built by `AIGuard.prompt`) with the system prompt and the last few
    /// messages, and returns the model's text.
    func reply(prompt: String, history: [AIChatMessage], system: String? = nil) async throws -> String {
        try await send(makeRequest(prompt: prompt, history: history, system: system))
    }

    /// Asks for a JSON answer (the AI Weekly Plan) and returns the JSON as text.
    func json(prompt: String, system: String) async throws -> String {
        try await send(makeRequest(
            prompt: prompt, history: [], system: system,
            generation: GenerationConfig(temperature: 0.7, maxOutputTokens: 1_500, responseMimeType: "application/json")
        ))
    }

    private func send(_ request: URLRequest) async throws -> String {
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw GeminiError.badResponse(status: status) }
        return try Self.text(from: data)
    }

    func makeRequest(
        prompt: String, history: [AIChatMessage], system: String? = nil, generation: GenerationConfig? = nil
    ) throws -> URLRequest {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "generativelanguage.googleapis.com"
        components.path = "/v1beta/models/\(model):generateContent"
        guard let url = components.url else { throw GeminiError.empty }

        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // The key goes in a header, not the URL, so it doesn't end up in logs.
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONEncoder().encode(Self.body(
            prompt: prompt, history: history, system: system, generation: generation
        ))
        return request
    }

    // MARK: Request body

    struct Body: Encodable {
        var systemInstruction: Content
        var contents: [Content]
        var generationConfig: GenerationConfig
        var safetySettings: [SafetySetting]

        enum CodingKeys: String, CodingKey {
            case systemInstruction = "system_instruction"
            case contents
            case generationConfig
            case safetySettings
        }
    }

    struct Content: Codable {
        var role: String?
        var parts: [Part]
    }

    struct Part: Codable {
        var text: String?
    }

    struct GenerationConfig: Encodable {
        var temperature = 0.5
        var maxOutputTokens = 400
        /// "application/json" for the weekly plan; left out of the request when nil.
        var responseMimeType: String?
    }

    struct SafetySetting: Encodable {
        var category: String
        var threshold = "BLOCK_MEDIUM_AND_ABOVE"
    }

    /// `system` is the chat's system prompt and `generation` the chat's settings unless given.
    static func body(
        prompt: String, history: [AIChatMessage], system: String? = nil, generation: GenerationConfig? = nil
    ) -> Body {
        // Earlier questions are sanitized again and wrapped like the new one, so an old message
        // can't carry instructions either.
        let earlier = history.suffix(historyLimit).map { message in
            Content(
                role: message.isFromMember ? "user" : "model",
                parts: [Part(text: message.isFromMember
                    ? "<member_question>\n\(AIGuard.sanitized(message.text))\n</member_question>"
                    : message.text)]
            )
        }
        return Body(
            systemInstruction: Content(role: nil, parts: [Part(text: system ?? AIGuard.systemPrompt)]),
            contents: earlier + [Content(role: "user", parts: [Part(text: prompt)])],
            generationConfig: generation ?? GenerationConfig(),
            safetySettings: [
                "HARM_CATEGORY_HARASSMENT",
                "HARM_CATEGORY_HATE_SPEECH",
                "HARM_CATEGORY_SEXUALLY_EXPLICIT",
                "HARM_CATEGORY_DANGEROUS_CONTENT",
            ].map { SafetySetting(category: $0) }
        )
    }

    // MARK: Response

    private struct Response: Decodable {
        struct Candidate: Decodable {
            var content: Content?
            var finishReason: String?
        }
        struct PromptFeedback: Decodable {
            var blockReason: String?
        }
        var candidates: [Candidate]?
        var promptFeedback: PromptFeedback?
    }

    /// The answer's text. Throws if Gemini blocked the question or the answer.
    static func text(from data: Data) throws -> String {
        let response = try JSONDecoder().decode(Response.self, from: data)
        if response.promptFeedback?.blockReason != nil { throw GeminiError.blocked }
        guard let candidate = response.candidates?.first else { throw GeminiError.empty }
        if candidate.finishReason == "SAFETY" || candidate.finishReason == "PROHIBITED_CONTENT" {
            throw GeminiError.blocked
        }
        let text = (candidate.content?.parts ?? []).compactMap(\.text).joined()
        guard !text.isEmpty else { throw GeminiError.empty }
        return text
    }
}
