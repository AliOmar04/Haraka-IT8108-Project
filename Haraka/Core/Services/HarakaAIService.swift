import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Where an answer from Haraka AI came from, shown under the message.
enum AIReplySource: String, Equatable, Sendable, Codable {
    /// Google Gemini, through the team's Firebase project (Firebase AI Logic).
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
    /// Writes the AI Weekly Plan (Screen 2.2). Always returns a plan inside `WeeklyPlanRules`.
    func weeklyPlan(for input: WeeklyPlanInput) async -> WeeklyPlan
}

/// Always answers with the offline coach. Used by tests, previews and when nothing else works.
final class OfflineAIService: HarakaAIService {
    func startNewChat() {}

    func reply(to question: String, context: CoachContext, history: [AIChatMessage]) async -> AIReply {
        AIReply(text: HarakaAICoach.reply(to: question, context: context), source: .offline)
    }

    func weeklyPlan(for input: WeeklyPlanInput) async -> WeeklyPlan {
        WeeklyPlanMaker.plan(for: input)
    }
}

/// The app's Haraka AI. For each question it tries, in order:
///   1. safety questions (pain, injury, feeling faint) → the offline coach, which says to call 999;
///   2. `AIGuard` → refuses prompt injection and too many messages on the phone;
///   3. Gemini, through Firebase (no API key in the app);
///   4. Apple's on-device model, if the phone supports Apple Intelligence;
///   5. the offline coach.
/// Only today's numbers are sent to the model, never the member's name, email or account.
final class HarakaAI: HarakaAIService {
    private let gemini: FirebaseGemini?
    private let offline = OfflineAIService()
    private var limiter: AIRateLimiter
    private let clock: () -> Date
    private let usesOnDeviceModel: Bool

    #if canImport(FoundationModels)
    private var onDeviceSession: LanguageModelSession?
    /// The instructions `onDeviceSession` was made with. New tone or language needs a new session.
    private var onDeviceInstructions = ""
    #endif

    init(
        gemini: FirebaseGemini? = FirebaseGemini.ifConfigured(),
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
        let topic = HarakaAICoach.topic(for: question)
        if topic == .safety || topic == .crisis {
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
        let system = AIGuard.systemPrompt(for: context.settings)

        if let gemini {
            do {
                let raw = try await gemini.reply(
                    prompt: AIGuard.prompt(question: clean, facts: facts), history: history, system: system
                )
                guard let text = AIGuard.checkedReply(raw) else {
                    return AIReply(text: AIGuard.leakRefusal, source: .guarded)
                }
                return AIReply(text: text, source: .cloud)
            } catch {
                // No internet, a blocked answer or the free limit is used up: try the next option.
            }
        }

        #if canImport(FoundationModels)
        if usesOnDeviceModel {
            do {
                if onDeviceInstructions != system { onDeviceSession = nil }
                let session = onDeviceSession ?? LanguageModelSession(instructions: system)
                onDeviceInstructions = system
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

    /// Gemini, then the on-device model, then the offline plan. The model's answer is only used when
    /// `WeeklyPlanRules` accepts it.
    func weeklyPlan(for input: WeeklyPlanInput) async -> WeeklyPlan {
        let offlinePlan = await offline.weeklyPlan(for: input)
        guard gemini != nil || usesOnDeviceModel, limiter.allow(at: clock()) else { return offlinePlan }

        let system = AIGuard.planSystemPrompt + "\n\n" + input.settings.styleInstructions
        let prompt = AIGuard.planPrompt(facts: WeeklyPlanMaker.facts(for: input))

        if let gemini, let text = try? await gemini.planJSON(prompt: prompt, system: system),
           let plan = Self.checkedPlan(text, input: input, source: .cloud) {
            return plan
        }

        #if canImport(FoundationModels)
        if usesOnDeviceModel {
            // Its own session, so the plan doesn't mix with the chat.
            let session = LanguageModelSession(instructions: system)
            if let response = try? await session.respond(to: prompt),
               let plan = Self.checkedPlan(response.content, input: input, source: .onDevice) {
                return plan
            }
        }
        #endif

        return offlinePlan
    }

    /// The model's JSON as a safe plan, or nil if it can't be read or used.
    static func checkedPlan(_ text: String, input: WeeklyPlanInput, source: AIReplySource) -> WeeklyPlan? {
        WeeklyPlanDraft.read(text).flatMap { WeeklyPlanRules.plan(from: $0, input: input, source: source) }
    }

    private static var onDeviceModelIsAvailable: Bool {
        #if canImport(FoundationModels)
        if case .available = SystemLanguageModel.default.availability { return true }
        #endif
        return false
    }
}
