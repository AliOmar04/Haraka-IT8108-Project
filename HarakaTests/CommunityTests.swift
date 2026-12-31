import Foundation
import Testing
@testable import Haraka

// Unit tests for Feature 11 · Community Groups & Progress Feed: the feed, likes and comments,
// reporting, the composer's rules, groups and events, and posts made from shared workouts.

/// A fixed clock and stores that use it.
@MainActor
private enum Fixture {
    static let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12)) ?? .now

    static func service() -> MockCommunityService {
        MockCommunityService(now: { now })
    }

    static func store() async -> CommunityStore {
        let store = CommunityStore(service: service(), now: { now })
        await store.load()
        return store
    }

    static func workout(shared: Bool, record: Bool = false) -> CompletedWorkout {
        CompletedWorkout(
            name: "Upper Body A", kind: .strength, startedAt: now.addingTimeInterval(-600), duration: 42 * 60,
            calories: 312, exercises: [],
            personalRecords: record ? [PersonalRecord(exerciseName: "Bench", weight: 40, reps: 5)] : [],
            isSharedToCommunity: shared
        )
    }
}

@MainActor
struct CommunityFeedTests {

    @Test func feedIsNewestFirst() async {
        let store = await Fixture.store()
        let dates = store.feed.map(\.createdAt)

        #expect(!dates.isEmpty)
        #expect(dates == dates.sorted(by: >))
    }

    @Test func feedHidesPostsForGroupsTheMemberHasNotJoined() async throws {
        let store = await Fixture.store()
        let group = try #require(store.suggestedGroups.first)
        var draft = PostDraft()
        draft.text = "Hello"
        draft.audience = .group
        draft.groupID = group.id
        // The service accepts the post, but this member isn't in the group, so it isn't in their feed.
        let post = try await store.publish(draft)

        #expect(!store.feed.contains { $0.id == post.id })
    }

    @Test func likeAddsOneAndUnlikeTakesItBack() async throws {
        let store = await Fixture.store()
        let post = try #require(store.feed.first)

        try await store.toggleLike(post)
        #expect(store.post(id: post.id)?.likeCount == post.likeCount + 1)
        #expect(store.post(id: post.id)?.isLikedByMember == true)

        try await store.toggleLike(post)
        #expect(store.post(id: post.id)?.likeCount == post.likeCount)
        #expect(store.post(id: post.id)?.isLikedByMember == false)
    }

    @Test func commentsAreCountedAndEmptyOnesRejected() async throws {
        let store = await Fixture.store()
        let post = try #require(store.feed.first)

        try await store.addComment("  Great work!  ", to: post)
        let updated = try #require(store.post(id: post.id))
        #expect(updated.commentCount == post.commentCount + 1)
        #expect(updated.comments.last?.text == "Great work!")

        await #expect(throws: CommunityError.emptyComment) {
            try await store.addComment("   ", to: post)
        }
    }

    @Test func reportedPostLeavesTheFeedAndReachesModeration() async throws {
        let service = Fixture.service()
        let store = CommunityStore(service: service, now: { Fixture.now })
        await store.load()
        let post = try #require(store.feed.first { !store.isOwnPost($0) })

        try await store.report(post)

        #expect(!store.feed.contains { $0.id == post.id })
        #expect(service.reports.map(\.target) == [.post(post.id)])
    }

    @Test func memberCanDeleteOwnPostOnly() async throws {
        let store = await Fixture.store()
        var draft = PostDraft()
        draft.text = "My own post"
        draft.audience = .everyone
        let mine = try await store.publish(draft)
        let theirs = try #require(store.feed.first { !store.isOwnPost($0) })

        #expect(store.isOwnPost(mine))
        #expect(!store.isOwnPost(theirs))

        try await store.delete(mine)
        #expect(store.post(id: mine.id) == nil)
    }

    @Test func feedHidesPostsOfAPrivateGroupUntilJoined() async throws {
        let store = await Fixture.store()
        let group = try #require(store.groups.first { !$0.isPublic })
        let privatePosts = store.posts.filter { $0.groupID == group.id }
        #expect(!privatePosts.isEmpty)
        #expect(privatePosts.allSatisfy { post in !store.feed.contains { $0.id == post.id } })

        try await store.setJoined(true, in: group)

        #expect(privatePosts.allSatisfy { post in store.feed.contains { $0.id == post.id } })
    }

    @Test func formatsHowLongAgoAPostWas() {
        let now = Fixture.now
        #expect(CommunityFormat.age(of: now.addingTimeInterval(-30), now: now) == "Just now")
        #expect(CommunityFormat.age(of: now.addingTimeInterval(-5 * 60), now: now) == "5 min")
        #expect(CommunityFormat.age(of: now.addingTimeInterval(-2 * 3_600), now: now) == "2 h")
        #expect(CommunityFormat.age(of: now.addingTimeInterval(-3 * 86_400), now: now) == "3 d")
    }
}

@MainActor
struct CreatePostTests {

