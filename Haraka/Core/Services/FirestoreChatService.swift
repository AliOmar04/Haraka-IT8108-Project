@preconcurrency import FirebaseFirestore
import Foundation

/// Chats stored in Firestore. Messages, typing and read status reach every phone as they happen,
/// because the screens listen to the database instead of asking for it.
///
/// Layout in the database:
/// - `chats/{chatID}`: the conversation (`ChatConversation`): its kind, title, `memberIDs`, `adminIDs`,
///   pinned text, its latest message (for the inbox row), `unread` (member id → count) and `reads`
///   (member id → when they last opened it).
/// - `chats/{chatID}/messages/{messageID}`: a message (`ChatMessage`). A poll keeps its options and
///   `votes` (member id → option id) in the message, so a vote is one small write.
/// - `chats/{chatID}/presence/{memberID}`: `name`, `lastSeen` and `typingUntil`. Kept apart from
///   the messages so typing never rewrites the message list.
/// - `reports/{id}`: a reported message, for Admin Moderation (Feature 15), next to the community reports.
///
/// Chat ids say what the chat is: `group_{groupID}` (Feature 11), `challenge_{challengeID}`
/// (Feature 10), `direct_{idA}_{idB}` for two people, `contact_{id}` for a sample client or expert,
/// and `group_{uuid}` for a group made in New Chat. Everyone who opens the same group or
/// challenge lands in the same chat.
///
/// `memberID` and `memberName` are the signed-in member's Firebase user id and name (Feature 1), read
/// each time they are needed because they change on sign-in.
final class FirestoreChatService: ChatService {

    private let database: Firestore
    private let memberIDProvider: () -> String
    private let memberNameProvider: () -> String
    private let now: () -> Date
    private let timeout: Duration

    /// - Parameters:
    ///   - memberID: the member's id, read each time it is needed.
    ///   - memberName: the member's name, read each time it is needed.
    ///   - now: the current date (injectable for tests).
    ///   - timeout: how long to wait for the database before giving up (e.g. no internet).
    init(
        database: Firestore = .firestore(),
        memberID: @escaping () -> String,
        memberName: @escaping () -> String,
        now: @escaping () -> Date = { .now },
        timeout: Duration = .seconds(10)
    ) {
        self.database = database
        self.memberIDProvider = memberID
        self.memberNameProvider = memberName
        self.now = now
        self.timeout = timeout
    }

    var memberID: String { memberIDProvider() }
    var memberName: String { memberNameProvider() }

    // MARK: Collections

    private var chatsCollection: CollectionReference { database.collection("chats") }
    private var reportsCollection: CollectionReference { database.collection("reports") }
    private var usersCollection: CollectionReference { database.collection("users") }

    private func messageCollection(_ chatID: String) -> CollectionReference {
        chatsCollection.document(chatID).collection("messages")
    }

    private func presenceCollection(_ chatID: String) -> CollectionReference {
        chatsCollection.document(chatID).collection("presence")
    }

    /// "No time" in the database: a `lastSeen` or `typingUntil` that is long past.
    private static let longAgo = Timestamp(date: Date(timeIntervalSince1970: 0))

    // MARK: ChatService: listening

    func conversations() -> AsyncStream<[ChatConversation]> {
        let query = chatsCollection.whereField("memberIDs", arrayContains: memberID)
        return AsyncStream { continuation in
            let listener = query.addSnapshotListener { snapshot, _ in
                guard let snapshot else { return }
                // A document that doesn't match the model (e.g. edited by hand) is skipped, not fatal.
                continuation.yield(snapshot.documents.compactMap { try? $0.data(as: ChatConversation.self) })
            }
            continuation.onTermination = { _ in listener.remove() }
        }
    }

    func conversation(id chatID: String) -> AsyncStream<ChatConversation> {
        let reference = chatsCollection.document(chatID)
        return AsyncStream { continuation in
            let listener = reference.addSnapshotListener { snapshot, _ in
                guard let snapshot, snapshot.exists,
                      let chat = try? snapshot.data(as: ChatConversation.self) else { return }
                continuation.yield(chat)
            }
            continuation.onTermination = { _ in listener.remove() }
        }
    }

