import Foundation
import Testing
@testable import Haraka

// Unit tests for Feature 12 · Real-time Group Chat: the inbox filters and search, previews and
// times, presence and typing, read status, who may pin, remove and report, polls, the sample chat
// service (sending, votes, unread counts, moderation) and the stores the two screens use.

@MainActor
private enum Fixture {
    static let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 12)) ?? .now
    static let member = MockSessionService.sampleUser(for: .member)

    static func service(replyDelay: Duration? = nil) -> MockChatService {
        MockChatService(now: { now }, replyDelay: replyDelay)
    }

    static var stepsBattle: ChatTarget {
        .challenge(id: SampleChallenges.stepsBattleID, name: "Steps Battle")
    }

    /// The first value a live stream gives, which is the current state.
    static func current<T: Sendable>(_ stream: AsyncStream<T>) async -> T? {
        for await value in stream { return value }
        return nil
    }

    static func conversation(_ id: String, in service: MockChatService) async -> ChatConversation? {
        await current(service.conversations())?.first { $0.id == id }
    }

    static func messages(_ id: String, in service: MockChatService) async -> [ChatMessage] {
        await current(service.messages(in: id)) ?? []
    }

    /// Waits until `condition` is true, for at most two seconds.
    static func wait(until condition: () -> Bool) async {
        for _ in 0..<100 where !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }
}

@MainActor
private func chat(
    _ id: String, kind: ChatKind = .group, title: String = "Chat", members: [String] = ["me", "ali"],
    admins: [String] = [], lastText: String = "", lastSender: String = "", lastSenderName: String = "",
    at date: Date? = nil, unread: Int = 0
) -> ChatConversation {
    ChatConversation(
        id: id, kind: kind, title: title, memberIDs: members,
        memberNames: ["me": "Naser", "ali": "Ali", "sara": "Coach Sara"], adminIDs: admins,
        lastText: lastText, lastSenderID: lastSender, lastSenderName: lastSenderName,
        lastMessageAt: date, unread: unread > 0 ? ["me": unread] : [:], createdAt: Fixture.now.addingTimeInterval(-86_400 * 30)
    )
}

// MARK: - Logic

@MainActor
struct ChatLogicTests {

    @Test func aSearchNeedsTwoLetters() {
        #expect(ChatLogic.searchTerm("") == nil)
        #expect(ChatLogic.searchTerm(" a ") == nil)
        #expect(ChatLogic.searchTerm("  Sa ") == "Sa")
    }

    @Test func nameSearchTriesTheCommonSpellings() {
        #expect(ChatLogic.nameVariants(of: "sara") == ["sara", "Sara"])
        #expect(ChatLogic.nameVariants(of: "Sara") == ["Sara", "sara"])
        #expect(ChatLogic.nameVariants(of: "sara m") == ["sara m", "Sara M", "Sara m"])
        #expect(ChatLogic.nameVariants(of: "") == [])
    }

    @Test func recentPeopleAreTheOneToOneChatsNewestFirst() {
        let older = chat("direct_ali_me", kind: .direct, members: ["me", "ali"], at: Fixture.now.addingTimeInterval(-3_600))
        let newer = chat("direct_me_sara", kind: .direct, members: ["me", "sara"], at: Fixture.now)
        let group = chat("g", kind: .group, members: ["me", "ali", "sara"], at: Fixture.now)
        let sampleContact = chat("contact_me_expert", kind: .direct, members: ["me"], at: Fixture.now)

        let people = ChatLogic.recentPeople(from: [older, group, sampleContact, newer], viewer: "me")

        #expect(people.map(\.id) == ["sara", "ali"])
        #expect(people.map(\.name) == ["Coach Sara", "Ali"])
    }

    @Test func recentPeopleStopAtTheLimit() {
        let chats = (0..<10).map { index in
            chat("direct_\(index)", kind: .direct, members: ["me", "p\(index)"], at: Fixture.now.addingTimeInterval(Double(-index)))
        }
        #expect(ChatLogic.recentPeople(from: chats, viewer: "me").count == ChatLogic.maxRecentPeople)
    }

    @Test func filtersShowTheRightChats() {
        let group = chat("g", kind: .group)
        let challenge = chat("c", kind: .challenge)
        let live = chat("l", kind: .live)
        let friend = chat("f", kind: .direct, members: ["me", "ali"])
        let coach = chat("s", kind: .direct, members: ["me", "sara"])
        let stranger = chat("x", kind: .direct, members: ["me", "omar"])
        // A friend in a group chat doesn't make it a chat with a friend.
        let withFriend = chat("gf", kind: .group, members: ["me", "ali", "sara"])
        let all = [group, challenge, live, friend, coach, stranger, withFriend]

        func ids(_ filter: ChatFilter) -> [String] {
            all.filter {
                ChatLogic.matches($0, filter: filter, memberID: "me", friendIDs: ["ali"], coachIDs: ["sara"])
            }.map(\.id)
        }
        #expect(ids(.all) == ["g", "c", "l", "f", "s", "x", "gf"])
        #expect(ids(.friends) == ["f"])
        #expect(ids(.groups) == ["g", "c", "l", "gf"])
        #expect(ids(.coaches) == ["s"])
        #expect(ids(.direct) == ["f", "s", "x"])
    }

    @Test func aGroupIsShownByItsInitials() {
        func initials(_ name: String) -> String {
            ChatLogic.initials(of: name).replacingOccurrences(of: "\u{200C}", with: "")
        }
        #expect(initials("Manama Strength Club") == "MS")
        #expect(initials("  runners ") == "R")
        #expect(initials("شباب البمب") == "شا")
        #expect(initials("🔥🔥") == "")
    }

    @Test func eachRoleGetsTheFiltersItCanUse() {
        #expect(ChatFilter.options(for: .member) == [.all, .friends, .groups, .coaches])
        #expect(ChatFilter.options(for: .coach) == [.all, .direct, .groups])
        #expect(ChatFilter.options(for: .advisor) == [.all, .direct, .groups])
    }

