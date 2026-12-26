import Foundation

/// Finds members and keeps the signed-in member's friends and friend requests. `FriendStore` depends
/// on this protocol, so the sample service and the Firestore service are interchangeable.
protocol FriendService: AnyObject {
    /// The signed-in member's id.
    var memberID: String { get }

    /// The member's friends and requests, now and after every change, until the caller stops
    /// listening. The stream ends early when the database refuses or can't be reached.
    func friendships() -> AsyncStream<[Friendship]>

    /// Members whose name starts with `term`, without the signed-in member.
    func searchMembers(_ term: String) async throws -> [ChatPerson]

    /// Sends a request. When the other member has already sent one, this accepts it.
    func sendRequest(to person: ChatPerson) async throws

    /// Accepts a request the member received.
    func accept(_ friendshipID: Friendship.ID) async throws

    /// Declines or withdraws a request, or ends a friendship.
    func remove(_ friendshipID: Friendship.ID) async throws
}
