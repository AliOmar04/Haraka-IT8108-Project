import Foundation

/// Hands out live values to everyone who is listening, for the in-memory chat service.
final class ChatSubscribers<Value: Sendable> {
    private var continuations: [UUID: AsyncStream<Value>.Continuation] = [:]

    /// A stream that gives `initial` first and every later `publish`, until it is no longer read.
    func stream(starting initial: Value) -> AsyncStream<Value> {
        AsyncStream { continuation in
            let id = UUID()
            continuations[id] = continuation
            continuation.yield(initial)
            continuation.onTermination = { [weak self] _ in
                Task { @MainActor [weak self] in self?.continuations[id] = nil }
            }
        }
    }

    func publish(_ value: Value) {
        for continuation in continuations.values {
            continuation.yield(value)
        }
    }
}

/// In-memory chat service with sample chats based on the mockups (Screens 12.1 and 12.2). It is
/// what previews and the UI tests use. Changes are kept until the app quits.
///
/// With a `replyDelay`, the other person in a chat answers a text message: they show as typing,
/// then reply, so the typing indicator and a live incoming message can be seen without a second phone.
final class MockChatService: ChatService {

    let memberID: String
    let memberName: String

    private var chats: [String: ChatConversation]
    private var storedMessages: [String: [ChatMessage]]
    private var presenceByChat: [String: [String: ChatPresence]] = [:]
    private(set) var reports: [ChatReport] = []

    private let now: () -> Date
    private let replyDelay: Duration?

    private let inboxSubscribers = ChatSubscribers<[ChatConversation]>()
    private var chatSubscribers: [String: ChatSubscribers<ChatConversation>] = [:]
    private var messageSubscribers: [String: ChatSubscribers<[ChatMessage]>] = [:]
    private var presenceSubscribers: [String: ChatSubscribers<[ChatPresence]>] = [:]

    /// - Parameters:
    ///   - now: the current date (injectable for tests).
    ///   - replyDelay: how long before the other person answers a text message; `nil` for never.
    init(now: @escaping () -> Date = { .now }, replyDelay: Duration? = nil) {
        self.now = now
        self.replyDelay = replyDelay
        let user = MockSessionService.sampleUser(for: .member)
        memberID = user.id
        memberName = user.name
        let sample = SampleChat.make(memberID: user.id, memberName: user.name, now: now())
        chats = Dictionary(uniqueKeysWithValues: sample.conversations.map { ($0.id, $0) })
        storedMessages = sample.messages
    }

    // MARK: Listening

    func conversations() -> AsyncStream<[ChatConversation]> {
        inboxSubscribers.stream(starting: myConversations)
    }

    func conversation(id chatID: String) -> AsyncStream<ChatConversation> {
        let subscribers = chatSubscribers[chatID] ?? ChatSubscribers()
        chatSubscribers[chatID] = subscribers
        guard let chat = chats[chatID] else { return AsyncStream { $0.finish() } }
        return subscribers.stream(starting: chat)
    }

    func messages(in chatID: String) -> AsyncStream<[ChatMessage]> {
        let subscribers = messageSubscribers[chatID] ?? ChatSubscribers()
        messageSubscribers[chatID] = subscribers
        return subscribers.stream(starting: storedMessages[chatID] ?? [])
    }

    func presence(in chatID: String) -> AsyncStream<[ChatPresence]> {
        let subscribers = presenceSubscribers[chatID] ?? ChatSubscribers()
        presenceSubscribers[chatID] = subscribers
        return subscribers.stream(starting: presenceList(chatID))
    }

    // MARK: Opening and starting chats

    func open(_ target: ChatTarget) async throws -> ChatConversation {
        if let personID = target.personID {
            return try await startDirectChat(with: ChatPerson(id: personID, name: target.title))
        }
        if var chat = chats[target.id] {
            guard ChatLogic.mayTakePart(in: chat, viewer: memberID) else { throw ChatError.notAllowed }
            let needsAdmin = chat.adminIDs.isEmpty
            if chat.kind != .direct, !chat.memberIDs.contains(memberID) || needsAdmin {
                let isNew = !chat.memberIDs.contains(memberID)
                if isNew { chat.memberIDs.append(memberID) }
                if needsAdmin { chat.adminIDs = [memberID] }
                chat.memberNames[memberID] = memberName
                save(chat)
                if isNew {
                    let note = ChatMessage.joined(ChatPerson(id: memberID, name: memberName), at: now())
                    storedMessages[chat.id]?.removeAll { $0.id == note.id }
                    append(note, to: chat.id, countsAsActivity: false)
                }
            }
            return chat
        }
        let chat = ChatConversation(
            id: target.id, kind: target.kind, title: target.title,
            memberIDs: [memberID], memberNames: [memberID: memberName], adminIDs: [memberID], createdAt: now()
        )
        save(chat)
        return chat
    }