    @Test func inboxIsNewestFirstAndSearchedByNameAndLastMessage() {
        let old = chat("old", title: "Runners", lastText: "See you Saturday", at: Fixture.now.addingTimeInterval(-3_600))
        let new = chat("new", title: "Steps Battle", lastText: "Pass you soon", at: Fixture.now)
        let empty = chat("empty", title: "Quiet")

        let inbox = ChatLogic.inbox([old, empty, new], filter: .all, search: "", memberID: "me")
        #expect(inbox.map(\.id) == ["new", "old", "empty"])

        #expect(ChatLogic.inbox([old, new], filter: .all, search: "steps", memberID: "me").map(\.id) == ["new"])
        #expect(ChatLogic.inbox([old, new], filter: .all, search: "saturday", memberID: "me").map(\.id) == ["old"])
        #expect(ChatLogic.inbox([old, new], filter: .all, search: "  ", memberID: "me").count == 2)
        #expect(ChatLogic.inbox([old, new], filter: .all, search: "zzz", memberID: "me").isEmpty)
    }

    @Test func directChatIsNamedAfterTheOtherPerson() {
        let direct = chat("d", kind: .direct, title: "Old title", members: ["me", "sara"])
        #expect(direct.displayTitle(for: "me") == "Coach Sara")
        #expect(direct.displayTitle(for: "sara") == "Naser")
        // A sample contact has no other member, so the title stays.
        #expect(chat("c", kind: .direct, title: "Dr. Maryam", members: ["me"]).displayTitle(for: "me") == "Dr. Maryam")
        #expect(chat("g", kind: .group, title: "Runners").displayTitle(for: "me") == "Runners")
    }

    @Test func previewNamesTheSenderInGroupsOnly() {
        let group = chat("g", lastText: "Who is coming?", lastSender: "ali", lastSenderName: "Ali")
        #expect(ChatLogic.preview(of: group, memberID: "me") == "Ali: Who is coming?")

        let direct = chat("d", kind: .direct, lastText: "Great form", lastSender: "sara", lastSenderName: "Coach Sara")
        #expect(ChatLogic.preview(of: direct, memberID: "me") == "Great form")

        let own = chat("o", lastText: "I'm in", lastSender: "me", lastSenderName: "Naser")
        #expect(ChatLogic.preview(of: own, memberID: "me") == "You: I'm in")

        #expect(!ChatLogic.preview(of: chat("e"), memberID: "me").isEmpty)
    }

    @Test func timeLabelsAreRelativeToToday() {
        let calendar = Calendar.current
        let now = Fixture.now
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        let longAgo = calendar.date(byAdding: .day, value: -30, to: now) ?? now

        #expect(ChatLogic.timeLabel(for: now.addingTimeInterval(-600), now: now) == now.addingTimeInterval(-600).formatted(date: .omitted, time: .shortened))
        #expect(ChatLogic.timeLabel(for: yesterday, now: now) == String(localized: "Yesterday"))
        #expect(ChatLogic.timeLabel(for: longAgo, now: now) == longAgo.formatted(.dateTime.day().month(.abbreviated)))
    }

    @Test func unreadTotalAddsTheMembersUnreadCounts() {
        let chats = [chat("a", unread: 3), chat("b", unread: 12), chat("c")]
        #expect(ChatLogic.totalUnread(chats, memberID: "me") == 15)
        #expect(ChatLogic.totalUnread(chats, memberID: "someone-else") == 0)
    }

    @Test func slugAndDirectID() {
        #expect(ChatLogic.slug("Steps Battle!") == "steps-battle")
        #expect(ChatLogic.slug("???") == "chat")
        #expect(ChatLogic.directID("b", "a") == ChatLogic.directID("a", "b"))
        #expect(ChatLogic.directID("a", "b") == "direct_a_b")
    }

    // MARK: Presence

    @Test func onlineAndTypingFadeOut() {
        let now = Fixture.now
        let here = ChatPresence(memberID: "ali", name: "Ali", lastSeen: now.addingTimeInterval(-10), typingUntil: now.addingTimeInterval(3))
        let stale = ChatPresence(memberID: "omar", name: "Omar", lastSeen: now.addingTimeInterval(-120), typingUntil: now.addingTimeInterval(3))
        let stopped = ChatPresence(memberID: "noor", name: "Noor", lastSeen: now, typingUntil: now.addingTimeInterval(-1))
        let me = ChatPresence(memberID: "me", name: "Naser", lastSeen: now, typingUntil: now.addingTimeInterval(3))

        #expect(ChatLogic.isOnline(here, now: now))
        #expect(!ChatLogic.isOnline(stale, now: now))
        #expect(ChatLogic.onlineCount([here, stale, stopped, me], now: now) == 3)

        // Only an online member who is still typing, and never the viewer.
        #expect(ChatLogic.typingNames([here, stale, stopped, me], viewer: "me", now: now) == ["Ali"])
        // Their typing has run out three seconds later.
        #expect(ChatLogic.typingNames([here], viewer: "me", now: now.addingTimeInterval(4)).isEmpty)
    }

    @Test func typingTextCountsPeople() {
        #expect(ChatLogic.typingText([]) == nil)
        #expect(ChatLogic.typingText(["Ali"])?.contains("Ali") == true)
        #expect(ChatLogic.typingText(["Ali", "Sara"])?.contains("Ali") == true)
        #expect(ChatLogic.typingText(["Ali", "Sara", "Omar"])?.contains("3") == true)
    }

    // MARK: Read status

    @Test func aMessageIsSeenWhenSomeoneElseOpenedTheChatAfterIt() {
        var conversation = chat("g")
        let message = ChatMessage(senderID: "me", senderName: "Naser", text: "Hi", createdAt: Fixture.now)

        #expect(!ChatLogic.isSeen(message, in: conversation, viewer: "me"))

        // The member's own read time doesn't count.
        conversation.reads["me"] = Fixture.now.addingTimeInterval(60)
        #expect(!ChatLogic.isSeen(message, in: conversation, viewer: "me"))

        conversation.reads["ali"] = Fixture.now.addingTimeInterval(-60)
        #expect(!ChatLogic.isSeen(message, in: conversation, viewer: "me"))

        conversation.reads["ali"] = Fixture.now.addingTimeInterval(1)
        #expect(ChatLogic.isSeen(message, in: conversation, viewer: "me"))
    }

