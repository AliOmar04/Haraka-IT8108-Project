import Foundation

// Friends (used by Features 10 and 11): who a member can invite to a challenge, and who sees their
// "Friends" posts. Plain value types, stored in Firestore as they are.

/// Two members who are friends, or a request one of them sent that is still waiting for an answer.
struct Friendship: Identifiable, Hashable, Sendable, Codable {
    enum Status: String, Hashable, Sendable, Codable {
        case pending
        case accepted
    }

    /// The same for a pair of members, whoever sent the request, so a pair has one friendship at most.
    let id: String
    /// The two members, in alphabetical order.
    var memberIDs: [String]
    /// Member id → display name, so the list needs no extra lookup.
    var memberNames: [String: String]
    /// Who sent the request.
    var requesterID: String
    var status: Status
    var createdAt: Date

    /// A new request from one member to another.
    init(from requester: ChatPerson, to other: ChatPerson, createdAt: Date) {
        id = Self.id(requester.id, other.id)
        memberIDs = [requester.id, other.id].sorted()
        memberNames = [requester.id: requester.name, other.id: other.name]
        requesterID = requester.id
        status = .pending
        self.createdAt = createdAt
    }

    static func id(_ first: String, _ second: String) -> String {
        [first, second].sorted().joined(separator: "_")
    }

    /// The other member of the pair.
    func friend(of memberID: String) -> ChatPerson? {
        guard memberIDs.contains(memberID), let id = memberIDs.first(where: { $0 != memberID }) else { return nil }
        return ChatPerson(id: id, name: memberNames[id] ?? String(localized: "Member"), role: nil)
    }

    func relation(to memberID: String) -> FriendRelation {
        if status == .accepted { return .friends }
        return requesterID == memberID ? .requestSent : .requestReceived
    }
}

/// How another member stands to the signed-in member.
enum FriendRelation: Hashable, Sendable {
    case notFriends
    case requestSent
    case requestReceived
    case friends
}

enum FriendError: Error, Equatable {
    /// The request was withdrawn, or the friendship was removed on another phone.
    case notFound
    /// Members can't add themselves.
    case notAllowed
    /// An admin suspended or banned this account (Feature 15).
    case suspended
}