    func searchPeople(_ term: String) async throws -> [ChatPerson] {
        // Names that start with the text, ignoring capitals: what the Firestore search finds.
        let term = ChatLogic.trimmed(term).lowercased()
        guard !term.isEmpty else { return [] }
        return SampleChat.people
            .filter { $0.id != memberID && $0.name.lowercased().hasPrefix(term) }
            .prefix(ChatLogic.maxSearchResults)
            .map { $0 }
    }

    func startDirectChat(with person: ChatPerson) async throws -> ChatConversation {
        let id = ChatLogic.directID(memberID, person.id)
        if let existing = chats[id] { return existing }
        let chat = ChatConversation(
            id: id, kind: .direct, title: person.name,
            memberIDs: [memberID, person.id], memberNames: [memberID: memberName, person.id: person.name],
            createdAt: now()
        )
        save(chat)
        return chat
    }

    func startGroupChat(title: String, with people: [ChatPerson]) async throws -> ChatConversation {
        let title = ChatLogic.trimmed(title)
        guard !people.isEmpty else { throw ChatError.noPeopleChosen }
        guard !title.isEmpty else { throw ChatError.emptyMessage }

        var names = [memberID: memberName]
        for person in people { names[person.id] = person.name }
        let chat = ChatConversation(
            id: "group_\(UUID().uuidString)", kind: .group, title: title,
            memberIDs: [memberID] + people.map(\.id), memberNames: names, adminIDs: [memberID], createdAt: now()
        )
        save(chat)
        return chat
    }

    // MARK: People in a private group

    func addPerson(_ person: ChatPerson, to chatID: String) async throws {
        guard var chat = chats[chatID] else { throw ChatError.notFound }
        guard ChatLogic.canManagePeople(in: chat, viewer: memberID) else { throw ChatError.notAllowed }
        guard !chat.memberIDs.contains(person.id) else { return }
        chat.memberIDs.append(person.id)
        chat.memberNames[person.id] = person.name
        save(chat)
        note(String(localized: "\(memberName) added \(person.name)"), in: chatID)
    }

    func removePerson(_ person: ChatPerson, from chatID: String) async throws {
        guard var chat = chats[chatID] else { throw ChatError.notFound }
        guard ChatLogic.canManagePeople(in: chat, viewer: memberID), person.id != memberID else {
            throw ChatError.notAllowed
        }
        guard chat.memberIDs.contains(person.id) else { return }
        chat.memberIDs.removeAll { $0 == person.id }
        chat.adminIDs.removeAll { $0 == person.id }
        chat.memberNames[person.id] = nil
        chat.unread[person.id] = nil
        chat.reads[person.id] = nil
        save(chat)
        note(String(localized: "\(memberName) removed \(person.name)"), in: chatID)
    }

    /// A note from the chat itself. It doesn't count as a new message.
    private func note(_ text: String, in chatID: String) {
        append(
            ChatMessage(kind: .system, senderID: memberID, senderName: memberName, text: text, createdAt: now()),
            to: chatID, countsAsActivity: false
        )
    }

    // MARK: Messages

    func send(_ content: ChatContent, in chatID: String) async throws {
        guard let chat = chats[chatID] else { throw ChatError.notFound }
        guard ChatLogic.mayTakePart(in: chat, viewer: memberID) else { throw ChatError.notAllowed }
        let message = try content.makeMessage(senderID: memberID, senderName: memberName, now: now())
        append(message, to: chatID)

        if case .text = content, let delay = replyDelay {
            Task { await reply(in: chatID, after: delay) }
        }
    }

    func vote(for optionID: PollOption.ID, on messageID: ChatMessage.ID, in chatID: String) async throws {
        guard var messages = storedMessages[chatID],
              let index = messages.firstIndex(where: { $0.id == messageID }),
              messages[index].kind == .poll else { throw ChatError.notFound }
        guard messages[index].pollOptions.contains(where: { $0.id == optionID }) else { throw ChatError.invalidPoll }

        messages[index].votes[memberID] = optionID
        storedMessages[chatID] = messages
        messageSubscribers[chatID]?.publish(messages)
    }