    @Test func onlyTheLastOwnMessageCanShowSeen() {
        let first = ChatMessage(id: "1", senderID: "me", senderName: "N", text: "a", createdAt: Fixture.now)
        let theirs = ChatMessage(id: "2", senderID: "ali", senderName: "A", text: "b", createdAt: Fixture.now)
        let second = ChatMessage(id: "3", senderID: "me", senderName: "N", text: "c", createdAt: Fixture.now)
        let note = ChatMessage(id: "4", kind: .system, senderID: "me", senderName: "N", text: "pinned", createdAt: Fixture.now)

        #expect(ChatLogic.lastOwnMessageID(in: [first, theirs, second, note], viewer: "me") == "3")
        #expect(ChatLogic.lastOwnMessageID(in: [theirs], viewer: "me") == nil)
    }

    // MARK: Permissions

    @Test func whoMayPinRemoveAndReport() {
        let group = chat("g", admins: ["me"])
        let direct = chat("d", kind: .direct, admins: ["me"])
        let mine = ChatMessage(senderID: "me", senderName: "N", text: "a")
        let theirs = ChatMessage(senderID: "ali", senderName: "A", text: "b")
        let note = ChatMessage(kind: .system, senderID: "ali", senderName: "A", text: "n")

        // An admin pins in a group, never in a direct chat, and a non-admin never pins.
        #expect(ChatLogic.canPin(in: group, viewer: "me"))
        #expect(!ChatLogic.canPin(in: direct, viewer: "me"))
        #expect(!ChatLogic.canPin(in: group, viewer: "ali"))

        // The sender and an admin remove; others and system notes can't be removed.
        #expect(ChatLogic.canRemove(mine, in: group, viewer: "me"))
        #expect(ChatLogic.canRemove(theirs, in: group, viewer: "me"))
        #expect(!ChatLogic.canRemove(mine, in: group, viewer: "ali"))
        #expect(ChatLogic.canRemove(theirs, in: group, viewer: "ali"))
        #expect(!ChatLogic.canRemove(note, in: group, viewer: "me"))

        // Members report other people's messages only.
        #expect(ChatLogic.canReport(theirs, viewer: "me"))
        #expect(!ChatLogic.canReport(mine, viewer: "me"))
        #expect(!ChatLogic.canReport(note, viewer: "me"))
    }

    @Test func aRemovedMessageCantBeRemovedOrReportedAgain() {
        let group = chat("g", admins: ["me"])
        var theirs = ChatMessage(senderID: "ali", senderName: "A", text: "b")
        theirs.isRemoved = true

        #expect(!ChatLogic.canRemove(theirs, in: group, viewer: "me"))
        #expect(!ChatLogic.canReport(theirs, viewer: "me"))
        #expect(theirs.preview == String(localized: "Message removed"))
    }

    // MARK: Polls

    @Test func aPollNeedsAQuestionAndTwoToFourDifferentAnswers() {
        #expect(ChatLogic.pollOptions(question: "Time?", answers: ["6 AM", "7 PM"])?.map(\.text) == ["6 AM", "7 PM"])
        #expect(ChatLogic.pollOptions(question: "Time?", answers: ["6 AM", "", "7 PM", "  "])?.count == 2)
        #expect(ChatLogic.pollOptions(question: "Time?", answers: ["a", "b", "c", "d"])?.count == 4)

        #expect(ChatLogic.pollOptions(question: "", answers: ["a", "b"]) == nil)
        #expect(ChatLogic.pollOptions(question: "  ", answers: ["a", "b"]) == nil)
        #expect(ChatLogic.pollOptions(question: "Time?", answers: ["a"]) == nil)
        #expect(ChatLogic.pollOptions(question: "Time?", answers: ["a", ""]) == nil)
        #expect(ChatLogic.pollOptions(question: "Time?", answers: ["a", "b", "c", "d", "e"]) == nil)
        // The same answer twice, whatever its case.
        #expect(ChatLogic.pollOptions(question: "Time?", answers: ["Yes", "yes"]) == nil)
        #expect(ChatLogic.pollOptions(question: String(repeating: "a", count: 121), answers: ["a", "b"]) == nil)
        #expect(ChatLogic.pollOptions(question: "Time?", answers: [String(repeating: "a", count: 41), "b"]) == nil)
    }

    @Test func pollResultsCountOneVotePerMember() {
        let options = [PollOption(id: "option0", text: "6 AM"), PollOption(id: "option1", text: "7 PM")]
        let poll = ChatMessage(
            kind: .poll, senderID: "ali", senderName: "Ali", text: "Time?", pollOptions: options,
            votes: ["a": "option0", "b": "option0", "c": "option0", "d": "option1"]
        )

        #expect(poll.totalVotes == 4)
        #expect(poll.voteCount(for: "option0") == 3)
        #expect(poll.voteCount(for: "option1") == 1)
        #expect(poll.vote(of: "d") == "option1")
        #expect(poll.vote(of: "nobody") == nil)
        #expect(ChatLogic.share(of: "option0", in: poll) == 0.75)

        let empty = ChatMessage(kind: .poll, senderID: "ali", senderName: "Ali", text: "Time?", pollOptions: options)
        #expect(ChatLogic.share(of: "option0", in: empty) == 0)
    }

    // MARK: Sending rules

