import Foundation

/// The rules of Feature 12 · Real-time Group Chat that need no screen and no database: which chats
/// a filter shows, what the inbox row says, who is online or typing, who has seen a message, and
/// when a poll is valid. Kept in one place so the unit tests can check them directly.
enum ChatLogic {

    // MARK: Limits

    static let maxMessageLength = 1_000
    static let maxPollQuestionLength = 120
    static let maxPollOptionLength = 40
    static let pollOptionRange = 2...4

    /// A member counts as online when they were seen in the chat this recently. The open chat
    /// refreshes it more often than this.
    static let onlineWindow: TimeInterval = 45
    /// How long "typing" lasts after the last key press.
    static let typingWindow: TimeInterval = 5

    // MARK: Text

    static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// A short id piece made from a name, e.g. "Steps Battle" → "steps-battle".
    static func slug(_ text: String) -> String {
        let words = text.lowercased().split { !$0.isLetter && !$0.isNumber }
        let joined = words.joined(separator: "-")
        return joined.isEmpty ? "chat" : joined
    }

    /// The letters on a group's picture: the first letter of its first two words, e.g.
    /// "Manama Strength Club" → "MS". Empty when the name has no letters or numbers.
    static func initials(of name: String) -> String {
        name.split { !$0.isLetter && !$0.isNumber }
            .prefix(2)
            .compactMap(\.first)
            // Arabic letters would otherwise join into something that reads like a word.
            .map { String($0).uppercased() }
            .joined(separator: "\u{200C}")
    }

    /// The same id for a pair of members, whoever starts the chat.
    static func directID(_ first: String, _ second: String) -> String {
        "direct_" + [first, second].sorted().joined(separator: "_")
    }

    // MARK: Inbox (Screen 12.1)

    /// The chats a filter shows. A one-to-one chat is under Friends or Coaches when the other person
    /// is one of the member's friends, or a coach or nutrition advisor.
    static func matches(
        _ conversation: ChatConversation, filter: ChatFilter, memberID: String,
        friendIDs: Set<String> = [], coachIDs: Set<String> = []
    ) -> Bool {
        let isDirect = conversation.kind == .direct
        let others = Set(conversation.memberIDs).subtracting([memberID])
        return switch filter {
        case .all: true
        case .friends: isDirect && !others.isDisjoint(with: friendIDs)
        case .groups: !isDirect
        case .coaches: isDirect && !others.isDisjoint(with: coachIDs)
        case .direct: isDirect
        }
    }

    /// Search looks at the chat's name and at its latest message.
    static func matches(_ conversation: ChatConversation, search: String, memberID: String) -> Bool {
        let query = trimmed(search)
        guard !query.isEmpty else { return true }
        return conversation.displayTitle(for: memberID).localizedStandardContains(query)
            || conversation.lastText.localizedStandardContains(query)
    }

    /// The inbox: filtered, searched and newest first.
    static func inbox(
        _ conversations: [ChatConversation], filter: ChatFilter, search: String, memberID: String,
        friendIDs: Set<String> = [], coachIDs: Set<String> = []
    ) -> [ChatConversation] {
        conversations
            .filter { matches($0, filter: filter, memberID: memberID, friendIDs: friendIDs, coachIDs: coachIDs) }
            .filter { matches($0, search: search, memberID: memberID) }
            .sorted { $0.activityDate > $1.activityDate }
    }

    static func totalUnread(_ conversations: [ChatConversation], memberID: String) -> Int {
        conversations.reduce(0) { $0 + $1.unreadCount(for: memberID) }
    }

    /// The line under a chat's name: "Ali: 2k more steps…", or "You: …" for the member's own.
    static func preview(of conversation: ChatConversation, memberID: String) -> String {
        guard !conversation.lastText.isEmpty else { return String(localized: "No messages yet") }
        if conversation.lastSenderID == memberID {
            return String(localized: "You: \(conversation.lastText)")
        }
        if conversation.kind == .direct || conversation.lastSenderName.isEmpty {
            return conversation.lastText
        }
        return "\(conversation.lastSenderName): \(conversation.lastText)"
    }

