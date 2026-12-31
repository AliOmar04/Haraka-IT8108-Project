import Foundation
import Observation

/// The member's inbox (Screen 12.1). Created once in `HarakaApp` and injected with
/// `.environment(_:)`, like `CommunityStore`. It listens to the database while Messages is open,
/// so a new message, an unread badge or a new chat shows up without refreshing.
@Observable
final class ChatStore {
    private(set) var conversations: [ChatConversation] = []
    private(set) var hasLoaded = false
    /// Nothing came back from the database in a while (e.g. no internet).
    private(set) var didFailToLoad = false
    var filter: ChatFilter = .all
    var searchText = ""

    @ObservationIgnored let service: any ChatService
    /// Whose chats `conversations` holds, so coming back to Messages keeps the list on screen.
    @ObservationIgnored private var watchedMemberID: String?

    init(service: any ChatService = MockChatService()) {
        self.service = service
    }

    var memberID: String { service.memberID }
    var memberName: String { service.memberName }

    /// The inbox as the filter chips and the search field show it, newest first.
    func visibleConversations(friendIDs: Set<String> = [], coachIDs: Set<String> = []) -> [ChatConversation] {
        ChatLogic.inbox(
            conversations, filter: filter, search: searchText, memberID: memberID,
            friendIDs: friendIDs, coachIDs: coachIDs
        )
    }

    var unreadTotal: Int {
        ChatLogic.totalUnread(conversations, memberID: memberID)
    }

    /// Listens to the member's conversations until the calling task is cancelled (the Messages
    /// screen closing). Start it again when the signed-in member changes.
    func watchInbox() async {
        // Only a different member starts from an empty list; the same member keeps theirs
        // until the new snapshot arrives, so the list doesn't flash a spinner when they come back.
        if watchedMemberID != memberID {
            watchedMemberID = memberID
            conversations = []
            hasLoaded = false
            searchText = ""
            filter = .all
        }
        didFailToLoad = false

        let patience = Task {
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled, !hasLoaded { didFailToLoad = true }
        }
        defer { patience.cancel() }

        for await list in service.conversations() {
            conversations = list
            hasLoaded = true
            didFailToLoad = false
        }
    }

    // MARK: New Chat

    /// People the member already chats with one to one, for New Chat before they type.
    var recentPeople: [ChatPerson] {
        ChatLogic.recentPeople(from: conversations, viewer: memberID)
    }

    /// People matching what the member typed. Nothing comes back for fewer than
    /// `ChatLogic.minSearchLength` letters, so New Chat never lists everyone.
    func searchPeople(_ text: String) async throws -> [ChatPerson] {
        guard let term = ChatLogic.searchTerm(text) else { return [] }
        return try await service.searchPeople(term)
    }

    func startDirectChat(with person: ChatPerson) async throws -> ChatTarget {
        let chat = try await service.startDirectChat(with: person)
        return ChatTarget(chat, viewer: memberID)
    }

    /// Sends one message to a person without opening the chat, e.g. a habit nudge (Screen 6.1).
    func send(_ text: String, to person: ChatPerson) async throws {
        let chat = try await service.startDirectChat(with: person)
        try await service.send(.text(text), in: chat.id)
    }

    /// The member left a community group, so they leave its chat too.
    func leaveGroupChat(groupID: String) async {
        await service.leaveMembership(of: ChatTarget.group(id: groupID, name: "").id)
    }

    /// The member left a challenge, or its host cancelled it (`isOver`), and its chat goes with it.
    func leaveChallengeChat(challengeID: String, isOver: Bool) async {
        let chatID = ChatTarget.challenge(id: challengeID, name: "").id
        if isOver {
            await service.close(chatID)
        } else {
            await service.leaveMembership(of: chatID)
        }
    }

    /// The host deleted a community group, so its chat closes for everyone.
    func closeGroupChat(groupID: String) async {
        await service.close(ChatTarget.group(id: groupID, name: "").id)
    }

    /// Enters the chat of a group or challenge the member just created or joined, without showing it.
    /// Whoever creates it is its admin, and joining leaves a "Khalid joined" note. If it fails, it
    /// happens when they open the chat.
    func prepareChat(for target: ChatTarget) async {
        _ = try? await service.open(target)
    }

    func startGroupChat(title: String, with people: [ChatPerson]) async throws -> ChatTarget {
        let chat = try await service.startGroupChat(title: title, with: people)
        return ChatTarget(chat, viewer: memberID)
    }

    /// The store for one open chat (Screen 12.2).
    func makeRoom(for target: ChatTarget) -> ChatRoomStore {
        ChatRoomStore(target: target.scoped(to: memberID), service: service)
    }
}

/// One open chat (Screen 12.2): its messages, who is in it and typing, and everything the member
/// can do there. It listens to the database while the chat is on screen.
@Observable
final class ChatRoomStore {
    let target: ChatTarget
    private(set) var conversation: ChatConversation?
    private(set) var messages: [ChatMessage] = []
    private(set) var presence: [ChatPresence] = []
    /// The current time, refreshed every few seconds, so "typing" and "online" fade out by themselves.
    private(set) var now: Date
    /// The chat opened and its first messages arrived.
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false
    /// The chat didn't open because the member isn't in this private group any more.
    private var wasRefused = false
    /// What the message bar holds.
    var draft = ""
    /// Shown in an alert; the screen clears it when dismissed.
    var errorMessage: String?