    func markRead(_ chatID: String) async throws {
        guard var chat = chats[chatID] else { throw ChatError.notFound }
        chat.unread[memberID] = 0
        chat.reads[memberID] = now()
        save(chat)
    }

    func updatePresence(in chatID: String, typing: Bool) async {
        setPresence(memberID: memberID, name: memberName, in: chatID, typing: typing)
    }

    func leave(_ chatID: String) async {
        var all = presenceByChat[chatID] ?? [:]
        all[memberID] = nil
        presenceByChat[chatID] = all
        presenceSubscribers[chatID]?.publish(presenceList(chatID))
    }

    func leaveMembership(of chatID: String) async {
        await leave(chatID)
        guard var chat = chats[chatID], chat.kind != .direct else { return }
        chat.memberIDs.removeAll { $0 == memberID }
        chat.adminIDs.removeAll { $0 == memberID }
        chat.memberNames[memberID] = nil
        chat.unread[memberID] = nil
        chat.reads[memberID] = nil
        save(chat)
    }

    func close(_ chatID: String) async {
        guard var chat = chats[chatID] else { return }
        chat.memberIDs = []
        chat.adminIDs = []
        chat.isClosed = true
        save(chat)
    }

    // MARK: Moderation

    func setPinned(_ text: String?, in chatID: String) async throws {
        guard var chat = chats[chatID] else { throw ChatError.notFound }
        guard ChatLogic.canPin(in: chat, viewer: memberID) else { throw ChatError.notAllowed }
        let pinned = text.map(ChatLogic.trimmed).flatMap { $0.isEmpty ? nil : $0 }
        chat.pinned = pinned
        save(chat)
        if pinned != nil {
            append(
                ChatMessage(kind: .system, senderID: memberID, senderName: memberName,
                            text: String(localized: "\(memberName) pinned a message"), createdAt: now()),
                to: chatID, countsAsActivity: false
            )
        }
    }

    func remove(messageID: ChatMessage.ID, in chatID: String) async throws {
        guard var chat = chats[chatID], var messages = storedMessages[chatID],
              let index = messages.firstIndex(where: { $0.id == messageID }) else { throw ChatError.notFound }
        guard ChatLogic.canRemove(messages[index], in: chat, viewer: memberID) else { throw ChatError.notAllowed }

        let isPinned = ChatLogic.isPinned(messages[index], in: chat)
        let isLatest = ChatLogic.isLatest(messages[index], in: chat)
        messages[index].isRemoved = true
        storedMessages[chatID] = messages
        messageSubscribers[chatID]?.publish(messages)

        if isPinned { chat.pinned = nil }
        if isLatest { chat.lastText = messages[index].preview }
        if isPinned || isLatest { save(chat) }
    }

    func report(messageID: ChatMessage.ID, in chatID: String, reason: String) async throws {
        guard let message = storedMessages[chatID]?.first(where: { $0.id == messageID }) else { throw ChatError.notFound }
        guard ChatLogic.canReport(message, viewer: memberID) else { throw ChatError.notAllowed }
        reports.append(ChatReport(chatID: chatID, messageID: messageID, reason: reason))
    }

    // MARK: Helpers

    /// The member's chats, as the inbox lists them.
    private var myConversations: [ChatConversation] {
        chats.values.filter { $0.memberIDs.contains(memberID) }
    }

    private func save(_ chat: ChatConversation) {
        chats[chat.id] = chat
        chatSubscribers[chat.id]?.publish(chat)
        inboxSubscribers.publish(myConversations)
    }

    private func append(_ message: ChatMessage, to chatID: String, countsAsActivity: Bool = true) {
        storedMessages[chatID, default: []].append(message)
        messageSubscribers[chatID]?.publish(storedMessages[chatID] ?? [])

        guard countsAsActivity, var chat = chats[chatID] else { return }
        chat.lastText = message.preview
        chat.lastSenderID = message.senderID
        chat.lastSenderName = message.senderName
        chat.lastMessageAt = message.createdAt
        // Everyone but the sender has one more to read. The sender has read their own.
        for other in chat.memberIDs where other != message.senderID {
            chat.unread[other, default: 0] += 1
        }
        chat.unread[message.senderID] = 0
        save(chat)
    }

    private func presenceList(_ chatID: String) -> [ChatPresence] {
        Array((presenceByChat[chatID] ?? [:]).values)
    }

