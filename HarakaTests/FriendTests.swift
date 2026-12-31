import Foundation
import Testing
@testable import Haraka

// Unit tests for friends (Features 10 and 11): requests between two members, the friend list and
// the "search by name" field.

@MainActor
private enum Fixture {
    static let now = Date(timeIntervalSince1970: 1_796_000_000)
    static let me = ChatPerson(id: "uid-me", name: "Me", role: .member)
    static let sara = ChatPerson(id: "uid-sara", name: "Sara", role: .member)

    /// A store that has received its first list.
    static func store() async -> FriendStore {
        let store = FriendStore(service: MockFriendService(now: { now }))
        Task { await store.watch() }
        await wait { store.hasLoaded }
        return store
    }

    /// Waits until `condition` is true, for at most two seconds.
    static func wait(until condition: () -> Bool) async {
        for _ in 0..<100 where !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }
}

@MainActor
struct FriendshipTests {

    @Test func aPairHasOneFriendshipWhoeverAsks() {
        let first = Friendship(from: Fixture.me, to: Fixture.sara, createdAt: Fixture.now)
        let second = Friendship(from: Fixture.sara, to: Fixture.me, createdAt: Fixture.now)

        #expect(first.id == second.id)
        // The database rules check the id against the two ids in this order.
        #expect(first.id == first.memberIDs.joined(separator: "_"))
        #expect(first.memberIDs == second.memberIDs)
    }

    @Test func aRequestLooksDifferentToEachMember() {
        var friendship = Friendship(from: Fixture.me, to: Fixture.sara, createdAt: Fixture.now)

        #expect(friendship.relation(to: "uid-me") == .requestSent)
        #expect(friendship.relation(to: "uid-sara") == .requestReceived)
        #expect(friendship.friend(of: "uid-me")?.name == "Sara")
        #expect(friendship.friend(of: "uid-sara")?.name == "Me")
        #expect(friendship.friend(of: "uid-other") == nil)

        friendship.status = .accepted
        #expect(friendship.relation(to: "uid-me") == .friends)
        #expect(friendship.relation(to: "uid-sara") == .friends)
    }
}

@MainActor
struct FriendStoreTests {

    @Test func sampleFriendsAndRequestsAreListed() async {
        let store = await Fixture.store()

        #expect(store.friends.map(\.id) == ["ali", "fatima", "khalid", "mohammed", "tariq"])
        #expect(store.requests.map(\.id) == ["sample-noor"])
        #expect(store.sentRequests.isEmpty)
    }

    @Test func friendIDsAreUnknownUntilTheListArrives() async {
        #expect(FriendStore(service: MockFriendService()).friendIDs == nil)
        let store = await Fixture.store()
        #expect(store.friendIDs?.count == 5)
    }

    @Test func acceptingARequestMakesAFriend() async throws {
        let store = await Fixture.store()

        try await store.accept(SampleFriends.noor)
        await Fixture.wait { store.requests.isEmpty }

        #expect(store.relation(to: SampleFriends.noor.id) == .friends)
    }

    @Test func aSentRequestWaitsAndCanBeWithdrawn() async throws {
        let store = await Fixture.store()

        try await store.add(SampleFriends.omar)
        await Fixture.wait { !store.sentRequests.isEmpty }
        #expect(store.relation(to: SampleFriends.omar.id) == .requestSent)
        await #expect(throws: FriendError.notAllowed, "Only the other member can accept") {
            try await store.accept(SampleFriends.omar)
        }

        try await store.remove(SampleFriends.omar)
        await Fixture.wait { store.sentRequests.isEmpty }
        #expect(store.relation(to: SampleFriends.omar.id) == .notFriends)
    }

    @Test func addingSomeoneWhoAlreadyAskedAcceptsTheirRequest() async throws {
        let store = await Fixture.store()

        try await store.add(SampleFriends.noor)
        await Fixture.wait { store.requests.isEmpty }

        #expect(store.relation(to: SampleFriends.noor.id) == .friends)
    }

    @Test func aRefusedListSaysSo() async {
        let store = FriendStore(service: RefusingFriendService())

        await store.watch()

        #expect(store.didFailToLoad)
        #expect(store.friendIDs == nil)
    }
}

@MainActor
struct PeopleSearchTests {

    @Test func oneLetterIsNotSearched() async {
        let search = PeopleSearch()
        search.text = "a"
        var searched = false

        await search.run { _ in
            searched = true
            return []
        }

        #expect(!searched)
        #expect(search.status == .idle)
    }

    @Test func resultsNoResultsAndFailuresAreToldApart() async {
        let search = PeopleSearch()
        search.text = "sa"

        await search.run { _ in [Fixture.sara] }
        #expect(search.status == .found)
        #expect(search.results.map(\.id) == ["uid-sara"])

        await search.run { _ in [] }
        #expect(search.status == .empty)

        await search.run { _ in throw DeadlineError() }
        #expect(search.status == .failed)
        #expect(search.results.isEmpty)
    }
}

/// The database refuses to list friends.
@MainActor
private final class RefusingFriendService: FriendService {
    let memberID = "uid-me"

    func friendships() -> AsyncStream<[Friendship]> { AsyncStream { $0.finish() } }
    func searchMembers(_ term: String) async throws -> [ChatPerson] { [] }
    func sendRequest(to person: ChatPerson) async throws {}
    func accept(_ friendshipID: Friendship.ID) async throws {}
    func remove(_ friendshipID: Friendship.ID) async throws {}
}
