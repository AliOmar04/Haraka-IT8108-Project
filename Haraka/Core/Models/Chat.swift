import Foundation

// Chat models (Feature 12 · Real-time Group Chat). Plain value types, `Codable` so they are stored
// in Firestore exactly as they are. The decoders accept documents that lack the newer fields.

/// What a conversation is. The Messages filters group these (Screen 12.1).
enum ChatKind: String, Hashable, Sendable, Codable {
    /// A community group's chat (Feature 11) or a group the member made in New Chat.
    case group
    /// The chat of a friend challenge (Feature 10).
    case challenge
    /// The chat of a live group activity (Feature 5).
    case live
    /// One person, such as a coach or advisor.
    case direct
}

/// The filter chips on Screen 12.1.
enum ChatFilter: String, CaseIterable, Identifiable, Hashable, Sendable {
    case all
    case friends
    case groups
    case coaches
    /// Every one-to-one chat, for coaches and advisors.
    case direct

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .all: "All"
        case .friends: "Friends"
        case .groups: "Groups"
        case .coaches: "Coaches"
        case .direct: "Direct"
        }
    }

    /// The chips an account sees. Only members have friends and coaches of their own.
    static func options(for role: UserRole?) -> [ChatFilter] {
        switch role {
        case .coach, .advisor: [.all, .direct, .groups]
        default: [.all, .friends, .groups, .coaches]
        }
    }
}

/// One conversation in the inbox: its members, its pinned message and its latest message.
struct ChatConversation: Identifiable, Hashable, Sendable, Codable {
    let id: String
    var kind: ChatKind
    var title: String
    var memberIDs: [String]
    /// Member id → display name, so a message list and a direct chat's title need no extra lookup.
    var memberNames: [String: String]
    /// Members who can pin and remove messages. The member who made the chat is the first.
    var adminIDs: [String]
    var pinned: String?
    var lastText: String
    var lastSenderID: String
    var lastSenderName: String
    var lastMessageAt: Date?
    /// Member id → messages that member hasn't read.
    var unread: [String: Int]
    /// Member id → when that member last opened the chat. Drives "Seen".
    var reads: [String: Date]
    var createdAt: Date
    /// The group or challenge it belonged to is gone, so nobody can open it again.
    var isClosed: Bool

    init(
        id: String,
        kind: ChatKind,
        title: String,
        memberIDs: [String] = [],
        memberNames: [String: String] = [:],
        adminIDs: [String] = [],
        pinned: String? = nil,
        lastText: String = "",
        lastSenderID: String = "",
        lastSenderName: String = "",
        lastMessageAt: Date? = nil,
        unread: [String: Int] = [:],
        reads: [String: Date] = [:],
        createdAt: Date = .now,
        isClosed: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.memberIDs = memberIDs
        self.memberNames = memberNames
        self.adminIDs = adminIDs
        self.pinned = pinned
        self.lastText = lastText
        self.lastSenderID = lastSenderID
        self.lastSenderName = lastSenderName
        self.lastMessageAt = lastMessageAt
        self.unread = unread
        self.reads = reads
        self.createdAt = createdAt
        self.isClosed = isClosed
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, title, memberIDs, memberNames, adminIDs, pinned
        case lastText, lastSenderID, lastSenderName, lastMessageAt, unread, reads, createdAt, isClosed
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        kind = try values.decodeIfPresent(ChatKind.self, forKey: .kind) ?? .group
        title = try values.decodeIfPresent(String.self, forKey: .title) ?? ""
        memberIDs = try values.decodeIfPresent([String].self, forKey: .memberIDs) ?? []
        memberNames = try values.decodeIfPresent([String: String].self, forKey: .memberNames) ?? [:]
        adminIDs = try values.decodeIfPresent([String].self, forKey: .adminIDs) ?? []
        pinned = try values.decodeIfPresent(String.self, forKey: .pinned)
        lastText = try values.decodeIfPresent(String.self, forKey: .lastText) ?? ""
        lastSenderID = try values.decodeIfPresent(String.self, forKey: .lastSenderID) ?? ""
        lastSenderName = try values.decodeIfPresent(String.self, forKey: .lastSenderName) ?? ""
        lastMessageAt = try values.decodeIfPresent(Date.self, forKey: .lastMessageAt)
        unread = try values.decodeIfPresent([String: Int].self, forKey: .unread) ?? [:]
        reads = try values.decodeIfPresent([String: Date].self, forKey: .reads) ?? [:]
        createdAt = try values.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
        isClosed = try values.decodeIfPresent(Bool.self, forKey: .isClosed) ?? false
    }