    private func setPresence(memberID: String, name: String, in chatID: String, typing: Bool) {
        let date = now()
        presenceByChat[chatID, default: [:]][memberID] = ChatPresence(
            memberID: memberID, name: name, lastSeen: date,
            typingUntil: typing ? date.addingTimeInterval(ChatLogic.typingWindow) : nil
        )
        presenceSubscribers[chatID]?.publish(presenceList(chatID))
    }

    /// The first other person in the chat types for a moment and answers.
    private func reply(in chatID: String, after delay: Duration) async {
        guard let chat = chats[chatID],
              let replier = chat.memberIDs.first(where: { $0 != memberID }),
              let name = chat.memberNames[replier] else { return }
        do {
            try await Task.sleep(for: delay)
            setPresence(memberID: replier, name: name, in: chatID, typing: true)
            try await Task.sleep(for: delay)
        } catch {
            return
        }
        setPresence(memberID: replier, name: name, in: chatID, typing: false)
        append(
            ChatMessage(senderID: replier, senderName: name, text: SampleChat.reply(for: storedMessages[chatID]?.count ?? 0), createdAt: now()),
            to: chatID
        )
    }
}

/// A message a member reported, kept by the sample service so tests can check it.
struct ChatReport: Hashable, Sendable {
    var chatID: String
    var messageID: String
    var reason: String
}

/// Sample people and conversations, based on the mockups for Screens 12.1 and 12.2.
enum SampleChat {

    static let ali = ChatPerson(id: "sample-ali", name: "Ali", role: .member)
    static let khalid = ChatPerson(id: "sample-khalid", name: "Khalid", role: .member)
    static let ahmed = ChatPerson(id: "sample-ahmed", name: "Ahmed", role: .member)
    static let coachSara = ChatPerson(id: "sample-sara", name: "Coach Sara M.", role: .coach)
    static let drMaryam = ChatPerson(id: "sample-maryam", name: "Dr. Maryam (Nutrition)", role: .advisor)

    /// People New Chat lists in sample mode.
    /// A friend in the sample Friends list.
    static let fatima = ChatPerson(id: "fatima", name: "Fatima K.", role: .member)
    static let coachIDs: Set<String> = [coachSara.id, drMaryam.id]

    static let people = [coachSara, drMaryam, ali, khalid, ahmed]

    private static let replies = [
        "Sounds good! 👍", "I'm in.", "Let's do it.", "See you there!", "Great idea.",
    ]

    /// A different answer each time, in a fixed order.
    static func reply(for messageCount: Int) -> String {
        replies[messageCount % replies.count]
    }