    @ObservationIgnored private let service: any ChatService
    @ObservationIgnored private let clock: () -> Date
    /// When "typing" was last sent, or `nil` when the member isn't typing.
    @ObservationIgnored private var lastTypingSent: Date?
    @ObservationIgnored private var lastMarkedMessageID: ChatMessage.ID?
    @ObservationIgnored private var hasMarkedRead = false

    init(target: ChatTarget, service: any ChatService, now: @escaping () -> Date = { .now }) {
        self.target = target
        self.service = service
        self.clock = now
        self.now = now()
    }

    var memberID: String { service.memberID }

    // MARK: Reading

    var title: String { conversation?.displayTitle(for: memberID) ?? target.title }

    var kind: ChatKind { conversation?.kind ?? target.kind }

    var pinnedText: String? { conversation?.pinned }

    /// Group admins pin and remove messages.
    var isAdmin: Bool { conversation?.isAdmin(memberID) ?? false }

    var canPin: Bool {
        guard let conversation else { return false }
        return ChatLogic.canPin(in: conversation, viewer: memberID)
    }

    /// "6 members · 3 online" for a group, "Online" for a person who is there now.
    var subtitle: String {
        guard let conversation else { return "" }
        let online = ChatLogic.onlineCount(presence, now: now)
        if conversation.kind == .direct {
            let others = presence.filter { $0.memberID != memberID && ChatLogic.isOnline($0, now: now) }
            return others.isEmpty ? "" : String(localized: "Online")
        }
        let count = conversation.memberIDs.count
        return count == 1
            ? String(localized: "1 member · \(online) online")
            : String(localized: "\(count) members · \(online) online")
    }

    // MARK: People

    /// Everyone in the chat, the member first.
    var people: [ChatPerson] {
        conversation.map { ChatLogic.people(in: $0, viewer: memberID) } ?? []
    }

    /// A group made in New Chat, which people can be added to, removed from and leave.
    var isPrivateGroup: Bool { ChatLogic.isPrivateGroup(target.id, kind: kind) }

    var canManagePeople: Bool {
        conversation.map { ChatLogic.canManagePeople(in: $0, viewer: memberID) } ?? false
    }

    /// The member was taken out of this private group or left it, or the chat was closed.
    var isNoLongerMember: Bool {
        if wasRefused { return true }
        guard let conversation else { return false }
        return !ChatLogic.mayTakePart(in: conversation, viewer: memberID)
    }

    func isMember(_ personID: String) -> Bool { conversation?.memberIDs.contains(personID) ?? false }

    func isGroupAdmin(_ personID: String) -> Bool { conversation?.isAdmin(personID) ?? false }

    func searchPeople(_ term: String) async throws -> [ChatPerson] {
        try await service.searchPeople(term)
    }

    func addPerson(_ person: ChatPerson) async throws {
        try await service.addPerson(person, to: target.id)
    }

    func removePerson(_ person: ChatPerson) async throws {
        try await service.removePerson(person, from: target.id)
    }

    func leaveGroup() async {
        await service.leaveMembership(of: target.id)
    }

    /// "Ali is typing…", or `nil` when no one is.
    var typingText: String? {
        ChatLogic.typingText(ChatLogic.typingNames(presence, viewer: memberID, now: now))
    }

    /// The member's latest message, when someone else has read it. Only that one shows "Seen".
    var seenMessageID: ChatMessage.ID? {
        guard let conversation,
              let id = ChatLogic.lastOwnMessageID(in: messages, viewer: memberID),
              let message = messages.first(where: { $0.id == id }),
              ChatLogic.isSeen(message, in: conversation, viewer: memberID) else { return nil }
        return id
    }

    func canRemove(_ message: ChatMessage) -> Bool {
        guard let conversation else { return false }
        return ChatLogic.canRemove(message, in: conversation, viewer: memberID)
    }

    func canReport(_ message: ChatMessage) -> Bool {
        ChatLogic.canReport(message, viewer: memberID)
    }

    // MARK: Listening

