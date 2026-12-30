import Foundation

// The rules the Firestore community service uses to keep its sample data fresh and to decide what
// a member may see. Plain functions, so they can be tested without a database.

extension SampleCommunity {

    /// The ids of the sample posts, so they can be told apart from posts members wrote.
    static var samplePostIDs: Set<CommunityPost.ID> {
        Set(posts(around: .now).map(\.id))
    }

    /// The made-up people in the sample groups, so they can be told apart from real members.
    static var sampleMemberIDs: Set<GroupMember.ID> {
        Set(groups(around: .now, calendar: .current).flatMap { $0.members.map(\.id) })
    }

    /// A sample post is posted "a few hours ago" when it is added, so after a day or two the feed
    /// would look old. The sample posts are added again once the newest one is older than this.
    static let samplePostLifetime: TimeInterval = 30 * 3_600

    /// Whether the sample posts should be (re)added: they are missing, or all of them have gone stale.
    static func needsSamplePosts(existing: [CommunityPost], now: Date) -> Bool {
        let samples = existing.filter { samplePostIDs.contains($0.id) }
        guard let newest = samples.map(\.createdAt).max() else { return true }
        return now.timeIntervalSince(newest) > samplePostLifetime
    }

    /// An event id that includes its date, so a fresh set of sample events never collides with the
    /// "I'm going" records members made for an earlier one.
    static func datedEventID(_ event: GroupEvent, calendar: Calendar = .current) -> GroupEvent.ID {
        let parts = calendar.dateComponents([.year, .month, .day], from: event.startDate)
        return String(format: "%@-%04d%02d%02d", event.id, parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// The sample groups as they are stored: events carry dated ids.
    static func storedGroups(around now: Date, calendar: Calendar = .current) -> [CommunityGroup] {
        groups(around: now, calendar: calendar).map { group in
            var group = group
            // The sample member list names "Naser"; the real member is added when they join.
            group.members.removeAll { $0.id == MockSessionService.sampleUser(for: .member).id }
            group.events = group.events.map { event in
                GroupEvent(
                    id: datedEventID(event, calendar: calendar), title: event.title, startDate: event.startDate,
                    difficulty: event.difficulty, goingCount: event.goingCount, isMemberGoing: event.isMemberGoing
                )
            }
            return group
        }
    }

    /// The sample groups that are not in the database yet.
    static func missingSampleGroups(in existing: [CommunityGroup]) -> [CommunityGroup.ID] {
        let have = Set(existing.map(\.id))
        return groups(around: .now, calendar: .current).map(\.id).filter { !have.contains($0) }
    }

    /// Sample groups with no event still to come: they get a new set of events.
    static func groupsNeedingNewEvents(in existing: [CommunityGroup], now: Date) -> [CommunityGroup.ID] {
        let sampleIDs = Set(groups(around: now, calendar: .current).map(\.id))
        return existing
            .filter { sampleIDs.contains($0.id) && !$0.events.contains { $0.startDate > now } }
            .map(\.id)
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