    func messages(in chatID: String) -> AsyncStream<[ChatMessage]> {
        let query = messageCollection(chatID).order(by: "createdAt").limit(toLast: 200)
        return AsyncStream { continuation in
            let listener = query.addSnapshotListener { snapshot, _ in
                guard let snapshot else { return }
                continuation.yield(snapshot.documents.compactMap { try? $0.data(as: ChatMessage.self) })
            }
            continuation.onTermination = { _ in listener.remove() }
        }
    }

    func presence(in chatID: String) -> AsyncStream<[ChatPresence]> {
        let reference = presenceCollection(chatID)
        return AsyncStream { continuation in
            let listener = reference.addSnapshotListener { snapshot, _ in
                guard let snapshot else { return }
                continuation.yield(snapshot.documents.compactMap { try? $0.data(as: ChatPresence.self) })
            }
            continuation.onTermination = { _ in listener.remove() }
        }
    }

    // MARK: ChatService: opening and starting chats

    func open(_ target: ChatTarget) async throws -> ChatConversation {
        if let personID = target.personID {
            return try await startDirectChat(with: ChatPerson(id: personID, name: target.title))
        }
        let reference = chatsCollection.document(target.id)
        let notes = messageCollection(target.id)
        let member = memberID
        let name = memberName
        let date = now()

        return try await withDeadline(timeout) { () async throws -> ChatConversation in
            let snapshot = try await reference.getDocument()

            if snapshot.exists, var chat = try? snapshot.data(as: ChatConversation.self) {
                guard ChatLogic.mayTakePart(in: chat, viewer: member) else { throw ChatError.notAllowed }
                // Opening a group or a challenge chat for the first time joins it. If its last
                // admin has left, whoever opens it next takes over, so someone can still moderate.
                let needsAdmin = chat.adminIDs.isEmpty
                let isNew = !chat.memberIDs.contains(member)
                if chat.kind != .direct, !chat.memberIDs.contains(member) || needsAdmin {
                    var fields: [String: Any] = [
                        "memberIDs": FieldValue.arrayUnion([member]),
                        "memberNames": [member: name],
                    ]
                    if needsAdmin {
                        fields["adminIDs"] = FieldValue.arrayUnion([member])
                        chat.adminIDs = [member]
                    }
                    try await reference.setData(fields, merge: true)
                    if isNew {
                        chat.memberIDs.append(member)
                        // Being in the chat matters more than the note, so a failed note is ignored.
                        let note = ChatMessage.joined(ChatPerson(id: member, name: name), at: date)
                        try? await notes.document(note.id).setData(Firestore.Encoder().encode(note))
                    }
                    chat.memberNames[member] = name
                }
                return chat
            }

            let chat = ChatConversation(
                id: target.id, kind: target.kind, title: target.title,
                memberIDs: [member], memberNames: [member: name], adminIDs: [member], createdAt: date
            )
            // Merged, with the member added to the lists, so two phones opening a new group or
            // challenge chat at the same moment both end up in it.
            var fields = try Firestore.Encoder().encode(chat)
            // Not the empty maps and the empty latest message: merged in, they would wipe a chat
            // another phone has just made and started using.
            for key in ["unread", "reads", "lastText", "lastSenderID", "lastSenderName"] {
                fields[key] = nil
            }
            fields["memberIDs"] = FieldValue.arrayUnion([member])
            fields["adminIDs"] = FieldValue.arrayUnion([member])
            try await reference.setData(fields, merge: true)
            return chat
        }
    }

    func searchPeople(_ term: String) async throws -> [ChatPerson] {
        let member = memberID
        let users = usersCollection
        return try await withDeadline(timeout) {
            try await MemberDirectory.search(term, in: users, excluding: member)
        }
    }

