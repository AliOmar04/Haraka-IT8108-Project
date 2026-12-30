import Foundation
import Testing
@testable import Haraka

// Unit tests for making and deleting a group, editing a post, report reasons (Feature 11), and
// adding and removing people in a private group chat (Feature 12).

@MainActor
private enum Fixture {
    static let now = Date(timeIntervalSince1970: 1_796_000_000)
    static let omar = ChatPerson(id: "sample-omar", name: "Omar S.", role: .member)

    static func community() async -> (CommunityStore, MockCommunityService) {
        let service = MockCommunityService(now: { now })
        let store = CommunityStore(service: service, now: { now })
        await store.load()
        return (store, service)
    }

    static func first<T: Sendable>(_ stream: AsyncStream<T>) async -> T? {
        for await value in stream { return value }
        return nil
    }
}

@MainActor
struct MemberGroupTests {

    @Test func theMemberHostsTheGroupTheyMake() async throws {
        let (store, _) = await Fixture.community()
        var draft = GroupDraft()
        draft.name = "  Budaiya Walkers  "

        let group = try await store.createGroup(draft)

        #expect(group.name == "Budaiya Walkers")
        #expect(group.memberCount == 1)
        #expect(store.isHost(of: group))
        #expect(store.joinedGroups.contains { $0.id == group.id })
        #expect(CommunityFormat.groupInfo(group) == "Public group · 1 member", "No place, no empty part")
    }

    @Test func aGroupNeedsANameThatFits() {
        var draft = GroupDraft()
        #expect(!draft.isValid)
        draft.name = "   "
        #expect(!draft.isValid)
        draft.name = String(repeating: "a", count: GroupDraft.maxNameLength + 1)
        #expect(!draft.isValid)
        draft.name = "Walkers"
        #expect(draft.isValid)
        draft.about = String(repeating: "a", count: GroupDraft.maxAboutLength + 1)
        #expect(!draft.isValid)
    }

    @Test func onlyTheHostDeletesAGroupAndTheyCannotLeaveIt() async throws {
        let (store, _) = await Fixture.community()
        var draft = GroupDraft()
        draft.name = "Walkers"
        let mine = try await store.createGroup(draft)

        try await store.setJoined(false, in: mine)
        #expect(store.group(id: mine.id)?.isJoined == true)

        try await store.delete(mine)
        #expect(store.group(id: mine.id) == nil)

        let runners = try #require(store.group(id: SampleCommunity.morningRunnersID))
        await #expect(throws: CommunityError.notFound) { try await store.delete(runners) }
        #expect(store.group(id: runners.id) != nil)
    }
}

@MainActor
struct EditPostTests {

    @Test func theAuthorChangesTheTextAndThePostSaysSo() async throws {
        let (store, _) = await Fixture.community()
        var draft = PostDraft()
        draft.text = "Leg dya"
        let post = try await store.publish(draft)
        #expect(post.editedAt == nil)

        try await store.edit(post, text: " Leg day ")

        #expect(store.post(id: post.id)?.text == "Leg day")
        #expect(store.post(id: post.id)?.editedAt == Fixture.now)
    }

    @Test func aPostCannotBecomeEmptyOrTooLong() async throws {
        let (store, _) = await Fixture.community()
        var draft = PostDraft()
        draft.text = "Leg day"
        let post = try await store.publish(draft)

        await #expect(throws: CommunityError.invalidDraft) { try await store.edit(post, text: "  ") }
        #expect(!post.canChangeText(to: String(repeating: "a", count: PostDraft.maxLength + 1)))

        var withPhoto = post
        withPhoto.photos = [Data([1])]
        #expect(withPhoto.canChangeText(to: ""), "The photo is still there")
    }

    @Test func someoneElsesPostCannotBeEdited() async throws {
        let (store, _) = await Fixture.community()
        let theirs = try #require(store.post(id: "fatima-first-10k"))

        await #expect(throws: CommunityError.notFound) { try await store.edit(theirs, text: "Hi") }
    }

    @Test func theChosenReasonIsReported() async throws {
        let (store, service) = await Fixture.community()
        let post = try #require(store.post(id: "fatima-first-10k"))

        try await store.report(post, reason: ReportReasons.all[1])

        #expect(service.reports.map(\.reason) == [ReportReasons.all[1]])
    }
}

@MainActor
struct PrivateGroupChatTests {