    /// Opens the chat and listens until the calling task is cancelled (the screen closing).
    func run() async {
        didFailToLoad = false
        do {
            conversation = try await service.open(target)
            wasRefused = false
        } catch ChatError.notAllowed {
            wasRefused = true
            return
        } catch {
            didFailToLoad = true
            return
        }
        let chatID = target.id

        // Nothing from the database in a while (e.g. a refused read): say so instead of spinning.
        let patience = Task {
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled, !hasLoaded { didFailToLoad = true }
        }
        defer { patience.cancel() }

        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.watchConversation() }
            group.addTask { await self.watchMessages() }
            group.addTask { await self.watchPresence() }
            group.addTask { await self.keepPresent() }
        }

        // The screen is gone: show the member as having left.
        lastTypingSent = nil
        Task { [service = self.service] in await service.leave(chatID) }
    }

    private func watchConversation() async {
        for await chat in service.conversation(id: target.id) {
            conversation = chat
        }
    }

    private func watchMessages() async {
        for await list in service.messages(in: target.id) {
            messages = list
            hasLoaded = true
            didFailToLoad = false
            // Not awaited, so a slow connection never holds up the next message.
            Task { await markReadIfNeeded() }
        }
    }

    private func watchPresence() async {
        for await list in service.presence(in: target.id) {
            presence = list
        }
    }

    /// Tells the others the member is here, and keeps the clock moving so typing fades out.
    private func keepPresent() async {
        var tick = 0
        while !Task.isCancelled {
            now = clock()
            // Typing stops by itself a few seconds after the last key press.
            if let last = lastTypingSent, now.timeIntervalSince(last) > ChatLogic.typingWindow {
                lastTypingSent = nil
            }
            // Every 21 seconds, well inside the 45 seconds a member counts as online.
            if tick % 7 == 0, !isNoLongerMember {
                await service.updatePresence(in: target.id, typing: lastTypingSent != nil)
            }
            tick += 1
            try? await Task.sleep(for: .seconds(3))
        }
    }

    /// Clears the unread badge when the chat opens and when someone else's message arrives.
    private func markReadIfNeeded() async {
        let latest = messages.last
        guard latest?.id != lastMarkedMessageID || !hasMarkedRead else { return }
        let isFirstTime = !hasMarkedRead
        // Everything since last time: someone else's message can arrive together with the member's own.
        let lastMarked = messages.lastIndex { $0.id == lastMarkedMessageID }
        let newMessages = messages.suffix(from: lastMarked.map { $0 + 1 } ?? 0)
        hasMarkedRead = true
        lastMarkedMessageID = latest?.id
        guard isFirstTime || newMessages.contains(where: { $0.senderID != memberID }), !isNoLongerMember else { return }
        try? await service.markRead(target.id)
    }

    // MARK: Typing

    /// Called when the message bar changes: tells the others the member is typing, at most
    /// every three seconds, and that they stopped when the bar is empty.
    func draftChanged() {
        let isTyping = !ChatLogic.trimmed(draft).isEmpty
        let date = clock()
        if isTyping {
            if let last = lastTypingSent, date.timeIntervalSince(last) < 3 { return }
            lastTypingSent = date
        } else {
            guard lastTypingSent != nil else { return }
            lastTypingSent = nil
        }
        let chatID = target.id
        Task { [service = self.service] in await service.updatePresence(in: chatID, typing: isTyping) }
    }

    // MARK: Sending

    /// Sends what the message bar holds. If sending fails, the text goes back into the bar.
    func sendDraft() async {
        let text = ChatLogic.trimmed(draft)
        guard !text.isEmpty else { return }
        draft = ""
        lastTypingSent = nil
        if await send(.text(text)) == false {
            // The next message may already be started: keep both.
            draft = draft.isEmpty ? text : text + "\n" + draft
        }
        await service.updatePresence(in: target.id, typing: false)
    }

    /// Creates a poll. Returns `false` when it isn't valid or couldn't be sent, so the form stays open.
    @discardableResult
    func sendPoll(question: String, answers: [String]) async -> Bool {
        await send(.poll(question: question, answers: answers))
    }

    /// Shares a finished workout as a card.
    func share(_ workout: CompletedWorkout) async {
        await send(.workout(CommunityStore.attachment(for: workout)))
    }

    @discardableResult
    private func send(_ content: ChatContent) async -> Bool {
        do {
            try await service.send(content, in: target.id)
            return true
        } catch {
            errorMessage = Self.message(for: error)
            return false
        }
    }

    // MARK: Polls, pins, removing and reporting

    func vote(for option: PollOption, on message: ChatMessage) async {
        do {
            try await service.vote(for: option.id, on: message.id, in: target.id)
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    func pin(_ message: ChatMessage) async {
        await setPinned(message.kind == .text ? message.text : message.preview)
    }

    func unpin() async {
        await setPinned(nil)
    }

    private func setPinned(_ text: String?) async {
        do {
            try await service.setPinned(text, in: target.id)
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    func remove(_ message: ChatMessage) async {
        do {
            try await service.remove(messageID: message.id, in: target.id)
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    func report(_ message: ChatMessage, reason: String) async {
        do {
            try await service.report(messageID: message.id, in: target.id, reason: reason)
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    // MARK: Errors

    /// What the alert says. The wording is plain; the details of a database error mean nothing here.
    static func message(for error: Error) -> String {
        switch error as? ChatError {
        case .messageTooLong:
            String(localized: "A message can have up to \(ChatLogic.maxMessageLength) characters.")
        case .invalidPoll:
            String(localized: "A poll needs a question and two to four different answers.")
        case .suspended:
            String(localized: "Your account is suspended, so you can't send messages.")
        case .notAllowed:
            String(localized: "You can't do that in this chat.")
        case .emptyMessage:
            String(localized: "Write something first.")
        default:
            String(localized: "That didn't work. Check your internet connection and try again.")
        }
    }
}
