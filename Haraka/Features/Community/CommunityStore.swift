import Foundation
import Observation

/// Shared community data. Created once in `HarakaApp` and injected with `.environment(_:)`, like
/// `ChallengeStore`, so the feed, the group pages and the composer stay in step.
@Observable
final class CommunityStore {
    private(set) var posts: [CommunityPost] = []
    private(set) var groups: [CommunityGroup] = []
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false
    /// Posts the member reported. They disappear from the member's feed straight away.
    private(set) var reportedPostIDs: Set<CommunityPost.ID> = []
    /// Posts the member deleted, so a workout post deleted by hand isn't created again.
    private(set) var deletedPostIDs: Set<CommunityPost.ID> = []
    /// Posts with a like waiting for the service, so a double tap changes one like, not two.
    @ObservationIgnored private var likesInFlight: Set<CommunityPost.ID> = []
    /// Goes up with every change the member makes, so a refresh that began earlier doesn't undo it.
    @ObservationIgnored private var changeCount = 0

    @ObservationIgnored private let service: any CommunityService
    @ObservationIgnored private let clock: () -> Date

    init(service: any CommunityService = MockCommunityService(), now: @escaping () -> Date = { .now }) {
        self.service = service
        self.clock = now
    }

    var now: Date { clock() }

    var memberID: String { service.memberID }
    var memberName: String { service.memberName }

    func load() async {
        // "Try Again" shows the spinner, not the same message without a sign that it's trying.
        if didFailToLoad {
            didFailToLoad = false
            hasLoaded = false
        }
        do {
            var started = changeCount
            var latest = try await fetch()
            // Something changed meanwhile, so these lists may be older than what is on screen.
            for _ in 0..<2 where changeCount != started {
                started = changeCount
                latest = try await fetch()
            }
            // Still changing: keep what is on screen, which has the member's own changes.
            if changeCount == started || !hasLoaded {
                posts = latest.posts.filter { !deletedPostIDs.contains($0.id) }
                groups = latest.groups
            }
            reportedPostIDs.formUnion(latest.reported)
        } catch {
            // A failed refresh keeps what is already on screen.
            if !hasLoaded { didFailToLoad = true }
        }
        hasLoaded = true
    }

    private func fetch() async throws -> (posts: [CommunityPost], groups: [CommunityGroup], reported: Set<CommunityPost.ID>) {
        (try await service.posts(), try await service.groups(), try await service.reportedPostIDs())
    }

    // MARK: Reading

    func group(id: CommunityGroup.ID) -> CommunityGroup? {
        groups.first { $0.id == id }
    }

    func post(id: CommunityPost.ID) -> CommunityPost? {
        posts.first { $0.id == id }
    }