    private func makeGroup() async throws -> (MockChatService, String) {
        let service = MockChatService(now: { Fixture.now })
        let chat = try await service.startGroupChat(title: "Trip", with: [SampleChat.ali])
        return (service, chat.id)
    }

    @Test func onlyAGroupMadeInNewChatIsPrivate() async throws {
        let (_, id) = try await makeGroup()

        #expect(ChatLogic.isPrivateGroup(id, kind: .group))
        #expect(!ChatLogic.isPrivateGroup("group_morning-runners", kind: .group))
        #expect(!ChatLogic.isPrivateGroup("challenge_\(UUID().uuidString)", kind: .challenge))
        // A community group a member made: its chat is open to everyone in the group.
        let community = ChatTarget.group(id: GroupDraft().id, name: "Walkers")
        #expect(!ChatLogic.isPrivateGroup(community.id, kind: .group))
    }

    @Test func anAdminAddsAndRemovesPeople() async throws {
        let (service, id) = try await makeGroup()

        try await service.addPerson(Fixture.omar, to: id)
        var chat = try #require(await Fixture.first(service.conversation(id: id)))
        #expect(chat.memberIDs.contains(Fixture.omar.id))
        #expect(chat.memberNames[Fixture.omar.id] == "Omar S.")

        try await service.removePerson(Fixture.omar, from: id)
        chat = try #require(await Fixture.first(service.conversation(id: id)))
        #expect(!chat.memberIDs.contains(Fixture.omar.id))
        #expect(chat.memberNames[Fixture.omar.id] == nil)

        let notes = await Fixture.first(service.messages(in: id))?.filter { $0.kind == .system }
        #expect(notes?.count == 2, "The chat says who was added and removed")
    }

    @Test func othersCannotChangeWhoIsInTheChat() async throws {
        let (service, _) = try await makeGroup()

        // The member is the admin of this challenge's chat, but its people follow the challenge.
        let steps = ChatTarget.challenge(id: SampleChallenges.stepsBattleID, name: "Steps Battle")
        await #expect(throws: ChatError.notAllowed) { try await service.addPerson(Fixture.omar, to: steps.id) }

        let member = ChatConversation(
            id: "group_\(UUID().uuidString)", kind: .group, title: "Trip", memberIDs: ["me", "ali"], adminIDs: ["ali"]
        )
        #expect(!ChatLogic.canManagePeople(in: member, viewer: "me"))
        #expect(ChatLogic.canManagePeople(in: member, viewer: "ali"))
    }

    @Test func someoneWhoLeftCannotOpenOrWriteInThePrivateGroup() async throws {
        let (service, id) = try await makeGroup()
        await service.leaveMembership(of: id)

        await #expect(throws: ChatError.notAllowed) {
            try await service.open(ChatTarget(id: id, title: "Trip", kind: .group))
        }
        await #expect(throws: ChatError.notAllowed) { try await service.send(.text("Hi"), in: id) }

        let room = ChatRoomStore(target: ChatTarget(id: id, title: "Trip", kind: .group), service: service)
        await room.run()
        #expect(room.isNoLongerMember)
        #expect(!room.didFailToLoad)
    }

    @Test func whoeverMakesAGroupIsTheAdminOfItsChatUntilItCloses() async throws {
        let service = MockChatService(now: { Fixture.now })
        let store = ChatStore(service: service)
        let target = ChatTarget.group(id: "community-1", name: "Walkers")

        await store.prepareChat(for: target)
        var chat = try #require(await Fixture.first(service.conversation(id: target.id)))
        #expect(chat.isAdmin(service.memberID))

        await store.closeGroupChat(groupID: "community-1")
        chat = try #require(await Fixture.first(service.conversation(id: target.id)))
        #expect(chat.memberIDs.isEmpty, "It leaves everyone's Messages list")
        await #expect(throws: ChatError.notAllowed, "It can't be opened again") { try await service.open(target) }
    }

    @Test func theViewerIsListedFirst() {
        let chat = ChatConversation(
            id: "group_x", kind: .group, title: "Trip", memberIDs: ["b", "me", "a"],
            memberNames: ["b": "Bo", "me": "Zed", "a": "Al"]
        )

        #expect(ChatLogic.people(in: chat, viewer: "me").map(\.name) == ["Zed", "Al", "Bo"])
    }
}
