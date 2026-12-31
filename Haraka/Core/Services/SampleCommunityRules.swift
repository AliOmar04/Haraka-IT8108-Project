import Foundation

// The rules the Firestore community service uses to decide what a member may see, and to tell sample
// data from real data. Plain functions, so they can be tested without a database.

extension SampleCommunity {

    /// The ids of the sample posts, so they can be told apart from posts members wrote.
    static var samplePostIDs: Set<CommunityPost.ID> {
        Set(posts(around: .now).map(\.id))
    }

    /// The made-up people in the sample groups, so they can be told apart from real members.
    static var sampleMemberIDs: Set<GroupMember.ID> {
        Set(groups(around: .now, calendar: .current).flatMap { $0.members.map(\.id) })
    }

    /// A workout post saved under a phone id, handed over to the account the workout belongs to.
    /// `nil` when the saved post needs no change. Workout history is the account's own, so the
    /// member asking to publish a workout is always the one who shared it.
    static func handedOver(_ existing: CommunityPost, to post: CommunityPost) -> CommunityPost? {
        guard existing.authorID.hasPrefix(DeviceMemberID.prefix), existing.authorID != post.authorID else { return nil }
        var updated = existing
        updated.authorID = post.authorID
        updated.authorName = post.authorName
        return updated
    }

    /// Whether a post may be shown to a member. Friends-only posts are for the author and
    /// their friends; the sample posts count as posts by the member's friends.
    static func isVisible(_ post: CommunityPost, to memberID: String, friendIDs: Set<String> = []) -> Bool {
        guard post.audience == .friends else { return true }
        return post.authorID == memberID || friendIDs.contains(post.authorID) || samplePostIDs.contains(post.id)
    }
}