    @Test func textIsTrimmedAndMustHaveSomethingInIt() throws {
        let message = try ChatContent.text("  Hello  \n").makeMessage(senderID: "me", senderName: "N", now: Fixture.now)
        #expect(message.text == "Hello")
        #expect(message.kind == .text)

        #expect(throws: ChatError.emptyMessage) {
            try ChatContent.text(" \n ").makeMessage(senderID: "me", senderName: "N", now: Fixture.now)
        }
        #expect(throws: ChatError.messageTooLong) {
            try ChatContent.text(String(repeating: "a", count: 1_001)).makeMessage(senderID: "me", senderName: "N", now: Fixture.now)
        }
        #expect(throws: Never.self) {
            try ChatContent.text(String(repeating: "a", count: 1_000)).makeMessage(senderID: "me", senderName: "N", now: Fixture.now)
        }
    }

    @Test func aPollMessageKeepsItsOptionsAndAnInvalidOneIsRefused() throws {
        let poll = try ChatContent.poll(question: " Time? ", answers: ["6 AM", "7 PM"])
            .makeMessage(senderID: "me", senderName: "N", now: Fixture.now)
        #expect(poll.kind == .poll)
        #expect(poll.text == "Time?")
        #expect(poll.pollOptions.map(\.id) == ["option0", "option1"])
        #expect(poll.votes.isEmpty)

        #expect(throws: ChatError.invalidPoll) {
            try ChatContent.poll(question: "Time?", answers: ["only one"]).makeMessage(senderID: "me", senderName: "N", now: Fixture.now)
        }
    }

    // MARK: Stored form

    @Test func conversationsAndMessagesSurviveEncodingAndOldDocumentsStillLoad() throws {
        let original = chat("g", title: "Runners", admins: ["me"], lastText: "Hi", lastSender: "ali", lastSenderName: "Ali", at: Fixture.now, unread: 2)
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(ChatConversation.self, from: data)
        #expect(decoded.id == "g")
        #expect(decoded.adminIDs == ["me"])
        #expect(decoded.unread == ["me": 2])

        // A document with only an id (made before some fields existed) gets sensible defaults.
        let minimal = try JSONDecoder().decode(ChatConversation.self, from: Data(#"{"id":"x"}"#.utf8))
        #expect(minimal.kind == .group)
        #expect(minimal.memberIDs.isEmpty)
        #expect(minimal.unread.isEmpty)
        #expect(minimal.pinned == nil)

        let message = ChatMessage(
            kind: .workout, senderID: "me", senderName: "N",
            workout: WorkoutAttachment(name: "Upper Body A", kind: .strength, minutes: 42, calories: 312)
        )
        let decodedMessage = try JSONDecoder().decode(ChatMessage.self, from: try JSONEncoder().encode(message))
        #expect(decodedMessage.workout?.name == "Upper Body A")
        #expect(decodedMessage.isRemoved == false)

        let bareMessage = try JSONDecoder().decode(ChatMessage.self, from: Data(#"{"id":"m"}"#.utf8))
        #expect(bareMessage.kind == .text)
        #expect(bareMessage.votes.isEmpty)
    }

    @Test func chatTargetsHaveStableIDs() {
        #expect(ChatTarget.group(id: "morning-runners", name: "Runners").id == "group_morning-runners")
        #expect(ChatTarget.challenge(id: "weekly", name: "Steps").id == "challenge_weekly")
        #expect(ChatTarget.contact(id: "expert1", name: "Sara").id == "contact_expert1")
        #expect(ChatTarget.contact(id: "expert1", name: "Sara").kind == .direct)

        let direct = chat("d", kind: .direct, members: ["me", "sara"])
        #expect(ChatTarget(direct, viewer: "me").title == "Coach Sara")
    }

    @Test func aChatWithARealExpertIsTheSameChatForBothPeople() async throws {
        let fromMember = ChatTarget.person(id: "coachUID", name: "Reem").scoped(to: "memberUID")
        let fromCoach = ChatTarget.person(id: "memberUID", name: "Sara").scoped(to: "coachUID")
        #expect(fromMember.id == fromCoach.id)
        #expect(fromMember.id == ChatLogic.directID("memberUID", "coachUID"))
        #expect(fromMember.scoped(to: "memberUID") == fromMember)

        // Opening it puts both people in the chat, so the message reaches the other one.
        let service = MockChatService()
        let target = ChatTarget.person(id: "coachUID", name: "Reem").scoped(to: service.memberID)
        let chat = try await service.open(target)
        #expect(chat.id == target.id)
        #expect(Set(chat.memberIDs) == [service.memberID, "coachUID"])

        // Sample people have no account, so nothing changes for them.
        #expect(ChatTarget.person(id: "expert-lina", name: "Lina A.") == .contact(id: "expert-lina", name: "Lina A."))
        #expect(ChatTarget.person(id: "client-omar", name: "Omar B.") == .contact(id: "client-omar", name: "Omar B."))
    }

    @Test func aChatWithASampleContactBelongsToTheMemberWhoOpenedIt() {
        let contact = ChatTarget.contact(id: "expert1", name: "Dr. Layla")
        let mine = contact.scoped(to: "me")
        let theirs = contact.scoped(to: "ali")

        #expect(mine.id == "contact_me_expert1")
        #expect(theirs.id == "contact_ali_expert1")
        #expect(mine.id != theirs.id)
        // Scoping again changes nothing.
        #expect(mine.scoped(to: "me") == mine)
        // Groups and challenges are shared, so they keep their ids.
        let group = ChatTarget.group(id: "runners", name: "Runners")
        #expect(group.scoped(to: "me") == group)
    }
}

// MARK: - Sample service

@MainActor
struct MockChatServiceTests {

    @Test func leavingAGroupTakesTheMemberOutOfItsChat() async throws {
        let service = Fixture.service()
        let runners = ChatTarget.group(id: SampleCommunity.morningRunnersID, name: "Bahrain Morning Runners").id
        let before = try #require(await Fixture.current(service.conversations()))
        #expect(before.contains { $0.id == runners })

        await service.leaveMembership(of: runners)

        let after = try #require(await Fixture.current(service.conversations()))
        #expect(!after.contains { $0.id == runners })
        #expect(after.count == before.count - 1)
    }

    @Test func openingAChatAgainAfterLeavingJoinsItAgain() async throws {
        let service = Fixture.service()
        let runners = ChatTarget.group(id: SampleCommunity.morningRunnersID, name: "Bahrain Morning Runners")
        await service.leaveMembership(of: runners.id)

        let chat = try await service.open(runners)

        #expect(chat.memberIDs.contains(service.memberID))
        // They come back as an ordinary member, not as the admin they never were.
        #expect(!chat.isAdmin(service.memberID))
    }

    @Test func joiningAChatLeavesOneNoteEvenAfterRejoining() async throws {
        let service = Fixture.service()
        let runners = ChatTarget.group(id: SampleCommunity.morningRunnersID, name: "Bahrain Morning Runners")

        for _ in 0..<2 {
            await service.leaveMembership(of: runners.id)
            _ = try await service.open(runners)
            // Opening it again as a member adds nothing.
            _ = try await service.open(runners)
        }

        let notes = await Fixture.messages(runners.id, in: service).filter { $0.kind == .system }
        #expect(notes.map(\.text) == ["\(service.memberName) joined"])
    }

    @Test func leavingAChatKeepsEveryoneElse() async throws {
        let service = Fixture.service()
        let runners = ChatTarget.group(id: SampleCommunity.morningRunnersID, name: "Bahrain Morning Runners").id
        let others = try #require(await Fixture.current(service.conversation(id: runners))).memberIDs.filter { $0 != service.memberID }

        await service.leaveMembership(of: runners)

        let chat = try #require(await Fixture.current(service.conversation(id: runners)))
        #expect(chat.memberIDs == others)
        #expect(chat.memberNames[service.memberID] == nil)
    }

    @Test func theInboxStartsWithTheSampleChats() async throws {
        let service = Fixture.service()
        let chats = try #require(await Fixture.current(service.conversations()))

        #expect(chats.count == 6)
        let steps = try #require(chats.first { $0.id == Fixture.stepsBattle.id })
        #expect(steps.unreadCount(for: service.memberID) == 3)
        #expect(steps.pinned != nil)
        #expect(steps.kind == .challenge)
        #expect(chats.contains { $0.kind == .direct })
    }

    @Test func sendingAddsTheMessageAndMovesTheUnreadCounts() async throws {
        let service = Fixture.service()
        let id = Fixture.stepsBattle.id
        let before = await Fixture.messages(id, in: service).count

        try await service.send(.text("  On my way  "), in: id)

        let messages = await Fixture.messages(id, in: service)
        #expect(messages.count == before + 1)
        #expect(messages.last?.text == "On my way")
        #expect(messages.last?.senderID == service.memberID)

        let steps = try #require(await Fixture.conversation(id, in: service))
        #expect(steps.lastText == "On my way")
        #expect(steps.lastSenderID == service.memberID)
        // The sender has read their own message; everyone else has one more to read.
        #expect(steps.unreadCount(for: service.memberID) == 0)
        #expect(steps.unreadCount(for: SampleChat.ali.id) == 1)
    }

    @Test func anEmptyMessageOrAnUnknownChatIsRefused() async {
        let service = Fixture.service()
        await #expect(throws: ChatError.emptyMessage) { try await service.send(.text("   "), in: Fixture.stepsBattle.id) }
        await #expect(throws: ChatError.notFound) { try await service.send(.text("Hi"), in: "no-such-chat") }
    }

    @Test func aStreamGivesNewMessagesAsTheyArrive() async throws {
        let service = Fixture.service()
        let id = Fixture.stepsBattle.id
        var received: [[ChatMessage]] = []

        // The first value is what is there now; sending produces another.
        let stream = service.messages(in: id)
        try await service.send(.text("Live one"), in: id)
        for await list in stream {
            received.append(list)
            if received.count == 2 { break }
        }

        #expect(received.count == 2)
        #expect(received.last?.last?.text == "Live one")
    }

    @Test func aMemberCanVoteAndChangeTheirVote() async throws {
        let service = Fixture.service()
        let id = Fixture.stepsBattle.id

        try await service.vote(for: "option1", on: "steps-poll", in: id)
        var poll = try #require(await Fixture.messages(id, in: service).first { $0.id == "steps-poll" })
        #expect(poll.vote(of: service.memberID) == "option1")
        #expect(poll.voteCount(for: "option1") == 3)
        #expect(poll.totalVotes == 7)

        // Voting again moves the vote; it doesn't add one.
        try await service.vote(for: "option0", on: "steps-poll", in: id)
        poll = try #require(await Fixture.messages(id, in: service).first { $0.id == "steps-poll" })
        #expect(poll.vote(of: service.memberID) == "option0")
        #expect(poll.voteCount(for: "option0") == 5)
        #expect(poll.voteCount(for: "option1") == 2)
        #expect(poll.totalVotes == 7)
    }

    @Test func votingNeedsARealPollAndARealOption() async {
        let service = Fixture.service()
        let id = Fixture.stepsBattle.id
        await #expect(throws: ChatError.invalidPoll) { try await service.vote(for: "option9", on: "steps-poll", in: id) }
        // A text message is not a poll.
        await #expect(throws: ChatError.notFound) { try await service.vote(for: "option0", on: "steps-1", in: id) }
        await #expect(throws: ChatError.notFound) { try await service.vote(for: "option0", on: "nope", in: id) }
    }

    @Test func aMemberCanSendAPollAndAWorkout() async throws {
        let service = Fixture.service()
        let id = Fixture.stepsBattle.id

        try await service.send(.poll(question: "Where?", answers: ["Park", "Beach"]), in: id)
        try await service.send(.workout(WorkoutAttachment(name: "Upper Body A", kind: .strength, minutes: 42, calories: 312)), in: id)

        let messages = await Fixture.messages(id, in: service)
        #expect(messages.suffix(2).map(\.kind) == [.poll, .workout])
        let steps = try #require(await Fixture.conversation(id, in: service))
        #expect(steps.lastText.contains("Upper Body A"))
    }

    @Test func openingTheChatMarksItReadAndRecordsWhen() async throws {
        let service = Fixture.service()
        let id = Fixture.stepsBattle.id

        try await service.markRead(id)

        let steps = try #require(await Fixture.conversation(id, in: service))
        #expect(steps.unreadCount(for: service.memberID) == 0)
        #expect(steps.reads[service.memberID] == Fixture.now)
    }

    @Test func openingAChatTheFirstTimeMakesItAndOpeningItAgainAddsNoOne() async throws {
        let service = Fixture.service()

        // A new group chat starts with the member as its admin.
        let created = try await service.open(.group(id: "new-group", name: "New Group"))
        #expect(created.memberIDs == [service.memberID])
        #expect(created.isAdmin(service.memberID))

        // Opening a chat the member is already in keeps one copy of them.
        let sample = try await service.open(Fixture.stepsBattle)
        #expect(sample.memberIDs.filter { $0 == service.memberID }.count == 1)

        // Opening a chat twice doesn't add the member twice.
        let again = try await service.open(.group(id: "new-group", name: "New Group"))
        #expect(again.memberIDs.count == 1)

        // The new chat shows up in the inbox.
        #expect(await Fixture.conversation("group_new-group", in: service) != nil)
    }

    @Test func aDirectChatIsMadeOnceForTwoPeople() async throws {
        let service = Fixture.service()
        let first = try await service.startDirectChat(with: SampleChat.khalid)
        let second = try await service.startDirectChat(with: SampleChat.khalid)

        #expect(first.id == second.id)
        #expect(first.id == ChatLogic.directID(service.memberID, SampleChat.khalid.id))
        #expect(first.kind == .direct)
        #expect(first.displayTitle(for: service.memberID) == "Khalid")
        #expect(first.adminIDs.isEmpty)

        let chats = try #require(await Fixture.current(service.conversations()))
        #expect(chats.filter { $0.id == first.id }.count == 1)
    }

    @Test func aGroupNeedsANameAndPeopleAndTheCreatorIsItsAdmin() async throws {
        let service = Fixture.service()
        let group = try await service.startGroupChat(title: "  Friday Run  ", with: [SampleChat.ali, SampleChat.ahmed])

        #expect(group.title == "Friday Run")
        #expect(group.kind == .group)
        #expect(Set(group.memberIDs) == [service.memberID, SampleChat.ali.id, SampleChat.ahmed.id])
        #expect(group.isAdmin(service.memberID))
        #expect(!group.isAdmin(SampleChat.ali.id))

        await #expect(throws: ChatError.noPeopleChosen) { try await service.startGroupChat(title: "Empty", with: []) }
        await #expect(throws: ChatError.emptyMessage) { try await service.startGroupChat(title: "  ", with: [SampleChat.ali]) }
    }

    @Test func searchingFindsPeopleByNameAndNeverTheMember() async throws {
        let service = Fixture.service()

        let coach = try await service.searchPeople("coach")
        #expect(coach.map(\.name) == ["Coach Sara M."])
        #expect(coach.first?.role == .coach)
        #expect(try await service.searchPeople("DR.").first?.role == .advisor)
        // A search matches the start of a name, so a word in the middle doesn't match.
        #expect(try await service.searchPeople("Sara").isEmpty)
        #expect(try await service.searchPeople("zzz").isEmpty)
        #expect(try await service.searchPeople("   ").isEmpty)
        // The member (Naser in sample data) is never offered to themselves.
        #expect(try await service.searchPeople(Fixture.member.name).isEmpty)
    }

    // MARK: Moderation

    @Test func anAdminPinsAndUnpinsAndEveryoneSeesTheNote() async throws {
        let service = Fixture.service()
        let id = Fixture.stepsBattle.id

        try await service.setPinned("  Meet at 7  ", in: id)
        var steps = try #require(await Fixture.conversation(id, in: service))
        #expect(steps.pinned == "Meet at 7")
        let note = try #require(await Fixture.messages(id, in: service).last)
        #expect(note.kind == .system)
        // A note about the pin doesn't become the chat's latest message.
        #expect(steps.lastText != note.text)

        try await service.setPinned(nil, in: id)
        steps = try #require(await Fixture.conversation(id, in: service))
        #expect(steps.pinned == nil)
    }

    @Test func aMemberWhoIsNotAnAdminCantPin() async throws {
        let service = Fixture.service()
        let runners = ChatTarget.group(id: SampleCommunity.morningRunnersID, name: "Bahrain Morning Runners").id
        await #expect(throws: ChatError.notAllowed) { try await service.setPinned("Hello", in: runners) }

        let direct = ChatLogic.directID(service.memberID, SampleChat.coachSara.id)
        await #expect(throws: ChatError.notAllowed) { try await service.setPinned("Hello", in: direct) }
    }

    @Test func theSenderOrAnAdminRemovesAMessage() async throws {
        let service = Fixture.service()
        let id = Fixture.stepsBattle.id

        // The member is the admin of Steps Battle, so they can remove Khalid's message.
        try await service.remove(messageID: "steps-1", in: id)
        let removed = try #require(await Fixture.messages(id, in: service).first { $0.id == "steps-1" })
        #expect(removed.isRemoved)
        #expect(removed.preview == String(localized: "Message removed"))

        // Removing it again isn't allowed.
        await #expect(throws: ChatError.notAllowed) { try await service.remove(messageID: "steps-1", in: id) }
    }

    @Test func removingTheLatestPinnedMessageTakesItsWordsOffTheChat() async throws {
        let service = Fixture.service()
        let id = Fixture.stepsBattle.id
        try await service.send(.text("Meet at 7"), in: id)
        try await service.setPinned("Meet at 7", in: id)
        let sent = try #require(await Fixture.messages(id, in: service).first { $0.text == "Meet at 7" })

        try await service.remove(messageID: sent.id, in: id)

        let chat = try #require(await Fixture.conversation(id, in: service))
        #expect(chat.pinned == nil)
        #expect(chat.lastText == String(localized: "Message removed"))
    }

    @Test func removingAnOlderMessageLeavesTheInboxAndThePinAlone() async throws {
        let service = Fixture.service()
        let id = Fixture.stepsBattle.id
        try await service.setPinned("Meet at 7", in: id)
        try await service.send(.text("Newest"), in: id)

        try await service.remove(messageID: "steps-1", in: id)

        let chat = try #require(await Fixture.conversation(id, in: service))
        #expect(chat.pinned == "Meet at 7")
        #expect(chat.lastText == "Newest")
    }

    @Test func aGroupWhoseAdminLeftGetsTheNextMemberAsAdmin() async throws {
        let service = Fixture.service()
        await service.leaveMembership(of: Fixture.stepsBattle.id)

        let chat = try await service.open(Fixture.stepsBattle)

        #expect(chat.isAdmin(service.memberID))
    }

    @Test func aMemberCantRemoveAnotherMembersMessageInAChatTheyDontAdminister() async throws {
        let service = Fixture.service()
        let runners = ChatTarget.group(id: SampleCommunity.morningRunnersID, name: "Bahrain Morning Runners").id
        await #expect(throws: ChatError.notAllowed) { try await service.remove(messageID: "runners-1", in: runners) }
        await #expect(throws: ChatError.notFound) { try await service.remove(messageID: "missing", in: runners) }
    }

    @Test func reportingKeepsTheReasonAndRefusesYourOwnMessage() async throws {
        let service = Fixture.service()
        let id = Fixture.stepsBattle.id

        try await service.report(messageID: "steps-1", in: id, reason: "Spam")
        #expect(service.reports == [ChatReport(chatID: id, messageID: "steps-1", reason: "Spam")])

        await #expect(throws: ChatError.notAllowed) { try await service.report(messageID: "steps-2", in: id, reason: "Spam") }
        await #expect(throws: ChatError.notFound) { try await service.report(messageID: "missing", in: id, reason: "Spam") }
    }

    // MARK: Presence

    @Test func presenceShowsTypingAndGoneWhenTheMemberLeaves() async throws {
        let service = Fixture.service()
        let id = Fixture.stepsBattle.id

        await service.updatePresence(in: id, typing: true)
        var presence = try #require(await Fixture.current(service.presence(in: id)))
        let me = try #require(presence.first { $0.memberID == service.memberID })
        #expect(ChatLogic.isTyping(me, now: Fixture.now))

        await service.updatePresence(in: id, typing: false)
        presence = try #require(await Fixture.current(service.presence(in: id)))
        #expect(presence.first { $0.memberID == service.memberID }.map { ChatLogic.isTyping($0, now: Fixture.now) } == false)

        await service.leave(id)
        presence = try #require(await Fixture.current(service.presence(in: id)))
        #expect(presence.isEmpty)
    }

    @Test func theOtherPersonAnswersAfterAShortTypingMoment() async throws {
        let service = Fixture.service(replyDelay: .milliseconds(30))
        let id = Fixture.stepsBattle.id
        let before = await Fixture.messages(id, in: service).count

        try await service.send(.text("Anyone there?"), in: id)
        // The other person types for a moment and then answers.
        var messages = await Fixture.messages(id, in: service)
        for _ in 0..<100 where messages.count < before + 2 {
            try? await Task.sleep(for: .milliseconds(20))
            messages = await Fixture.messages(id, in: service)
        }

        #expect(messages.count == before + 2)
        #expect(messages.last?.senderID != service.memberID)
    }
}

// MARK: - Stores

@MainActor
struct ChatStoreTests {

    /// Runs the inbox listener until the first conversations arrive, then stops it.
    private func loadedInbox(_ store: ChatStore) async {
        let listening = Task { await store.watchInbox() }
        await Fixture.wait(until: { store.hasLoaded })
        listening.cancel()
    }

    @Test func theInboxFiltersAndSearches() async {
        let store = ChatStore(service: Fixture.service())
        await loadedInbox(store)

        #expect(store.visibleConversations().count == 6)
        #expect(store.unreadTotal == 15)

        store.filter = .coaches
        #expect(store.visibleConversations(coachIDs: SampleChat.coachIDs).count == 2)

        store.filter = .friends
        #expect(store.visibleConversations(friendIDs: ["fatima"]).map { $0.displayTitle(for: store.memberID) } == ["Fatima K."])
        #expect(store.visibleConversations().isEmpty, "No friends, so no chats with friends")

        store.filter = .all
        store.searchText = "maryam"
        #expect(store.visibleConversations().count == 1)

        store.searchText = "nothing like this"
        #expect(store.visibleConversations().isEmpty)
    }

    @Test func comingBackToMessagesKeepsTheList() async {
        let store = ChatStore(service: Fixture.service())
        await loadedInbox(store)
        let count = store.conversations.count

        // Listening again (the screen reappears) doesn't empty the list or show the spinner.
        let listening = Task { await store.watchInbox() }
        await Task.yield()
        #expect(store.hasLoaded)
        #expect(store.conversations.count == count)
        listening.cancel()
    }

    @Test func theInboxIsNewestFirst() async {
        let store = ChatStore(service: Fixture.service())
        await loadedInbox(store)

        let dates = store.visibleConversations().map(\.activityDate)
        #expect(dates == dates.sorted(by: >))
    }

    @Test func aNewChatOpensItsTarget() async throws {
        let store = ChatStore(service: Fixture.service())
        let people = try await store.searchPeople("Coach") + [SampleChat.ali]
        let person = try #require(people.first { $0.role == .coach })

        let target = try await store.startDirectChat(with: person)
        #expect(target.title == person.name)
        #expect(target.kind == .direct)

        let group = try await store.startGroupChat(title: "Crew", with: Array(people.prefix(2)))
        #expect(group.title == "Crew")
        #expect(group.kind == .group)
    }
}

@MainActor
struct ChatRoomStoreTests {

    /// A room that has opened and loaded its messages. Call `stop()` on the result when done.
    private func openRoom(_ target: ChatTarget? = nil, service: MockChatService? = nil) async -> (ChatRoomStore, Task<Void, Never>) {
        let target = target ?? Fixture.stepsBattle
        let service = service ?? Fixture.service()
        let room = ChatRoomStore(target: target, service: service, now: { Fixture.now })
        let running = Task { await room.run() }
        await Fixture.wait(until: { room.hasLoaded })
        return (room, running)
    }

    @Test func opensTheChatAndLoadsItsMessages() async {
        let (room, running) = await openRoom()
        defer { running.cancel() }

        #expect(room.hasLoaded)
        #expect(room.title == "Steps Battle")
        #expect(room.messages.count == 5)
        #expect(room.pinnedText != nil)
        #expect(room.isAdmin)
        #expect(room.canPin)
        #expect(room.kind == .challenge)
    }

    @Test func openingClearsTheUnreadCount() async {
        let service = Fixture.service()
        let (room, running) = await openRoom(service: service)
        defer { running.cancel() }
        await Fixture.wait(until: { room.conversation?.unreadCount(for: service.memberID) == 0 })

        #expect(room.conversation?.unreadCount(for: service.memberID) == 0)
    }

    @Test func sendingClearsTheBarAndShowsTheMessage() async {
        let (room, running) = await openRoom()
        defer { running.cancel() }

        room.draft = "  See you there  "
        await room.sendDraft()

        #expect(room.draft.isEmpty)
        await Fixture.wait(until: { room.messages.last?.text == "See you there" })
        #expect(room.messages.last?.text == "See you there")
        #expect(room.errorMessage == nil)
    }

    @Test func anEmptyBarSendsNothing() async {
        let (room, running) = await openRoom()
        defer { running.cancel() }
        let count = room.messages.count

        room.draft = "   "
        await room.sendDraft()

        #expect(room.messages.count == count)
        #expect(room.errorMessage == nil)
    }

    @Test func aTooLongMessageKeepsTheTextAndSaysWhy() async {
        let (room, running) = await openRoom()
        defer { running.cancel() }
        let text = String(repeating: "a", count: 1_001)

        room.draft = text
        await room.sendDraft()

        #expect(room.draft == text)
        #expect(room.errorMessage != nil)
    }

    @Test func anInvalidPollIsNotSentAndTheFormStaysOpen() async {
        let (room, running) = await openRoom()
        defer { running.cancel() }
        let count = room.messages.count

        let sent = await room.sendPoll(question: "Time?", answers: ["only one", ""])

        #expect(!sent)
        #expect(room.messages.count == count)
        #expect(room.errorMessage != nil)
    }

    @Test func aValidPollIsSentAndCanBeVotedOn() async throws {
        let service = Fixture.service()
        let (room, running) = await openRoom(service: service)
        defer { running.cancel() }

        let sent = await room.sendPoll(question: "Where?", answers: ["Park", "Beach"])
        #expect(sent)
        await Fixture.wait(until: { room.messages.last?.kind == .poll })
        let poll = try #require(room.messages.last)

        await room.vote(for: poll.pollOptions[1], on: poll)
        await Fixture.wait(until: { room.messages.last?.vote(of: service.memberID) == "option1" })
        #expect(room.messages.last?.vote(of: service.memberID) == "option1")
    }

    @Test func aWorkoutIsSharedAsACard() async throws {
        let (room, running) = await openRoom()
        defer { running.cancel() }
        let workout = CompletedWorkout(
            name: "Upper Body A", kind: .strength, startedAt: Fixture.now, duration: 42 * 60,
            calories: 312, exercises: []
        )

        await room.share(workout)
        await Fixture.wait(until: { room.messages.last?.kind == .workout })

        let card = try #require(room.messages.last)
        #expect(card.workout?.name == "Upper Body A")
        #expect(card.workout?.minutes == 42)
    }

    @Test func anAdminPinsAndUnpinsFromTheRoom() async throws {
        let (room, running) = await openRoom()
        defer { running.cancel() }
        let message = try #require(room.messages.first { $0.id == "steps-1" })

        await room.pin(message)
        await Fixture.wait(until: { room.pinnedText == message.text })
        #expect(room.pinnedText == message.text)

        await room.unpin()
        await Fixture.wait(until: { room.pinnedText == nil })
        #expect(room.pinnedText == nil)
    }

    @Test func aMemberWhoCantRemoveOrPinGetsAMessage() async throws {
        let runners = ChatTarget.group(id: SampleCommunity.morningRunnersID, name: "Bahrain Morning Runners")
        let (room, running) = await openRoom(runners)
        defer { running.cancel() }
        let theirs = try #require(room.messages.first)

        #expect(!room.canPin)
        #expect(!room.canRemove(theirs))
        #expect(room.canReport(theirs))

        await room.remove(theirs)
        #expect(room.errorMessage != nil)
    }

    @Test func removeAndReportWork() async throws {
        let service = Fixture.service()
        let (room, running) = await openRoom(service: service)
        defer { running.cancel() }
        let theirs = try #require(room.messages.first { $0.id == "steps-1" })

        await room.report(theirs, reason: "Spam")
        #expect(service.reports.count == 1)

        await room.remove(theirs)
        await Fixture.wait(until: { room.messages.first { $0.id == "steps-1" }?.isRemoved == true })
        #expect(room.messages.first { $0.id == "steps-1" }?.isRemoved == true)
        #expect(room.errorMessage == nil)
    }

    @Test func aNewChatStartsEmptyWithTheMemberAsAdmin() async {
        let (room, running) = await openRoom(.contact(id: "expert-1", name: "Dr. Layla"))
        defer { running.cancel() }

        #expect(room.messages.isEmpty)
        #expect(room.title == "Dr. Layla")
        #expect(room.kind == .direct)
        #expect(room.isAdmin)
        #expect(!room.canPin)
    }

    @Test func aChatWithASampleContactIsScopedToTheMember() {
        let service = Fixture.service()
        let store = ChatStore(service: service)

        let room = store.makeRoom(for: .contact(id: "e1", name: "Dr. Layla"))
        #expect(room.target.id == "contact_\(service.memberID)_e1")

        // A group chat keeps its shared id.
        #expect(store.makeRoom(for: Fixture.stepsBattle).target.id == Fixture.stepsBattle.id)
    }

    @Test func aChatThatCantOpenSaysSo() async {
        let room = ChatRoomStore(target: Fixture.stepsBattle, service: FailingChatService())
        await room.run()

        #expect(room.didFailToLoad)
        #expect(!room.hasLoaded)
    }

    @Test func errorsAreWrittenInPlainWords() {
        #expect(!ChatRoomStore.message(for: ChatError.messageTooLong).isEmpty)
        #expect(!ChatRoomStore.message(for: ChatError.invalidPoll).isEmpty)
        #expect(!ChatRoomStore.message(for: ChatError.notAllowed).isEmpty)
        #expect(!ChatRoomStore.message(for: DeadlineError()).isEmpty)
    }
}

/// A service whose database can't be reached.
@MainActor
private final class FailingChatService: ChatService {
    let memberID = "me"
    let memberName = "Naser"

    func conversations() -> AsyncStream<[ChatConversation]> { AsyncStream { $0.finish() } }
    func conversation(id chatID: String) -> AsyncStream<ChatConversation> { AsyncStream { $0.finish() } }
    func messages(in chatID: String) -> AsyncStream<[ChatMessage]> { AsyncStream { $0.finish() } }
    func presence(in chatID: String) -> AsyncStream<[ChatPresence]> { AsyncStream { $0.finish() } }
    func open(_ target: ChatTarget) async throws -> ChatConversation { throw DeadlineError() }
    func searchPeople(_ term: String) async throws -> [ChatPerson] { throw DeadlineError() }
    func startDirectChat(with person: ChatPerson) async throws -> ChatConversation { throw DeadlineError() }
    func startGroupChat(title: String, with people: [ChatPerson]) async throws -> ChatConversation { throw DeadlineError() }
    func addPerson(_ person: ChatPerson, to chatID: String) async throws { throw DeadlineError() }
    func removePerson(_ person: ChatPerson, from chatID: String) async throws { throw DeadlineError() }
    func send(_ content: ChatContent, in chatID: String) async throws { throw DeadlineError() }
    func vote(for optionID: PollOption.ID, on messageID: ChatMessage.ID, in chatID: String) async throws { throw DeadlineError() }
    func markRead(_ chatID: String) async throws { throw DeadlineError() }
    func updatePresence(in chatID: String, typing: Bool) async {}
    func leave(_ chatID: String) async {}
    func leaveMembership(of chatID: String) async {}
    func close(_ chatID: String) async {}
    func setPinned(_ text: String?, in chatID: String) async throws { throw DeadlineError() }
    func remove(messageID: ChatMessage.ID, in chatID: String) async throws { throw DeadlineError() }
    func report(messageID: ChatMessage.ID, in chatID: String, reason: String) async throws { throw DeadlineError() }
}