    func startDirectChat(with person: ChatPerson) async throws -> ChatConversation {
        let id = ChatLogic.directID(memberID, person.id)
        let reference = chatsCollection.document(id)
        let member = memberID
        let name = memberName
        let date = now()

        return try await withDeadline(timeout) { () async throws -> ChatConversation in
            let snapshot = try await reference.getDocument()
            if snapshot.exists, let chat = try? snapshot.data(as: ChatConversation.self) {
                return chat
            }
            let chat = ChatConversation(
                id: id, kind: .direct, title: person.name,
                memberIDs: [member, person.id], memberNames: [member: name, person.id: person.name], createdAt: date
            )
            do {
                try await reference.setData(try Firestore.Encoder().encode(chat))
            } catch where error.isFirestoreRefusal {
                throw await Self.reason(for: member)
            }
            return chat
        }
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
        let fields = try Firestore.Encoder().encode(chat)
        let reference = chatsCollection.document(chat.id)

        // Queued, so a slow connection doesn't say it failed and leave a second group behind on
        // the next try.
        do {
            try await queued { try await reference.setData(fields) }
        } catch where error.isFirestoreRefusal {
            throw await Self.reason(for: memberID)
        }
        return chat
    }

    // MARK: ChatService: people in a private group

    func addPerson(_ person: ChatPerson, to chatID: String) async throws {
        try await changePeople(of: chatID, note: String(localized: "\(memberName) added \(person.name)"), [
            "memberIDs": FieldValue.arrayUnion([person.id]),
            "memberNames.\(person.id)": person.name,
        ])
    }

    func removePerson(_ person: ChatPerson, from chatID: String) async throws {
        guard person.id != memberID else { throw ChatError.notAllowed }
        try await changePeople(of: chatID, note: String(localized: "\(memberName) removed \(person.name)"), [
            "memberIDs": FieldValue.arrayRemove([person.id]),
            "adminIDs": FieldValue.arrayRemove([person.id]),
            "memberNames.\(person.id)": FieldValue.delete(),
            "unread.\(person.id)": FieldValue.delete(),
            "reads.\(person.id)": FieldValue.delete(),
        ])
    }

    /// Changes who is in a private group and leaves a note in the chat, both or neither.
    private func changePeople(of chatID: String, note text: String, _ fields: [String: Any]) async throws {
        let reference = chatsCollection.document(chatID)
        let member = memberID
        let note = ChatMessage(kind: .system, senderID: member, senderName: memberName, text: text, createdAt: now())
        let batch = database.batch()
        batch.updateData(fields, forDocument: reference)
        batch.setData(try Firestore.Encoder().encode(note), forDocument: messageCollection(chatID).document(note.id))

        try await withDeadline(timeout) {
            // Asked from the server: another admin may have changed the group.
            let snapshot = try await reference.getDocument()
            guard snapshot.exists, let chat = try? snapshot.data(as: ChatConversation.self) else {
                throw ChatError.notFound
            }
            guard ChatLogic.canManagePeople(in: chat, viewer: member) else { throw ChatError.notAllowed }
        }
        try await queued { try await batch.commit() }
    }

    // MARK: ChatService: messages

    func send(_ content: ChatContent, in chatID: String) async throws {
        let message = try content.makeMessage(senderID: memberID, senderName: memberName, now: now())
        try await post(message, in: chatID)
    }

    func vote(for optionID: PollOption.ID, on messageID: ChatMessage.ID, in chatID: String) async throws {
        let reference = messageCollection(chatID).document(messageID)
        let member = memberID
        // One map entry per member, so two people voting at once never overwrite each other.
        try await queued { try await reference.setData(["votes": [member: optionID]], merge: true) }
    }

    func markRead(_ chatID: String) async throws {
        let reference = chatsCollection.document(chatID)
        let member = memberID
        let date = now()
        try await queued {
            try await reference.setData([
                "unread": [member: 0],
                "reads": [member: Timestamp(date: date)],
            ], merge: true)
        }
    }

