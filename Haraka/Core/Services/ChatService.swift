import Foundation

/// What a member sends from the message bar (Screen 12.2).
enum ChatContent: Equatable, Sendable {
    case text(String)
    /// A finished workout, shown as a card.
    case workout(WorkoutAttachment)
    case poll(question: String, answers: [String])

    /// The message for this content, or the reason it can't be sent. Both services use it, so
    /// the rules are the same for sample data and for Firestore.
    func makeMessage(
        id: String = UUID().uuidString, senderID: String, senderName: String, now: Date
    ) throws -> ChatMessage {
        switch self {
        case .text(let text):
            let text = ChatLogic.trimmed(text)
            guard !text.isEmpty else { throw ChatError.emptyMessage }
            guard text.count <= ChatLogic.maxMessageLength else { throw ChatError.messageTooLong }
            return ChatMessage(id: id, kind: .text, senderID: senderID, senderName: senderName, text: text, createdAt: now)

        case .workout(let workout):
            return ChatMessage(id: id, kind: .workout, senderID: senderID, senderName: senderName, workout: workout, createdAt: now)

        case .poll(let question, let answers):
            guard let options = ChatLogic.pollOptions(question: question, answers: answers) else {
                throw ChatError.invalidPoll
            }
            return ChatMessage(
                id: id, kind: .poll, senderID: senderID, senderName: senderName,
                text: ChatLogic.trimmed(question), pollOptions: options, createdAt: now
            )
        }
    }
}

/// Loads and changes chats. `ChatStore` and `ChatRoomStore` depend on this protocol, so the
/// in-memory sample service (used by previews and UI tests) and the Firestore service are
/// interchangeable. The `AsyncStream`s are live: they give the current value first and then every
/// change, until the caller stops listening.
protocol ChatService: AnyObject {
    /// The signed-in member, as the other members of a chat see them.
    var memberID: String { get }
    var memberName: String { get }

    // MARK: Listening

    /// The member's conversations (Screen 12.1), as they change.
    func conversations() -> AsyncStream<[ChatConversation]>
    /// One conversation: its pinned message, members and read times.
    func conversation(id chatID: String) -> AsyncStream<ChatConversation>
    /// The chat's messages, oldest first, as they arrive.
    func messages(in chatID: String) -> AsyncStream<[ChatMessage]>
    /// Who is in the chat right now and who is typing.
    func presence(in chatID: String) -> AsyncStream<[ChatPresence]>

    // MARK: Opening and starting chats

    /// Opens the chat for a group, a challenge or a person, making it the first time and adding
    /// the member to a group chat they haven't been in before.
    func open(_ target: ChatTarget) async throws -> ChatConversation
    /// People whose name starts with `term` (coaches, advisors and other members), not the member,
    /// at most `ChatLogic.maxSearchResults`. New Chat never lists everyone.
    func searchPeople(_ term: String) async throws -> [ChatPerson]
    func startDirectChat(with person: ChatPerson) async throws -> ChatConversation
    func startGroupChat(title: String, with people: [ChatPerson]) async throws -> ChatConversation

    // MARK: People in a private group

    /// Adds someone to a group made in New Chat. Group admins only.
    func addPerson(_ person: ChatPerson, to chatID: String) async throws
    /// Takes someone else out of a group made in New Chat. Group admins only.
    func removePerson(_ person: ChatPerson, from chatID: String) async throws

    // MARK: Messages

    func send(_ content: ChatContent, in chatID: String) async throws
    /// Votes for an option, or changes the member's earlier vote.
    func vote(for optionID: PollOption.ID, on messageID: ChatMessage.ID, in chatID: String) async throws
    /// Marks the chat as read: clears the member's unread count and records when they read it.
    func markRead(_ chatID: String) async throws
    /// Shows the member as present, and typing or not. Called when the chat opens, now and then
    /// while it stays open, and as the member types.
    func updatePresence(in chatID: String, typing: Bool) async
    /// Shows the member as gone from the chat.
    func leave(_ chatID: String) async
    /// Takes the member out of a group or challenge chat for good, e.g. after they leave the group.
    /// The chat leaves their Messages list. Opening it again, as a member, joins it again.
    func leaveMembership(of chatID: String) async

    /// Takes everyone out of the chat of a group or challenge that no longer exists, so it leaves
    /// their Messages lists. Its host only.
    func close(_ chatID: String) async

    // MARK: Moderation

    /// Pins a message to the top of the chat, or clears it with `nil`. Group admins only.
    func setPinned(_ text: String?, in chatID: String) async throws
    /// Removes a message. Its sender or a group admin.
    func remove(messageID: ChatMessage.ID, in chatID: String) async throws
    /// Sends a message to Admin moderation (Feature 15).
    func report(messageID: ChatMessage.ID, in chatID: String, reason: String) async throws
}