    /// The name this member sees: a direct chat is named after the other person.
    func displayTitle(for memberID: String) -> String {
        guard kind == .direct,
              let other = memberIDs.first(where: { $0 != memberID }),
              let name = memberNames[other] else { return title }
        return name
    }

    func unreadCount(for memberID: String) -> Int { unread[memberID] ?? 0 }

    func isAdmin(_ memberID: String) -> Bool { adminIDs.contains(memberID) }

    /// When the latest message was sent, or when the chat was made if it is still empty.
    var activityDate: Date { lastMessageAt ?? createdAt }
}

/// One answer a poll offers.
struct PollOption: Identifiable, Hashable, Sendable, Codable {
    let id: String
    var text: String
}

/// A message in a chat: text, a shared workout, a poll, or a note from the chat itself.
struct ChatMessage: Identifiable, Hashable, Sendable, Codable {
    enum Kind: String, Hashable, Sendable, Codable {
        case text
        case workout
        case poll
        /// "Khalid created the group", shown in the middle of the chat.
        case system
    }

    let id: String
    var kind: Kind
    var senderID: String
    var senderName: String
    /// The text, the poll's question, or a system note.
    var text: String
    /// The shared workout card.
    var workout: WorkoutAttachment?
    var pollOptions: [PollOption]
    /// Member id → the option that member voted for. One vote each.
    var votes: [String: String]
    var createdAt: Date
    /// Removed by a group admin or by its sender. The row stays, as "Message removed".
    var isRemoved: Bool

    init(
        id: String = UUID().uuidString,
        kind: Kind = .text,
        senderID: String,
        senderName: String,
        text: String = "",
        workout: WorkoutAttachment? = nil,
        pollOptions: [PollOption] = [],
        votes: [String: String] = [:],
        createdAt: Date = .now,
        isRemoved: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.senderID = senderID
        self.senderName = senderName
        self.text = text
        self.workout = workout
        self.pollOptions = pollOptions
        self.votes = votes
        self.createdAt = createdAt
        self.isRemoved = isRemoved
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, senderID, senderName, text, workout, pollOptions, votes, createdAt, isRemoved
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        kind = try values.decodeIfPresent(Kind.self, forKey: .kind) ?? .text
        senderID = try values.decodeIfPresent(String.self, forKey: .senderID) ?? ""
        senderName = try values.decodeIfPresent(String.self, forKey: .senderName) ?? ""
        text = try values.decodeIfPresent(String.self, forKey: .text) ?? ""
        workout = try values.decodeIfPresent(WorkoutAttachment.self, forKey: .workout)
        pollOptions = try values.decodeIfPresent([PollOption].self, forKey: .pollOptions) ?? []
        votes = try values.decodeIfPresent([String: String].self, forKey: .votes) ?? [:]
        createdAt = try values.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
        isRemoved = try values.decodeIfPresent(Bool.self, forKey: .isRemoved) ?? false
    }

    /// "Khalid joined", shown when someone enters a group's or a challenge's chat. The id is made from
    /// the person, so leaving and joining again moves the note instead of adding another.
    static func joined(_ person: ChatPerson, at date: Date) -> ChatMessage {
        ChatMessage(
            id: "joined-\(person.id)", kind: .system, senderID: person.id, senderName: person.name,
            text: String(localized: "\(person.name) joined"), createdAt: date
        )
    }

