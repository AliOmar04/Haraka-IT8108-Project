import Foundation
import Observation

/// The member's friends and friend requests. Created once in `HarakaApp` and injected with
/// `.environment(_:)`. It listens while the Community tab or the Friends screen is open, so a new
/// request shows up without refreshing.
@Observable
final class FriendStore {
    private(set) var friendships: [Friendship] = []
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false
    /// People with a change waiting for the service, so a second tap does nothing.
    private(set) var working: Set<String> = []

    @ObservationIgnored private let service: any FriendService

    init(service: any FriendService = MockFriendService()) {
        self.service = service
    }

    var memberID: String { service.memberID }

    // MARK: Reading

    /// Accepted friends, by name.
    var friends: [ChatPerson] { people(.friends) }
    /// Members who asked to be friends and wait for an answer.
    var requests: [ChatPerson] { people(.requestReceived) }
    /// Members the signed-in member asked.
    var sentRequests: [ChatPerson] { people(.requestSent) }

    /// `nil` until the list has arrived, so "no friends yet" and "not loaded" stay apart.
    var friendIDs: Set<String>? {
        hasLoaded ? Set(friends.map(\.id)) : nil
    }

    func relation(to personID: String) -> FriendRelation {
        friendship(with: personID)?.relation(to: memberID) ?? .notFriends
    }

    private func friendship(with personID: String) -> Friendship? {
        friendships.first { $0.friend(of: memberID)?.id == personID }
    }

    private func people(_ relation: FriendRelation) -> [ChatPerson] {
        friendships
            .filter { $0.relation(to: memberID) == relation }
            .compactMap { $0.friend(of: memberID) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    // MARK: Listening

    /// Listens until the calling task is cancelled (the screen closing).
    func watch() async {
        didFailToLoad = false
        // Nothing from the database in a while (e.g. no internet): say so instead of spinning.
        let patience = Task {
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled, !hasLoaded { didFailToLoad = true }
        }
        defer { patience.cancel() }

        for await list in service.friendships() {
            friendships = list
            hasLoaded = true
            didFailToLoad = false
        }
        if !Task.isCancelled, !hasLoaded { didFailToLoad = true }
    }

    // MARK: Changing

    /// Nothing comes back for fewer than `ChatLogic.minSearchLength` letters.
    func search(_ text: String) async throws -> [ChatPerson] {
        guard let term = ChatLogic.searchTerm(text) else { return [] }
        return try await service.searchMembers(term)
    }

    func add(_ person: ChatPerson) async throws {
        try await change(person) { try await service.sendRequest(to: person) }
    }

    func accept(_ person: ChatPerson) async throws {
        guard let friendship = friendship(with: person.id) else { throw FriendError.notFound }
        try await change(person) { try await service.accept(friendship.id) }
    }

    /// Declines or withdraws a request, or removes a friend.
    func remove(_ person: ChatPerson) async throws {
        guard let friendship = friendship(with: person.id) else { return }
        try await change(person) { try await service.remove(friendship.id) }
    }

    private func change(_ person: ChatPerson, _ action: () async throws -> Void) async throws {
        guard working.insert(person.id).inserted else { return }
        defer { working.remove(person.id) }
        try await action()
    }

    /// What the alert says.
    static func message(for error: Error) -> LocalizedStringResource {
        switch error as? FriendError {
        case .notFound: "This request is no longer there."
        case .suspended: "Your account is suspended, so you can't add friends."
        default: "Check your internet connection and try again."
        }
    }
}
