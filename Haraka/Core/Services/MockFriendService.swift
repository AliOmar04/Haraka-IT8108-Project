import Foundation

/// In-memory friends with sample people, for previews and UI tests. Changes are kept until the app quits.
final class MockFriendService: FriendService {

    let memberID: String
    private let memberName: String
    private var stored: [Friendship]
    private let now: () -> Date
    private let subscribers = ChatSubscribers<[Friendship]>()

    init(now: @escaping () -> Date = { .now }) {
        self.now = now
        let user = MockSessionService.sampleUser(for: .member)
        memberID = user.id
        memberName = user.name
        stored = SampleFriends.friendships(of: ChatPerson(id: user.id, name: user.name, role: .member), now: now())
    }

    func friendships() -> AsyncStream<[Friendship]> {
        subscribers.stream(starting: stored)
    }

    func searchMembers(_ term: String) async throws -> [ChatPerson] {
        let term = ChatLogic.trimmed(term).lowercased()
        guard !term.isEmpty else { return [] }
        return SampleFriends.members.filter { $0.id != memberID && $0.name.lowercased().hasPrefix(term) }
    }

    func sendRequest(to person: ChatPerson) async throws {
        guard person.id != memberID else { throw FriendError.notAllowed }
        if let index = stored.firstIndex(where: { $0.id == Friendship.id(memberID, person.id) }) {
            if stored[index].requesterID != memberID { stored[index].status = .accepted }
        } else {
            let me = ChatPerson(id: memberID, name: memberName, role: .member)
            stored.append(Friendship(from: me, to: person, createdAt: now()))
        }
        subscribers.publish(stored)
    }

    func accept(_ friendshipID: Friendship.ID) async throws {
        guard let index = stored.firstIndex(where: { $0.id == friendshipID }) else { throw FriendError.notFound }
        guard stored[index].requesterID != memberID else { throw FriendError.notAllowed }
        stored[index].status = .accepted
        subscribers.publish(stored)
    }

    func remove(_ friendshipID: Friendship.ID) async throws {
        stored.removeAll { $0.id == friendshipID }
        subscribers.publish(stored)
    }
}

/// Sample friends and requests: the friends in the sample challenges, and one request to answer.
enum SampleFriends {
    static let noor = ChatPerson(id: "sample-noor", name: "Noor A.", role: .member)
    static let omar = ChatPerson(id: "sample-omar", name: "Omar S.", role: .member)
    static let huda = ChatPerson(id: "sample-huda", name: "Huda M.", role: .member)

    private static var challengeFriends: [ChatPerson] {
        SampleChallenges.friends.map { ChatPerson(id: $0.id, name: $0.name, role: .member) }
    }

    /// Everyone a search can find.
    static var members: [ChatPerson] { challengeFriends + [noor, omar, huda] }

    static func friendships(of member: ChatPerson, now: Date) -> [Friendship] {
        let friends = challengeFriends.map { friend in
            var friendship = Friendship(from: friend, to: member, createdAt: now)
            friendship.status = .accepted
            return friendship
        }
        return friends + [Friendship(from: noor, to: member, createdAt: now)]
    }
}