    @Test func aNewPostIsForEveryoneUnlessTheMemberChangesIt() async throws {
        let store = await Fixture.store()
        var draft = PostDraft()
        draft.text = "Morning run done"

        let post = try await store.publish(draft)

        #expect(post.audience == .everyone)
        #expect(SampleCommunity.isVisible(post, to: "anotherAccount"), "Other members see it")
    }

    @Test func draftNeedsContentAndAGroupWhenPostingToOne() {
        var draft = PostDraft()
        #expect(!draft.isValid)

        draft.text = "   "
        #expect(!draft.isValid, "Spaces alone are not a post")

        draft.text = "Morning run done"
        #expect(draft.isValid)

        draft.audience = .group
        #expect(!draft.isValid, "A group post needs a group")
        draft.groupID = "morning-runners"
        #expect(draft.isValid)
    }

    @Test func aWorkoutAlonePostsAndTooMuchTextDoesNot() {
        var draft = PostDraft()
        draft.attachment = WorkoutAttachment(name: "Run", kind: .outdoorRun, minutes: 30, calories: 250)
        #expect(draft.isValid)

        draft.text = String(repeating: "a", count: PostDraft.maxLength + 1)
        #expect(!draft.isValid)
    }

    @Test func publishedPostIsFirstInTheFeedAndTrimmed() async throws {
        let store = await Fixture.store()
        var draft = PostDraft()
        draft.text = "  Leg day!  "
        draft.audience = .everyone

        let post = try await store.publish(draft)

        #expect(store.feed.first?.id == post.id)
        #expect(post.text == "Leg day!")
        #expect(post.authorName == store.memberName)
    }

    @Test func postingTheSameDraftAgainDoesNotMakeASecondPost() async throws {
        let store = await Fixture.store()
        var draft = PostDraft()
        draft.text = "Leg day!"

        let first = try await store.publish(draft)
        let second = try await store.publish(draft)

        #expect(first.id == second.id)
        #expect(store.feed.filter { $0.id == first.id }.count == 1)
        #expect(PostDraft().id != draft.id, "A new draft is a new post")
    }

    @Test func invalidDraftIsRejected() async {
        let store = await Fixture.store()

        await #expect(throws: CommunityError.invalidDraft) {
            try await store.publish(PostDraft())
        }
    }

    @Test func postingToAJoinedGroupShowsOnItsPage() async throws {
        let store = await Fixture.store()
        let group = try #require(store.joinedGroups.first)
        var draft = PostDraft()
        draft.text = "See you Saturday"
        draft.audience = .group
        draft.groupID = group.id

        let post = try await store.publish(draft)

        #expect(post.groupName == group.name)
        #expect(store.posts(in: group.id).contains { $0.id == post.id })
    }
}

@MainActor
struct CommunityGroupTests {

    @Test func joiningAndLeavingMovesTheMemberCount() async throws {
        let store = await Fixture.store()
        let group = try #require(store.suggestedGroups.first)

        try await store.setJoined(true, in: group)
        #expect(store.group(id: group.id)?.isJoined == true)
        #expect(store.group(id: group.id)?.memberCount == group.memberCount + 1)

        try await store.setJoined(false, in: group)
        #expect(store.group(id: group.id)?.memberCount == group.memberCount)
    }

    @Test func membersListFollowsTheMemberInAndOut() async throws {
        let store = await Fixture.store()
        let group = try #require(store.suggestedGroups.first)
        let member = store.memberID

        try await store.setJoined(true, in: group)
        #expect(store.group(id: group.id)?.members.contains { $0.id == member } == true)

        try await store.setJoined(false, in: group)
        #expect(store.group(id: group.id)?.members.contains { $0.id == member } == false)

        // Leaving the group the member started in removes them from it too.
        let own = try #require(store.joinedGroups.first)
        try await store.setJoined(false, in: own)
        #expect(store.group(id: own.id)?.members.contains { $0.id == member } == false)
    }

    @Test func joiningTwiceCountsTheMemberOnce() async throws {
        let store = await Fixture.store()
        let group = try #require(store.suggestedGroups.first)

        try await store.setJoined(true, in: group)
        try await store.setJoined(true, in: group)

        #expect(store.group(id: group.id)?.memberCount == group.memberCount + 1)
    }

    @Test func eventsOnlyTakeMembersAndLeavingDropsThePlace() async throws {
        let store = await Fixture.store()
        let outsider = try #require(store.suggestedGroups.first)
        let outsiderEvent = try #require(outsider.events.first)

        try await store.setGoing(true, to: outsiderEvent, in: outsider)
        #expect(store.group(id: outsider.id)?.events.first?.isMemberGoing == false, "Not a member yet")

        let member = try #require(store.joinedGroups.first)
        let event = try #require(member.events.first { !$0.isMemberGoing })
        try await store.setGoing(true, to: event, in: member)
        let going = try #require(store.group(id: member.id)?.events.first { $0.id == event.id })
        #expect(going.isMemberGoing)
        #expect(going.goingCount == event.goingCount + 1)

        try await store.setJoined(false, in: member)
        let left = try #require(store.group(id: member.id)?.events.first { $0.id == event.id })
        #expect(!left.isMemberGoing)
        #expect(left.goingCount == event.goingCount)
    }

