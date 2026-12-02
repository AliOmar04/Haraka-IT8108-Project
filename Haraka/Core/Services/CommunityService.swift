import Foundation

/// Loads and changes community posts and groups. `CommunityStore` depends on this protocol, so the
/// in-memory mock can later be replaced by a Firestore-backed service.
protocol CommunityService {
    /// The signed-in member, as other members see them.
    var memberID: String { get }
    var memberName: String { get }

    func posts() async throws -> [CommunityPost]
    func groups() async throws -> [CommunityGroup]

    /// Publishes a post from the composer. Returns the saved post.
    func publish(_ draft: PostDraft) async throws -> CommunityPost

    /// Publishes a post built from a finished workout. Saving the same workout twice makes one post.
    func publish(_ post: CommunityPost) async throws -> CommunityPost

    func delete(postID: CommunityPost.ID) async throws
    func setLiked(_ liked: Bool, postID: CommunityPost.ID) async throws -> CommunityPost
    func addComment(_ text: String, to postID: CommunityPost.ID) async throws -> CommunityPost

    func setJoined(_ joined: Bool, groupID: CommunityGroup.ID) async throws -> CommunityGroup
    func setGoing(_ going: Bool, eventID: GroupEvent.ID, groupID: CommunityGroup.ID) async throws -> CommunityGroup

    /// Sends harmful content to Admin moderation.
    func report(_ target: CommunityReport.Target, reason: String) async throws

    /// The posts this member reported, so they stay hidden after the app is closed.
    func reportedPostIDs() async throws -> Set<CommunityPost.ID>
}

enum CommunityError: Error, Equatable {
    case notFound
    case invalidDraft
    case emptyComment
    /// The photos are too big to store with the post (until media storage is connected).
    case photosTooLarge
}