    /// One line for the inbox and the notification-style preview.
    var preview: String {
        if isRemoved { return String(localized: "Message removed") }
        switch kind {
        case .text, .system: return text
        case .workout: return String(localized: "Shared a workout: \(workout?.name ?? "")")
        case .poll: return String(localized: "Poll: \(text)")
        }
    }

    // MARK: Polls

    func voteCount(for optionID: PollOption.ID) -> Int {
        votes.values.filter { $0 == optionID }.count
    }

    var totalVotes: Int { votes.count }

    func vote(of memberID: String) -> PollOption.ID? { votes[memberID] }
}

/// A member's sign of life in a chat: when they were last there and whether they are typing.
/// Stored apart from the messages, so typing never touches the message list.
struct ChatPresence: Hashable, Sendable, Codable {
    var memberID: String
    var name: String
    var lastSeen: Date
    var typingUntil: Date?
}

/// Someone a member can start a chat with (New Chat).
struct ChatPerson: Identifiable, Hashable, Sendable {
    let id: String
    var name: String
    /// Nil for someone known only from a past chat, which doesn't record their role.
    var role: UserRole?
}

/// What a screen needs to open a chat. A route value, so every chat opens the same way, whether it
/// comes from the Messages list, a group, a challenge, a coach's client or an expert.
struct ChatTarget: Hashable, Sendable {
    var id: String
    var title: String
    var kind: ChatKind
    /// The account on the other side of a one-to-one chat that may not exist yet.
    var personID: String?

    /// The chat of a community group (Feature 11).
    static func group(id: String, name: String) -> ChatTarget {
        ChatTarget(id: "group_\(id)", title: name, kind: .group)
    }

    /// The chat of a friend challenge (Feature 10).
    static func challenge(id: String, name: String) -> ChatTarget {
        ChatTarget(id: "challenge_\(id)", title: name, kind: .challenge)
    }

    /// A chat with a person the app knows only from sample data (a client or an expert).
    /// It is saved, but nobody answers until that person has a real account.
    static func contact(id: String, name: String) -> ChatTarget {
        ChatTarget(id: "contact_\(id)", title: name, kind: .direct)
    }

    /// A chat with a client or an expert. With a real account it is the same two-person chat that
    /// New Chat starts, so the message reaches them and they can answer.
    static func person(id: String, name: String) -> ChatTarget {
        let isSample = ["expert-", "client-", "mock-"].contains { id.hasPrefix($0) }
        guard !isSample else { return contact(id: id, name: name) }
        return ChatTarget(id: "person_\(id)", title: name, kind: .direct, personID: id)
    }

    /// The same target for one member. A chat with a sample client or expert belongs to the member
    /// who opened it, so each member gets their own copy instead of sharing one thread.
    func scoped(to memberID: String) -> ChatTarget {
        if let personID {
            return ChatTarget(id: ChatLogic.directID(memberID, personID), title: title, kind: kind, personID: personID)
        }
        let prefix = "contact_"
        let own = "contact_\(memberID)_"
        guard id.hasPrefix(prefix), !id.hasPrefix(own) else { return self }
        return ChatTarget(id: own + id.dropFirst(prefix.count), title: title, kind: kind)
    }

    /// An existing conversation, as the member who is looking at it sees its name.
    init(_ conversation: ChatConversation, viewer memberID: String) {
        self.init(id: conversation.id, title: conversation.displayTitle(for: memberID), kind: conversation.kind)
    }

    init(id: String, title: String, kind: ChatKind, personID: String? = nil) {
        self.id = id
        self.title = title
        self.kind = kind
        self.personID = personID
    }
}

enum ChatError: Error, Equatable {
    case notFound
    case emptyMessage
    case messageTooLong
    case invalidPoll
    /// Only the sender or a group admin may remove a message, and only an admin may pin.
    case notAllowed
    case noPeopleChosen
    /// An admin suspended or banned this account (Feature 15).
    case suspended
}