    @Test func privateGroupsHideTheirContentUntilJoined() async throws {
        let store = await Fixture.store()
        let group = try #require(store.groups.first { !$0.isPublic })

        #expect(!store.canSeeContent(of: group))
        try await store.setJoined(true, in: group)
        let joined = try #require(store.group(id: group.id))
        #expect(store.canSeeContent(of: joined))
    }

    @Test func suggestionsAreGroupsTheMemberHasNotJoined() async {
        let store = await Fixture.store()

        #expect(store.suggestedGroups.allSatisfy { !$0.isJoined })
        #expect(store.joinedGroups.allSatisfy { $0.isJoined })
        #expect(store.suggestedGroups.first?.isPublic == true, "Public groups are suggested first")
    }

    @Test func reportingAGroupReachesModeration() async throws {
        let service = Fixture.service()
        let store = CommunityStore(service: service, now: { Fixture.now })
        await store.load()
        let group = try #require(store.groups.first)

        try await store.report(group)

        #expect(service.reports.map(\.target) == [.group(group.id)])
    }
}

@MainActor
struct SharedWorkoutPostTests {

    @Test func sharedWorkoutBecomesAnAchievementPostOnce() async throws {
        let store = await Fixture.store()
        let workout = Fixture.workout(shared: true, record: true)

        await store.publishSharedWorkouts([workout])
        await store.publishSharedWorkouts([workout])

        let posts = store.feed.filter { $0.id == "workout-\(workout.id.uuidString)" }
        let post = try #require(posts.first)
        #expect(posts.count == 1)
        #expect(post.isAchievement)
        #expect(post.attachment?.minutes == 42)
        #expect(post.attachment?.personalRecord == "Bench 40 kg")
    }

    @Test func deletedWorkoutPostIsNotCreatedAgain() async throws {
        let store = await Fixture.store()
        let workout = Fixture.workout(shared: true)
        await store.publishSharedWorkouts([workout])
        let post = try #require(store.post(id: "workout-\(workout.id.uuidString)"))

        try await store.delete(post)
        await store.publishSharedWorkouts([workout])

        #expect(store.post(id: post.id) == nil)
    }

    @Test func unsharedWorkoutIsNotPosted() async {
        let store = await Fixture.store()
        let before = store.posts.count

        await store.publishSharedWorkouts([Fixture.workout(shared: false)])

        #expect(store.posts.count == before)
    }

    @Test func sharingStopsWhenAnotherAccountSignsInHalfway() async {
        let service = SwitchingAccountService()
        let store = CommunityStore(service: service, now: { Fixture.now })

        await store.publishSharedWorkouts([Fixture.workout(shared: true), Fixture.workout(shared: true)])

        // The first one belongs to A. B signed in while it was being saved, so the second isn't sent.
        #expect(service.published.map(\.authorID) == ["A"])
    }

    @Test func attachmentSummarisesTheWorkout() {
        let attachment = CommunityStore.attachment(for: Fixture.workout(shared: false, record: true))

        #expect(CommunityFormat.workoutDetails(attachment) == "42 min · 312 kcal · PR: Bench 40 kg")
    }
}

/// Account A is signed in until the first post is saved, then account B.
@MainActor
private final class SwitchingAccountService: CommunityService {
    private(set) var memberID = "A"
    var memberName: String { memberID }
    private(set) var published: [CommunityPost] = []

    func publish(_ post: CommunityPost) async throws -> CommunityPost {
        published.append(post)
        memberID = "B"
        return post
    }

    func posts() async throws -> [CommunityPost] { [] }
    func groups() async throws -> [CommunityGroup] { [] }
    func reportedPostIDs() async throws -> Set<CommunityPost.ID> { [] }
    func report(_ target: CommunityReport.Target, reason: String) async throws {}
    func delete(postID: CommunityPost.ID) async throws {}
    func deleteGroup(_ groupID: CommunityGroup.ID) async throws {}

    // Not used by the test.
    func publish(_ draft: PostDraft) async throws -> CommunityPost { throw CommunityError.notFound }
    func editText(_ text: String, postID: CommunityPost.ID) async throws -> CommunityPost {
        throw CommunityError.notFound
    }
    func createGroup(_ draft: GroupDraft) async throws -> CommunityGroup { throw CommunityError.notFound }
    func setLiked(_ liked: Bool, postID: CommunityPost.ID) async throws -> CommunityPost {
        throw CommunityError.notFound
    }
    func addComment(_ text: String, id: PostComment.ID, to postID: CommunityPost.ID) async throws -> CommunityPost {
        throw CommunityError.notFound
    }
    func setJoined(_ joined: Bool, groupID: CommunityGroup.ID) async throws -> CommunityGroup {
        throw CommunityError.notFound
    }
    func setGoing(
        _ going: Bool, eventID: GroupEvent.ID, groupID: CommunityGroup.ID
    ) async throws -> CommunityGroup {
        throw CommunityError.notFound
    }
}
