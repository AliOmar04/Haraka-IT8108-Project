import Foundation
import Observation

/// One message in the AI Coach Chat.
struct AIChatMessage: Identifiable, Equatable, Sendable, Codable {
    var id = UUID()
    var isFromMember: Bool
    var text: String
    /// Where Haraka AI's answer came from (nil for the member's own messages).
    var source: AIReplySource?
}

/// The conversation on Screen 2.1 AI Coach Chat: the messages, the draft and whether Haraka AI
/// is still answering. The view passes today's data (`CoachContext`) with each question, so
/// the answer always uses the latest Quick Log entries.
@Observable
final class AICoachStore {
    private(set) var messages: [AIChatMessage] = []
    var draft = ""
    private(set) var isThinking = false

    /// What answers the questions (Gemini, the on-device model or the offline coach), for the header.
    /// Starts as what is set up, then follows the last real answer, so the header never says
    /// "Your wellness coach" alone when Gemini failed and another engine answered.
    private(set) var engine: AIReplySource

    @ObservationIgnored private let service: any HarakaAIService
    /// Called when the conversation changes, so `HarakaAIStore` can save it.
    @ObservationIgnored var onChange: ([AIChatMessage]) -> Void = { _ in }
    /// Messages before this one stay on the screen but are no longer sent to the model.
    @ObservationIgnored private var firstMessageForModel = 0
    /// Goes up when another conversation is opened, so an answer to the old one is thrown away.
    @ObservationIgnored private var conversation = 0

    init(service: any HarakaAIService, engine: AIReplySource) {
        self.service = service
        self.engine = engine
    }

    /// The draft without spaces at the ends, cut to the longest question allowed.
    var trimmedDraft: String {
        String(draft.trimmingCharacters(in: .whitespacesAndNewlines).prefix(HarakaAICoach.maximumQuestionLength))
    }

    var canSend: Bool { !trimmedDraft.isEmpty && !isThinking }

    /// Whether the member has asked anything yet (the suggestions show until then).
    var hasStarted: Bool { messages.contains { $0.isFromMember } }

    /// Sends the draft.
    func sendDraft(context: CoachContext) async {
        guard canSend else { return }
        let question = trimmedDraft
        draft = ""
        await ask(question, context: context)
    }

    /// Sends a question, e.g. a suggestion chip, and waits for Haraka AI's answer.
    func ask(_ question: String, context: CoachContext) async {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !isThinking else { return }
        let history = Self.historyForModel(Array(messages.dropFirst(firstMessageForModel)))
        let askedIn = self.conversation
        messages.append(AIChatMessage(isFromMember: true, text: question))
        isThinking = true
        let reply = await service.reply(to: question, context: context, history: history)
        guard askedIn == self.conversation else { return }
        messages.append(AIChatMessage(isFromMember: false, text: reply.text, source: reply.source))
        if reply.source != .guarded && reply.source != .safety {
            engine = reply.source
        }
        isThinking = false
        onChange(messages)
    }

    /// The conversation as the model may see it: questions that were refused on the phone (prompt
    /// injection, too many messages) or answered locally (safety) are left out, with their answers,
    /// so blocked text is never sent to the model on a later turn.
    static func historyForModel(_ messages: [AIChatMessage]) -> [AIChatMessage] {
        var kept: [AIChatMessage] = []
        var index = 0
        while index < messages.count {
            let message = messages[index]
            let next = index + 1 < messages.count ? messages[index + 1] : nil
            if message.isFromMember, let answer = next, !answer.isFromMember {
                if answer.source != .guarded && answer.source != .safety {
                    kept.append(message)
                    kept.append(answer)
                }
                index += 2
            } else {
                if message.source != .guarded && message.source != .safety {
                    kept.append(message)
                }
                index += 1
            }
        }
        return kept
    }

    /// Starts a new chat.
    func clear() {
        guard !isThinking else { return }
        open([])
        onChange(messages)
    }

    /// Shows a saved conversation, or an empty one, e.g. after signing in or out.
    func open(_ saved: [AIChatMessage]) {
        conversation += 1
        messages = saved
        draft = ""
        isThinking = false
        firstMessageForModel = 0
        service.startNewChat()
    }

    /// The member changed what Haraka AI may use. Earlier answers can contain data that is now
    /// switched off, so they are not sent to the model again.
    func forgetEarlierMessages() {
        firstMessageForModel = messages.count
        service.startNewChat()
    }
}