    /// The time on an inbox row: the time today, "Yesterday", the weekday this week, else the date.
    static func timeLabel(for date: Date, now: Date, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return String(localized: "Yesterday")
        }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        if (2..<7).contains(days) {
            return date.formatted(.dateTime.weekday(.abbreviated))
        }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }

    // MARK: Presence (Screen 12.2)

    static func isOnline(_ presence: ChatPresence, now: Date) -> Bool {
        now.timeIntervalSince(presence.lastSeen) <= onlineWindow
    }

    static func isTyping(_ presence: ChatPresence, now: Date) -> Bool {
        guard let until = presence.typingUntil else { return false }
        return until > now
    }

    /// Members online right now, the viewer included.
    static func onlineCount(_ presence: [ChatPresence], now: Date) -> Int {
        presence.filter { isOnline($0, now: now) }.count
    }

    /// Who is typing, other than the viewer, in a stable order.
    static func typingNames(_ presence: [ChatPresence], viewer memberID: String, now: Date) -> [String] {
        presence
            .filter { $0.memberID != memberID && isOnline($0, now: now) && isTyping($0, now: now) }
            .map(\.name)
            .sorted()
    }

    /// "Ali is typing…", "Ali and Sara are typing…", "3 people are typing…"; `nil` when no one is.
    static func typingText(_ names: [String]) -> String? {
        switch names.count {
        case 0: nil
        case 1: String(localized: "\(names[0]) is typing…")
        case 2: String(localized: "\(names[0]) and \(names[1]) are typing…")
        default: String(localized: "\(names.count) people are typing…")
        }
    }

    // MARK: Read status

    /// Whether another member has opened the chat since this message was sent.
    static func isSeen(_ message: ChatMessage, in conversation: ChatConversation, viewer memberID: String) -> Bool {
        conversation.reads.contains { reader, readAt in
            reader != memberID && readAt >= message.createdAt
        }
    }

    /// The member's own latest message, which is the only one that shows "Seen".
    static func lastOwnMessageID(in messages: [ChatMessage], viewer memberID: String) -> ChatMessage.ID? {
        messages.last { $0.senderID == memberID && $0.kind != .system && !$0.isRemoved }?.id
    }

    // MARK: Permissions

    /// The sender and a group admin may remove a message.
    static func canRemove(_ message: ChatMessage, in conversation: ChatConversation, viewer memberID: String) -> Bool {
        guard !message.isRemoved, message.kind != .system else { return false }
        return message.senderID == memberID || conversation.isAdmin(memberID)
    }

    /// Whether the pinned banner is showing this message's words.
    static func isPinned(_ message: ChatMessage, in conversation: ChatConversation) -> Bool {
        conversation.pinned == trimmed(message.preview)
    }

    /// Whether the inbox is showing this message as the chat's latest one.
    static func isLatest(_ message: ChatMessage, in conversation: ChatConversation) -> Bool {
        guard let latest = conversation.lastMessageAt else { return false }
        return abs(latest.timeIntervalSince(message.createdAt)) < 0.001
    }

    // MARK: Finding people (New Chat)

    /// Fewest letters a search needs. New Chat never lists everyone, so the app keeps working
    /// when it has many thousands of members.
    static let minSearchLength = 2
    /// Most people a search brings back.
    static let maxSearchResults = 20
    /// Most people in a recent-chats list.
    static let maxRecentPeople = 6

    /// The text to search for, or nil while there are too few letters.
    static func searchTerm(_ text: String) -> String? {
        let term = trimmed(text)
        return term.count >= minSearchLength ? term : nil
    }

    /// The spellings a name search tries. Firestore matches the start of a name and cares about
    /// capital letters, so "sara", "Sara" and "SARA" are all tried for what was typed.
    static func nameVariants(of term: String) -> [String] {
        let firstUpper = term.prefix(1).uppercased() + term.dropFirst()
        var seen = Set<String>()
        return [term, term.lowercased(), term.capitalized, firstUpper]
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// People the member has chatted with one to one, the most recent first. These show in
    /// New Chat before anything is typed.
    static func recentPeople(from conversations: [ChatConversation], viewer memberID: String) -> [ChatPerson] {
        var seen = Set<String>()
        return conversations
            .filter { $0.kind == .direct && $0.memberIDs.count == 2 && $0.memberIDs.contains(memberID) }
            .sorted { $0.activityDate > $1.activityDate }
            .compactMap { conversation -> ChatPerson? in
                guard let other = conversation.memberIDs.first(where: { $0 != memberID }),
                      seen.insert(other).inserted else { return nil }
                let name = conversation.memberNames[other] ?? conversation.title
                return ChatPerson(id: other, name: name, role: nil)
            }
            .prefix(maxRecentPeople)
            .map { $0 }
    }

    /// Only a group admin pins. A direct chat has no admin.
    static func canPin(in conversation: ChatConversation, viewer memberID: String) -> Bool {
        conversation.kind != .direct && conversation.isAdmin(memberID)
    }

    /// A group made in New Chat, whose admins choose who is in it. Its id is `group_` and a UUID;
    /// a community group's chat has that group's own id instead.
    static func isPrivateGroup(_ chatID: String, kind: ChatKind) -> Bool {
        let prefix = "group_"
        return kind == .group && chatID.hasPrefix(prefix) && UUID(uuidString: String(chatID.dropFirst(prefix.count))) != nil
    }

    /// Whether this member may read and write in the chat. Opening a community group's or a
    /// challenge's chat joins it; a private group needs an admin to add them. A closed chat is for nobody.
    static func mayTakePart(in conversation: ChatConversation, viewer memberID: String) -> Bool {
        guard !conversation.isClosed else { return false }
        return !isPrivateGroup(conversation.id, kind: conversation.kind) || conversation.memberIDs.contains(memberID)
    }

    /// The admins of a private group add and remove people.
    static func canManagePeople(in conversation: ChatConversation, viewer memberID: String) -> Bool {
        isPrivateGroup(conversation.id, kind: conversation.kind)
            && conversation.memberIDs.contains(memberID) && conversation.isAdmin(memberID)
    }

    /// Everyone in the chat: the viewer first, then the others by name.
    static func people(in conversation: ChatConversation, viewer memberID: String) -> [ChatPerson] {
        conversation.memberIDs
            .map { ChatPerson(id: $0, name: conversation.memberNames[$0] ?? String(localized: "Member"), role: nil) }
            .sorted {
                if ($0.id == memberID) != ($1.id == memberID) { return $0.id == memberID }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
    }

    /// Members report other people's messages, never their own or the chat's notes.
    static func canReport(_ message: ChatMessage, viewer memberID: String) -> Bool {
        !message.isRemoved && message.kind != .system && message.senderID != memberID
    }

    // MARK: Polls

    /// The options of a new poll, or `nil` when it isn't valid: a question, and two to four
    /// different answers, each filled in. Empty answers are dropped before counting.
    static func pollOptions(question: String, answers: [String]) -> [PollOption]? {
        let question = trimmed(question)
        guard !question.isEmpty, question.count <= maxPollQuestionLength else { return nil }

        let cleaned = answers.map { trimmed($0) }.filter { !$0.isEmpty }
        guard pollOptionRange.contains(cleaned.count),
              cleaned.allSatisfy({ $0.count <= maxPollOptionLength }),
              Set(cleaned.map { $0.lowercased() }).count == cleaned.count else { return nil }

        return cleaned.enumerated().map { PollOption(id: "option\($0.offset)", text: $0.element) }
    }

    /// The share of the votes an option has, from 0 to 1 (0 when no one has voted).
    static func share(of optionID: PollOption.ID, in message: ChatMessage) -> Double {
        guard message.totalVotes > 0 else { return 0 }
        return Double(message.voteCount(for: optionID)) / Double(message.totalVotes)
    }
}