    func updatePresence(in chatID: String, typing: Bool) async {
        let reference = presenceCollection(chatID).document(memberID)
        let date = now()
        let fields: [String: Any] = [
            "memberID": memberID,
            "name": memberName,
            "lastSeen": Timestamp(date: date),
            "typingUntil": typing ? Timestamp(date: date.addingTimeInterval(ChatLogic.typingWindow)) : Self.longAgo,
        ]
        // A missed presence update only makes the member look offline for a moment.
        try? await queued { try await reference.setData(fields, merge: true) }
    }

    func leave(_ chatID: String) async {
        let reference = presenceCollection(chatID).document(memberID)
        let fields: [String: Any] = ["lastSeen": Self.longAgo, "typingUntil": Self.longAgo]
        try? await queued { try await reference.setData(fields, merge: true) }
    }

    func leaveMembership(of chatID: String) async {
        await leave(chatID)
        let reference = chatsCollection.document(chatID)
        let member = memberID
        // An update, so a chat that doesn't exist is left alone instead of being created.
        let fields: [String: Any] = [
            "memberIDs": FieldValue.arrayRemove([member]),
            "adminIDs": FieldValue.arrayRemove([member]),
            "memberNames.\(member)": FieldValue.delete(),
            "unread.\(member)": FieldValue.delete(),
            "reads.\(member)": FieldValue.delete(),
        ]
        try? await queued { try await reference.updateData(fields) }
    }

    func close(_ chatID: String) async {
        let reference = chatsCollection.document(chatID)
        // An update, so a chat nobody opened is not created now.
        let fields: [String: Any] = ["memberIDs": [String](), "adminIDs": [String](), "isClosed": true]
        try? await queued { try await reference.updateData(fields) }
    }

    // MARK: ChatService: moderation

    func setPinned(_ text: String?, in chatID: String) async throws {
        let chat = try await fetchChat(chatID)
        guard ChatLogic.canPin(in: chat, viewer: memberID) else { throw ChatError.notAllowed }

        let pinned = text.map(ChatLogic.trimmed).flatMap { $0.isEmpty ? nil : $0 }
        let reference = chatsCollection.document(chatID)
        let batch = database.batch()
        var pinnedValue: Any = FieldValue.delete()
        if let pinned { pinnedValue = pinned }
        batch.setData(["pinned": pinnedValue], forDocument: reference, merge: true)
        if pinned != nil {
            let note = ChatMessage(
                kind: .system, senderID: memberID, senderName: memberName,
                text: String(localized: "\(memberName) pinned a message"), createdAt: now()
            )
            batch.setData(try Firestore.Encoder().encode(note), forDocument: messageCollection(chatID).document(note.id))
        }
        try await queued { try await batch.commit() }
    }

    func remove(messageID: ChatMessage.ID, in chatID: String) async throws {
        let chat = try await fetchChat(chatID)
        let reference = messageCollection(chatID).document(messageID)
        let message = try await fetchMessage(reference)
        guard ChatLogic.canRemove(message, in: chat, viewer: memberID) else { throw ChatError.notAllowed }

        // The pinned banner and the inbox keep their own copy of the words, so they change too.
        var chatChanges: [String: Any] = [:]
        if ChatLogic.isPinned(message, in: chat) { chatChanges["pinned"] = FieldValue.delete() }
        if ChatLogic.isLatest(message, in: chat) { chatChanges["lastText"] = String(localized: "Message removed") }

        let batch = database.batch()
        batch.updateData(["isRemoved": true], forDocument: reference)
        if !chatChanges.isEmpty {
            batch.updateData(chatChanges, forDocument: chatsCollection.document(chatID))
        }
        try await queued { try await batch.commit() }
    }