    static func make(memberID: String, memberName: String, now: Date) -> (conversations: [ChatConversation], messages: [String: [ChatMessage]]) {
        func ago(days: Int = 0, hours: Int = 0, minutes: Int = 0) -> Date {
            now.addingTimeInterval(-Double(minutes * 60 + hours * 3_600 + days * 86_400))
        }
        func text(_ id: String, _ person: ChatPerson, _ body: String, _ date: Date) -> ChatMessage {
            ChatMessage(id: id, senderID: person.id, senderName: person.name, text: body, createdAt: date)
        }

        // Steps Battle: the challenge chat from Screen 12.2, with a shared workout and a poll.
        let stepsID = ChatTarget.challenge(id: SampleChallenges.stepsBattleID, name: "Steps Battle").id
        let walk = ChatMessage(
            id: "steps-walk", kind: .workout, senderID: ali.id, senderName: ali.name,
            workout: WorkoutAttachment(name: "Arad Fort loop", kind: .outdoorRun, minutes: 58, calories: 410),
            createdAt: ago(hours: 1, minutes: 40)
        )
        let poll = ChatMessage(
            id: "steps-poll", kind: .poll, senderID: ali.id, senderName: ali.name, text: "Saturday run time?",
            pollOptions: [PollOption(id: "option0", text: "6:00 AM"), PollOption(id: "option1", text: "7:00 PM")],
            votes: ["v1": "option0", "v2": "option0", "v3": "option0", "v4": "option0", "v5": "option1", "v6": "option1"],
            createdAt: ago(hours: 1, minutes: 20)
        )
        // The sample Steps Battle ends three days from now.
        let lastDay = now.addingTimeInterval(3 * 86_400).formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "en_US")))
        let stepsMessages = [
            text("steps-1", khalid, "Who is up for the evening walk at Arad Fort?", ago(hours: 2)),
            text("steps-2", ChatPerson(id: memberID, name: memberName, role: .member), "I'm in! 7 PM?", ago(hours: 1, minutes: 50)),
            walk,
            poll,
            text("steps-3", ali, "2k more steps and I pass you!", ago(minutes: 12)),
        ]
        let steps = ChatConversation(
            id: stepsID, kind: .challenge, title: "Steps Battle",
            memberIDs: [memberID, ali.id, khalid.id, ahmed.id, "sample-noor", "sample-omar"],
            memberNames: [memberID: memberName, ali.id: ali.name, khalid.id: khalid.name, ahmed.id: ahmed.name,
                          "sample-noor": "Noor", "sample-omar": "Omar"],
            adminIDs: [memberID], pinned: "Challenge ends \(lastDay) 11:59 PM",
            lastText: "2k more steps and I pass you!", lastSenderID: ali.id, lastSenderName: ali.name,
            lastMessageAt: ago(minutes: 12), unread: [memberID: 3], reads: [:], createdAt: ago(days: 4)
        )

        // Coach Sara M.
        let saraID = ChatLogic.directID(memberID, coachSara.id)
        let sara = ChatConversation(
            id: saraID, kind: .direct, title: coachSara.name,
            memberIDs: [memberID, coachSara.id], memberNames: [memberID: memberName, coachSara.id: coachSara.name],
            lastText: "Great form today! Next week we add weight.", lastSenderID: coachSara.id, lastSenderName: coachSara.name,
            lastMessageAt: ago(minutes: 30), createdAt: ago(days: 10)
        )

        // Bahrain Morning Runners.
        let runnersID = ChatTarget.group(id: SampleCommunity.morningRunnersID, name: "Bahrain Morning Runners").id
        let runners = ChatConversation(
            id: runnersID, kind: .group, title: "Bahrain Morning Runners",
            memberIDs: [memberID, ahmed.id, ali.id], memberNames: [memberID: memberName, ahmed.id: ahmed.name, ali.id: ali.name],
            adminIDs: [ahmed.id],
            lastText: "Who is coming Saturday?", lastSenderID: ahmed.id, lastSenderName: ahmed.name,
            lastMessageAt: ago(hours: 3), unread: [memberID: 12], createdAt: ago(days: 30)
        )

        // Waterfront Walk · Live (the chat of a live group activity, Feature 5).
        let sunset = ChatConversation(
            id: "live_sunset-walk", kind: .live, title: "Waterfront Walk · Live",
            memberIDs: [memberID, ali.id], memberNames: [memberID: memberName, ali.id: ali.name],
            lastText: "Location sharing ended", lastSenderID: ali.id, lastSenderName: ali.name,
            lastMessageAt: ago(days: 1), createdAt: ago(days: 1, hours: 2)
        )

        // Dr. Maryam (Nutrition).
        let maryamID = ChatLogic.directID(memberID, drMaryam.id)
        let maryam = ChatConversation(
            id: maryamID, kind: .direct, title: drMaryam.name,
            memberIDs: [memberID, drMaryam.id], memberNames: [memberID: memberName, drMaryam.id: drMaryam.name],
            lastText: "Sent you a new meal plan", lastSenderID: drMaryam.id, lastSenderName: drMaryam.name,
            lastMessageAt: ago(days: 3), createdAt: ago(days: 20)
        )

        // Fatima K., a friend.
        let fatimaID = ChatLogic.directID(memberID, fatima.id)
        let friend = ChatConversation(
            id: fatimaID, kind: .direct, title: fatima.name,
            memberIDs: [memberID, fatima.id], memberNames: [memberID: memberName, fatima.id: fatima.name],
            lastText: "Same time tomorrow?", lastSenderID: fatima.id, lastSenderName: fatima.name,
            lastMessageAt: ago(hours: 5), createdAt: ago(days: 12)
        )

        let messages: [String: [ChatMessage]] = [
            fatimaID: [text("fatima-1", fatima, "Same time tomorrow?", ago(hours: 5))],
            stepsID: stepsMessages,
            saraID: [
                text("sara-1", ChatPerson(id: memberID, name: memberName, role: .member), "Finished the upper body session.", ago(hours: 1)),
                text("sara-2", coachSara, "Great form today! Next week we add weight.", ago(minutes: 30)),
            ],
            runnersID: [text("runners-1", ahmed, "Who is coming Saturday?", ago(hours: 3))],
            maryamID: [text("maryam-1", drMaryam, "Sent you a new meal plan", ago(days: 3))],
            "live_sunset-walk": [text("sunset-1", ali, "Location sharing ended", ago(days: 1))],
        ]
        return ([steps, sara, runners, friend, sunset, maryam], messages)
    }
}