    /// The feed, newest first. It leaves out reported posts, posts of a private group the member
    /// hasn't joined, and group-only posts for groups the member isn't in.
    var feed: [CommunityPost] {
        posts
            .filter { post in
                guard !reportedPostIDs.contains(post.id) else { return false }
                guard let groupID = post.groupID else { return post.audience != .group }
                guard let group = group(id: groupID) else { return post.audience != .group }
                return post.audience == .group ? group.isJoined : canSeeContent(of: group)
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    /// A group page's posts, newest first. Anyone may read a public group, also before joining,
    /// so this shows more than `feed` does.
    func posts(in groupID: CommunityGroup.ID) -> [CommunityPost] {
        guard let group = group(id: groupID), canSeeContent(of: group) else { return [] }
        return posts
            .filter { $0.groupID == groupID && !reportedPostIDs.contains($0.id) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    /// A group's events that are still to come, soonest first.
    func upcomingEvents(in group: CommunityGroup) -> [GroupEvent] {
        group.events.filter { $0.startDate > now }.sorted { $0.startDate < $1.startDate }
    }

    var joinedGroups: [CommunityGroup] {
        groups.filter(\.isJoined).sorted { $0.name < $1.name }
    }

    /// Groups the member could join, public ones first, for "Groups you might like".
    var suggestedGroups: [CommunityGroup] {
        groups
            .filter { !$0.isJoined }
            .sorted { ($0.isPublic ? 0 : 1, $1.memberCount) < ($1.isPublic ? 0 : 1, $0.memberCount) }
    }

    /// Whether the member may read a group's posts and members: any public group, or one they joined.
    func canSeeContent(of group: CommunityGroup) -> Bool {
        group.isPublic || group.isJoined
    }

    func isOwnPost(_ post: CommunityPost) -> Bool {
        post.authorID == memberID
    }

    // MARK: Posting

    @discardableResult
    func publish(_ draft: PostDraft) async throws -> CommunityPost {
        let post = try await service.publish(draft)
        insert(post)
        return post
    }

    func edit(_ post: CommunityPost, text: String) async throws {
        replace(try await service.editText(text, postID: post.id))
    }

    func delete(_ post: CommunityPost) async throws {
        do {
            try await service.delete(postID: post.id)
        } catch CommunityError.notFound {} // Already gone, for example deleted on another phone.
        changeCount += 1
        deletedPostIDs.insert(post.id)
        posts.removeAll { $0.id == post.id }
    }

    func toggleLike(_ post: CommunityPost) async throws {
        // A second tap while the first is still saving would work from the same old state.
        guard likesInFlight.insert(post.id).inserted else { return }
        defer { likesInFlight.remove(post.id) }

        // The latest copy: the caller's may be older than a change made elsewhere.
        let liked = !(self.post(id: post.id)?.isLikedByMember ?? post.isLikedByMember)
        // The heart answers the tap straight away, and goes back if saving fails.
        showLike(liked, on: post.id)
        do {
            replace(try await service.setLiked(liked, postID: post.id))
        } catch {
            showLike(!liked, on: post.id)
            throw error
        }
    }

    private func showLike(_ liked: Bool, on postID: CommunityPost.ID) {
        guard var post = post(id: postID), post.isLikedByMember != liked else { return }
        post.isLikedByMember = liked
        post.likeCount = max(post.likeCount + (liked ? 1 : -1), 0)
        replace(post)
    }

    /// `id` stays the same when sending is tried again, so a slow first try can't post it twice.
    func addComment(_ text: String, id: PostComment.ID = UUID().uuidString, to post: CommunityPost) async throws {
        replace(try await service.addComment(text, id: id, to: post.id))
    }

    /// Someone else deleted this post: it leaves the list.
    func forgetPost(_ id: CommunityPost.ID) {
        changeCount += 1
        posts.removeAll { $0.id == id }
    }

    /// Reports a post to Admin moderation and hides it from the member's feed.
    func report(_ post: CommunityPost, reason: String = "Harmful or inappropriate") async throws {
        try await service.report(.post(post.id), reason: reason)
        changeCount += 1
        reportedPostIDs.insert(post.id)
    }

    func report(_ group: CommunityGroup, reason: String = "Harmful or inappropriate") async throws {
        try await service.report(.group(group.id), reason: reason)
    }

    // MARK: Groups

    @discardableResult
    func createGroup(_ draft: GroupDraft) async throws -> CommunityGroup {
        let group = try await service.createGroup(draft)
        changeCount += 1
        groups.removeAll { $0.id == group.id }
        groups.append(group)
        return group
    }

    func delete(_ group: CommunityGroup) async throws {
        try await service.deleteGroup(group.id)
        changeCount += 1
        groups.removeAll { $0.id == group.id }
    }

    func isHost(of group: CommunityGroup) -> Bool {
        group.isHosted(by: memberID)
    }

    func setJoined(_ joined: Bool, in group: CommunityGroup) async throws {
        replace(try await service.setJoined(joined, groupID: group.id))
    }

    func setGoing(_ going: Bool, to event: GroupEvent, in group: CommunityGroup) async throws {
        replace(try await service.setGoing(going, eventID: event.id, groupID: group.id))
    }

    // MARK: Workouts

    /// A workout summary the composer can attach.
    static func attachment(for workout: CompletedWorkout) -> WorkoutAttachment {
        let record = workout.personalRecords.first.map {
            "\($0.exerciseName) \(WorkoutFormat.weight($0.weight)) kg"
        }
        return WorkoutAttachment(
            name: workout.name,
            kind: workout.kind,
            minutes: max(Int(workout.duration / 60), 1),
            calories: workout.calories,
            personalRecord: record
        )
    }

    /// Posts the workouts the member chose to share on the Workout Summary ("Share to Community feed").
    /// Safe to call again: a workout that already has a post is skipped.
    func publishSharedWorkouts(_ history: [CompletedWorkout]) async {
        // Read once: if someone signs out halfway, the rest must not go to the next account.
        let author = (id: memberID, name: memberName)
        for workout in history where workout.isSharedToCommunity {
            guard memberID == author.id else { return }
            let id = "workout-\(workout.id.uuidString)"
            guard !posts.contains(where: { $0.id == id }), !deletedPostIDs.contains(id) else { continue }

            let post = CommunityPost(
                id: id, authorID: author.id, authorName: author.name, createdAt: workout.startedAt,
                text: "", attachment: Self.attachment(for: workout), likeCount: 0, audience: .friends
            )
            // A failed save is tried again the next time the feed refreshes.
            if let saved = try? await service.publish(post) {
                insert(saved)
            }
        }
    }

    // MARK: Changing the lists

    private func insert(_ post: CommunityPost) {
        changeCount += 1
        if let index = posts.firstIndex(where: { $0.id == post.id }) {
            posts[index] = post
        } else {
            posts.insert(post, at: 0)
        }
    }

    private func replace(_ post: CommunityPost) {
        changeCount += 1
        if let index = posts.firstIndex(where: { $0.id == post.id }) {
            posts[index] = post
        }
    }

    private func replace(_ group: CommunityGroup) {
        changeCount += 1
        if let index = groups.firstIndex(where: { $0.id == group.id }) {
            groups[index] = group
        }
    }
}