    func report(messageID: ChatMessage.ID, in chatID: String, reason: String) async throws {
        let message = try await fetchMessage(messageCollection(chatID).document(messageID))
        guard ChatLogic.canReport(message, viewer: memberID) else { throw ChatError.notAllowed }

        let reference = reportsCollection.document(UUID().uuidString)
        let fields: [String: Any] = [
            "targetType": "chatMessage",
            "targetID": messageID,
            "chatID": chatID,
            "senderID": message.senderID,
            "text": message.preview,
            "reason": reason,
            "reporterID": memberID,
            "createdAt": Timestamp(date: now()),
        ]
        try await withDeadline(timeout) { try await reference.setData(fields) }
        // Admins are told straight away (Feature 15).
        await FirestoreNotificationSender().send(AppNotification(
            kind: .moderation,
            title: String(localized: "New report"),
            message: String(localized: "A member reported a chat message: \(reason)"),
            date: now()
        ), to: .admins)
    }

    // MARK: Helpers

    /// Why the database refused a write: the member is suspended, or no longer in the chat.
    private static func reason(for memberID: String) async -> ChatError {
        await FirebaseAdminService.isSanctioned(memberID) ? .suspended : .notAllowed
    }

    /// Writes a message and updates the chat's latest message and everyone's unread count together.
    private func post(_ message: ChatMessage, in chatID: String) async throws {
        // A suspended or banned member can still read, but not send. Only what the phone knows is
        // checked first, so a weak connection doesn't hold the message back; the Firestore rules
        // refuse it anyway. The server is asked before saying no, as a suspension may be over.
        if await FirebaseAdminService.isSanctioned(message.senderID, source: .cache),
           await FirebaseAdminService.isSanctioned(message.senderID) { throw ChatError.suspended }
        let chat = try await fetchChat(chatID)
        // Removed from a private group while the chat was still open.
        guard ChatLogic.mayTakePart(in: chat, viewer: message.senderID) else { throw ChatError.notAllowed }
        let chatReference = chatsCollection.document(chatID)

        // Not the sender's own count: a nudge is sent without opening the chat, so messages waiting
        // there are still unread. An open chat marks itself read.
        var unread: [String: Any] = [:]
        for other in chat.memberIDs where other != message.senderID {
            unread[other] = FieldValue.increment(Int64(1))
        }
        let chatFields: [String: Any] = [
            "lastText": message.preview,
            "lastSenderID": message.senderID,
            "lastSenderName": message.senderName,
            "lastMessageAt": Timestamp(date: message.createdAt),
            "unread": unread,
        ]

        let batch = database.batch()
        batch.setData(try Firestore.Encoder().encode(message), forDocument: messageCollection(chatID).document(message.id))
        batch.setData(chatFields, forDocument: chatReference, merge: true)
        do {
            try await queued { try await batch.commit() }
        } catch where error.isFirestoreRefusal {
            throw await Self.reason(for: message.senderID)
        }
    }

    private func fetchChat(_ chatID: String) async throws -> ChatConversation {
        let reference = chatsCollection.document(chatID)
        return try await withDeadline(timeout) { () async throws -> ChatConversation in
            // An open chat is already listened to, so its copy on the phone is current. Reading
            // that first means sending still works on a weak connection.
            let snapshot: DocumentSnapshot
            if let cached = try? await reference.getDocument(source: .cache), cached.exists {
                snapshot = cached
            } else {
                snapshot = try await reference.getDocument()
            }
            guard snapshot.exists, let chat = try? snapshot.data(as: ChatConversation.self) else {
                throw ChatError.notFound
            }
            return chat
        }
    }

    private func fetchMessage(_ reference: DocumentReference) async throws -> ChatMessage {
        try await withDeadline(timeout) { () async throws -> ChatMessage in
            let snapshot = try await reference.getDocument()
            guard snapshot.exists, let message = try? snapshot.data(as: ChatMessage.self) else {
                throw ChatError.notFound
            }
            return message
        }
    }

    /// Runs a write and waits a few seconds for the server. If there is no answer yet (a weak
    /// connection), the write counts as sent: Firestore keeps it and delivers it when the
    /// connection is back, and the open chat already shows it.
    private func queued(_ operation: @escaping () async throws -> Void) async throws {
        do {
            try await withDeadline(.seconds(3), operation)
        } catch is DeadlineError {
            return
        }
    }
}
