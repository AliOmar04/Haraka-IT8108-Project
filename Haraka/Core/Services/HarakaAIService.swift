import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Where an answer from Haraka AI came from, shown under the message.
enum AIReplySource: Equatable, Sendable {
    /// Google Gemini, through its API (needs the API key in `Secrets.plist`).
    case cloud
    /// Apple's on-device model (Apple Intelligence, Foundation Models framework).
    case onDevice
    /// The offline coach (`HarakaAICoach`), used when no model is available.
    case offline
    /// Refused on the phone by `AIGuard` (prompt injection or too many messages).
    case guarded
    /// A pain or injury question, answered on the phone with the 999 advice and never sent to a model.
    case safety
}

struct AIReply: Equatable, Sendable {
    var text: String
    var source: AIReplySource
}

/// Answers the member's questions in the AI Coach Chat (Screen 2.1).
protocol HarakaAIService: AnyObject {
    /// Forgets the conversation, for "New chat".
    func startNewChat()
    /// `history` is the conversation so far, oldest first, without the new question.
    func reply(to question: String, context: CoachContext, history: [AIChatMessage]) async -> AIReply
}

/// Always answers with the offline coach. Used by tests, previews and when nothing else works.
final class OfflineAIService: HarakaAIService {
    func startNewChat() {}

    func reply(to question: String, context: CoachContext, history: [AIChatMessage]) async -> AIReply {
        AIReply(text: HarakaAICoach.reply(to: question, context: context), source: .offline)
    }
}

/// The app's Haraka AI. For each question it tries, in order:
///   1. safety questions (pain, injury, feeling faint) → the offline coach, which says to call 999;
///   2. `AIGuard` → refuses prompt injection and too many messages on the phone;
///   3. Gemini, if an API key is set in `Secrets.plist`;
///   4. Apple's on-device model, if the phone supports Apple Intelligence;
///   5. the offline coach.
/// Only today's numbers are sent to the model, never the member's name, email or account.
final class HarakaAI: HarakaAIService {
    private let gemini: GeminiClient?
    private let offline = OfflineAIService()
    private var limiter: AIRateLimiter
    private let clock: () -> Date
    private let usesOnDeviceModel: Bool

    #if canImport(FoundationModels)
    private var onDeviceSession: LanguageModelSession?
    #endif

    init(
        gemini: GeminiClient? = GeminiClient.fromSecrets(),
        limiter: AIRateLimiter = AIRateLimiter(),
        allowOnDeviceModel: Bool = true,
        now: @escaping () -> Date = { .now }
    ) {
        self.gemini = gemini
        self.limiter = limiter
        self.clock = now
        self.usesOnDeviceModel = allowOnDeviceModel && Self.onDeviceModelIsAvailable
    }

    /// What answers the member's questions, for the header of the chat.
    var engine: AIReplySource {
        if gemini != nil { return .cloud }
        return usesOnDeviceModel ? .onDevice : .offline
    }

    func startNewChat() {
        #if canImport(FoundationModels)
        onDeviceSession = nil
        #endif
    }

    func reply(to question: String, context: CoachContext, history: [AIChatMessage]) async -> AIReply {
        if HarakaAICoach.topic(for: question) == .safety {
            return AIReply(text: HarakaAICoach.reply(to: question, context: context), source: .safety)
        }

        let clean: String
        switch AIGuard.check(question) {
        case .success(let text):
            clean = text
        case .failure(let refusal) where refusal.reason == .promptInjection:
            return AIReply(text: AIGuard.injectionRefusal, source: .guarded)
        case .failure:
            return await offline.reply(to: question, context: context, history: history)
        }

        // The offline coach costs nothing, so only model requests count towards the limit.
        guard gemini != nil || usesOnDeviceModel else {
            return await offline.reply(to: clean, context: context, history: history)
        }
        guard limiter.allow(at: clock()) else {
            return AIReply(text: AIGuard.rateLimitRefusal, source: .guarded)
        }

        let facts = HarakaAICoach.summary(of: context)

        if let gemini {
            do {
                let raw = try await gemini.reply(prompt: AIGuard.prompt(question: clean, facts: facts), history: history)
                guard let text = AIGuard.checkedReply(raw) else {
                    return AIReply(text: AIGuard.leakRefusal, source: .guarded)
                }
                return AIReply(text: text, source: .cloud)
            } catch {
                // No internet, a wrong key or the quota is used up: try the next option.
            }
        }

        #if canImport(FoundationModels)
        if usesOnDeviceModel {
            do {
                let session = onDeviceSession ?? LanguageModelSession(instructions: AIGuard.systemPrompt)
                onDeviceSession = session
                let response = try await session.respond(to: AIGuard.prompt(question: clean, facts: facts))
                guard let text = AIGuard.checkedReply(response.content) else {
                    onDeviceSession = nil
                    return AIReply(text: AIGuard.leakRefusal, source: .guarded)
                }
                return AIReply(text: text, source: .onDevice)
            } catch {
                // The conversation is too long or the model refused: start a new session next time.
                onDeviceSession = nil
            }
        }
        #endif

        return await offline.reply(to: clean, context: context, history: history)
    }

    private static var onDeviceModelIsAvailable: Bool {
        #if canImport(FoundationModels)
        if case .available = SystemLanguageModel.default.availability { return true }
        #endif
        return false
    }
}
