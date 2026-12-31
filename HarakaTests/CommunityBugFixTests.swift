import Foundation
import Testing
import UIKit
@testable import Haraka

// Unit tests for problems found while testing the Community tab: group posts, slow refreshes,
// comments sent twice, events in the past, late joiners and friends in another time zone.

@MainActor
private enum Fixture {
    static let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12)) ?? .now

    static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        return calendar
    }

    static func date(_ day: Int, _ hour: Int, in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour)) ?? now
    }

    static func challenge(_ kind: ChallengeKind, start: Date, days: Int, _ people: [ChallengeParticipant]) -> Challenge {
        Challenge(id: "friends-test", name: "Test", kind: kind, startDate: start, durationDays: days, hostName: "Me", participants: people)
    }
}

@MainActor
struct CommunityStoreFixTests {

    @Test func aPublicGroupShowsItsPostsToVisitors() async throws {
        let store = CommunityStore(service: MockCommunityService(now: { Fixture.now }), now: { Fixture.now })
        await store.load()
        let group = try #require(store.groups.first { $0.isPublic && !$0.isJoined })
        let privateGroup = try #require(store.groups.first { !$0.isPublic && !$0.isJoined })

        for id in [group.id, privateGroup.id] {
            var draft = PostDraft()
            draft.text = "Hello"
            draft.audience = .group
            draft.groupID = id
            let post = try await store.publish(draft)
            #expect(!store.feed.contains { $0.id == post.id }, "Not in the feed of someone outside the group")
            #expect(store.posts(in: id).contains { $0.id == post.id } == (id == group.id))
        }
    }

    @Test func pastEventsAreNotListed() async throws {
        let store = CommunityStore(service: MockCommunityService(now: { Fixture.now }), now: { Fixture.now })
        await store.load()
        var group = try #require(store.groups.first)
        group.events = [
            GroupEvent(id: "later", title: "Later", startDate: Fixture.now.addingTimeInterval(7_200), difficulty: .easy, goingCount: 0),
            GroupEvent(id: "past", title: "Past", startDate: Fixture.now.addingTimeInterval(-60), difficulty: .easy, goingCount: 0),
            GroupEvent(id: "soon", title: "Soon", startDate: Fixture.now.addingTimeInterval(60), difficulty: .easy, goingCount: 0),
        ]
        #expect(store.upcomingEvents(in: group).map(\.id) == ["soon", "later"])
    }

    @Test func sendingTheSameCommentAgainAddsItOnce() async throws {
        let store = CommunityStore(service: MockCommunityService(now: { Fixture.now }))
        await store.load()
        let post = try #require(store.feed.first)

        try await store.addComment("Nice", id: "one", to: post)
        try await store.addComment("Nice", id: "one", to: post)
        #expect(store.post(id: post.id)?.comments.count == post.comments.count + 1)

        await #expect(throws: CommunityError.commentTooLong) {
            try await store.addComment(String(repeating: "a", count: PostComment.maxLength + 1), to: post)
        }
    }

    @Test func aSlowRefreshKeepsWhatTheMemberDidMeanwhile() async throws {
        let service = SlowCommunityService()
        let store = CommunityStore(service: service, now: { Fixture.now })
        await store.load()
        let post = try #require(store.feed.first)
        let group = try #require(store.suggestedGroups.first)

        // The posts are already read when the member likes one and joins a group.
        service.afterReadingPosts = {
            try? await store.toggleLike(post)
            try? await store.setJoined(true, in: group)
        }
        await store.load()

        #expect(store.post(id: post.id)?.isLikedByMember == true)
        #expect(store.group(id: group.id)?.isJoined == true)
    }

    @Test func aLikeThatCannotBeSavedIsTakenBack() async throws {
        let service = SlowCommunityService()
        let store = CommunityStore(service: service)
        await store.load()
        let post = try #require(store.feed.first)
        service.failsToLike = true

        await #expect(throws: CommunityError.notFound) { try await store.toggleLike(post) }
        #expect(store.post(id: post.id) == post)
    }
}

@MainActor
struct PhotoDisplayTests {

    @Test func theFeedAsksCloudinaryForASmallerCopy() throws {
        let photo = try #require(URL(string: "https://res.cloudinary.com/demo/image/upload/v1/haraka/a.jpg"))
        #expect(PostPhoto.feedAddress(of: photo).absoluteString
            == "https://res.cloudinary.com/demo/image/upload/c_limit,w_1080,h_1080,f_jpg/v1/haraka/a.jpg")

        let elsewhere = try #require(URL(string: "https://example.com/image/upload/a.jpg"))
        #expect(PostPhoto.feedAddress(of: elsewhere) == elsewhere)
    }

    /// The feed's copy is smaller but keeps the whole photo's shape; full screen is the original.
    @Test func theFeedCopyIsSmallerAndNotCropped() async throws {
        let posts = SampleCommunity.photoPosts(around: Fixture.now)
        let wide = PostPhoto.stored(posts[2].photos[2])

        let small = try #require(await wide.image(isFullSize: false))
        #expect(small.size.width * small.scale == 1_080)
        #expect(abs(small.size.width / small.size.height - 1_600 / 700) < 0.01)

        let full = try #require(await wide.image(isFullSize: true))
        #expect(full.size.width * full.scale == 1_600)

        #expect(await PostPhoto.stored(Data([1, 2])).image(isFullSize: false) == nil)
    }

    /// Cloudinary can answer with a PNG that has a colour table, which iOS can show but not prepare.
    @Test func aPictureWithAColourTableIsShown() async throws {
        let png = try #require(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAACgAAAAoCAMAAAC7IEhfAAAABlBMVEUAgID////5Zpl0AAAAI0lEQVR42mNggANGOMAvNqqQPgpHA2WwKhwNqNE8M6qQJIUACX4DITurmbsAAAAASUVORK5CYII="))
        #expect(await PostPhoto.stored(png).image(isFullSize: false)?.size == CGSize(width: 40, height: 40))
        #expect(await PostPhoto.stored(png).image(isFullSize: true) != nil)
    }
}

@MainActor
struct ChallengeFixTests {

    @Test func aLateFriendDoesNotBreakTheTeamStreak() throws {
        let calendar = Fixture.calendar("Asia/Bahrain")
        let start = Fixture.date(1, 0, in: calendar)
        let dayTwo = Fixture.date(2, 12, in: calendar)
        var challenge = Fixture.challenge(.habit, start: start, days: 7, [
            ChallengeParticipant(id: "me", name: "Me", dailyScores: [1]),
            ChallengeParticipant(id: "ali", name: "Ali", hasAccepted: false),
        ])
        #expect(challenge.teamDaysMet(at: dayTwo, calendar: calendar) == 1)

        challenge.accept(memberID: "ali", at: dayTwo, calendar: calendar)
        #expect(challenge.participant(id: "ali")?.joinedDay == 1)
        #expect(challenge.teamDaysMet(at: dayTwo, calendar: calendar) == 1, "Ali wasn't in it on day one")

        // From the day they joined, everyone counts.
        challenge.participants[0].dailyScores = [1, 1]
        #expect(challenge.teamDaysMet(at: dayTwo, calendar: calendar) == 1)
        challenge.participants[1].dailyScores = [0, 1]
        #expect(challenge.teamDaysMet(at: dayTwo, calendar: calendar) == 2)
    }

    /// Made in Bahrain, opened an hour east and three hours west of it.
    @Test(arguments: ["Asia/Bahrain", "Asia/Dubai", "Europe/London"])
    func theDayIsRightInEveryTimeZone(zone: String) {
        let start = Fixture.date(1, 0, in: Fixture.calendar("Asia/Bahrain"))
        let here = Fixture.calendar(zone)
        let challenge = Fixture.challenge(.steps, start: start, days: 3, [])

        for day in 1...3 {
            for hour in [0, 12, 23] {
                let time = Fixture.date(day, hour, in: here)
                #expect(challenge.phase(at: time, calendar: here) == .active)
                #expect(challenge.dayIndex(at: time, calendar: here) == day - 1)
            }
            #expect(here.component(.day, from: challenge.date(ofDay: day - 1, calendar: here)) == day)
        }
        #expect(challenge.phase(at: Fixture.date(4, 0, in: here), calendar: here) == .ended)
    }

    /// Ended yesterday: a workout from the last day still counts. Ended last week: it is final.
    @Test(arguments: [(3, 1), (10, 0)])
    func aWorkoutFromTheLastDayCountsTheNextMorning(startedDaysAgo: Int, expected: Int) async throws {
        let calendar = Calendar.current
        let start = try #require(calendar.date(byAdding: .day, value: -startedDaysAgo, to: calendar.startOfDay(for: Fixture.now)))
        let service = OneChallengeService(Fixture.challenge(.workouts, start: start, days: 3, [
            ChallengeParticipant(id: "me", name: "Me"), ChallengeParticipant(id: "ali", name: "Ali", dailyScores: [0, 1]),
        ]))
        let store = ChallengeStore(service: service, now: { Fixture.now })
        await store.load()
        #expect(store.challenges.count == 1, "Shown although the friends couldn't be loaded")
        #expect(!store.didFailToLoad)

        await store.recordActivity([CompletedWorkout(
            name: "Run", kind: .outdoorRun, startedAt: start.addingTimeInterval(2 * 24 * 3_600 + 20 * 3_600),
            duration: 1_800, calories: 200, exercises: [], personalRecords: []
        )])

        #expect(store.challenges.first?.participant(id: "me")?.total == expected)
        #expect(store.rankChange == nil, "The rank message is for an open leaderboard")
    }

    @Test func aTeamChallengeIsNotAWin() {
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .day, value: -10, to: calendar.startOfDay(for: Fixture.now)) ?? Fixture.now
        func wins(_ kind: ChallengeKind) -> Int {
            ActivityStats(
                workouts: [], habits: [], activitiesJoined: 0,
                challenges: [Fixture.challenge(kind, start: start, days: 3, [
                    ChallengeParticipant(id: "me", name: "Me", dailyScores: [1, 1]),
                    ChallengeParticipant(id: "ali", name: "Ali", dailyScores: [1]),
                ])],
                memberID: "me", now: Fixture.now
            ).challengesWon
        }
        #expect(wins(.steps) == 1)
        #expect(wins(.habit) == 0)
    }

    @Test func oneStepIsSingular() {
        #expect(ChallengeFormat.score(1, .steps) == "1 step")
        #expect(ChallengeFormat.score(2, .steps) == "2 steps")
    }
}

/// The sample service, with a pause after reading the posts and likes that can fail.
@MainActor
private final class SlowCommunityService: CommunityService {
    private let sample = MockCommunityService(now: { Fixture.now })
    var afterReadingPosts: (() async -> Void)?
    var failsToLike = false

    var memberID: String { sample.memberID }
    var memberName: String { sample.memberName }

    func posts() async throws -> [CommunityPost] {
        let posts = try await sample.posts()
        let action = afterReadingPosts
        afterReadingPosts = nil
        await action?()
        return posts
    }
    func setLiked(_ liked: Bool, postID: CommunityPost.ID) async throws -> CommunityPost {
        if failsToLike { throw CommunityError.notFound }
        return try await sample.setLiked(liked, postID: postID)
    }

    func groups() async throws -> [CommunityGroup] { try await sample.groups() }
    func publish(_ draft: PostDraft) async throws -> CommunityPost { try await sample.publish(draft) }
    func publish(_ post: CommunityPost) async throws -> CommunityPost { try await sample.publish(post) }
    func editText(_ text: String, postID: CommunityPost.ID) async throws -> CommunityPost {
        try await sample.editText(text, postID: postID)
    }
    func delete(postID: CommunityPost.ID) async throws { try await sample.delete(postID: postID) }
    func addComment(_ text: String, id: PostComment.ID, to postID: CommunityPost.ID) async throws -> CommunityPost {
        try await sample.addComment(text, id: id, to: postID)
    }
    func createGroup(_ draft: GroupDraft) async throws -> CommunityGroup { try await sample.createGroup(draft) }
    func deleteGroup(_ groupID: CommunityGroup.ID) async throws { try await sample.deleteGroup(groupID) }
    func setJoined(_ joined: Bool, groupID: CommunityGroup.ID) async throws -> CommunityGroup {
        try await sample.setJoined(joined, groupID: groupID)
    }
    func setGoing(_ going: Bool, eventID: GroupEvent.ID, groupID: CommunityGroup.ID) async throws -> CommunityGroup {
        try await sample.setGoing(going, eventID: eventID, groupID: groupID)
    }
    func report(_ target: CommunityReport.Target, reason: String) async throws {
        try await sample.report(target, reason: reason)
    }
    func reportedPostIDs() async throws -> Set<CommunityPost.ID> { try await sample.reportedPostIDs() }
}

/// One challenge, and friends that can't be loaded.
@MainActor
private final class OneChallengeService: ChallengeService {
    let member = Friend(id: "me", name: "Me")
    private var challenge: Challenge

    init(_ challenge: Challenge) { self.challenge = challenge }

    func challenges() async throws -> [Challenge] { [challenge] }
    func friends() async throws -> [Friend] { throw DeadlineError() }
    func friendGroups() async throws -> [FriendGroup] { throw DeadlineError() }
    func record(_ dailyScores: [Int], for challengeID: Challenge.ID) async throws -> Challenge {
        challenge.participants[0].dailyScores = dailyScores
        return challenge
    }
    func create(_ draft: ChallengeDraft) async throws -> Challenge { throw ChallengeError.invalidDraft }
    func accept(_ challengeID: Challenge.ID) async throws -> Challenge { challenge }
    func decline(_ challengeID: Challenge.ID) async throws {}
    func leave(_ challengeID: Challenge.ID) async throws {}
    func cancel(_ challengeID: Challenge.ID) async throws {}
    func sendCheer(to challengeID: Challenge.ID) async throws {}
    func liveUpdates(for challengeID: Challenge.ID) -> AsyncStream<Challenge?> { AsyncStream { $0.finish() } }
}

@MainActor
struct ChatFixTests {

    /// Another message can arrive in the same update as the member's own.
    @Test func aMessageArrivingTogetherWithMyOwnIsMarkedRead() async {
        let service = ScriptedChatService()
        let room = ChatRoomStore(target: .challenge(id: "c", name: "Walk"), service: service, now: { Fixture.now })
        let running = Task { await room.run() }
        defer { running.cancel() }

        service.show([service.message("1", from: "ali")])
        await wait(until: { service.readCount == 1 })
        #expect(service.readCount == 1)

        service.show([service.message("1", from: "ali"), service.message("2", from: "ali"), service.message("3", from: "me")])
        await wait(until: { service.readCount == 2 })
        #expect(service.readCount == 2)
    }

    @Test func aMessageThatFailsIsKeptWithTheNextOne() async {
        let service = ScriptedChatService()
        let room = ChatRoomStore(target: .challenge(id: "c", name: "Walk"), service: service, now: { Fixture.now })
        service.whileSending = { room.draft = "second" }

        room.draft = "first"
        await room.sendDraft()

        #expect(room.draft == "first\nsecond")
        #expect(room.errorMessage != nil)
    }

    private func wait(until condition: () -> Bool) async {
        for _ in 0..<100 where !condition() { try? await Task.sleep(for: .milliseconds(20)) }
    }
}

/// A chat whose messages the test decides, and where sending fails.
@MainActor
private final class ScriptedChatService: ChatService {
    let memberID = "me"
    let memberName = "Me"
    private(set) var readCount = 0
    var whileSending: (() -> Void)?
    private let stream = AsyncStream<[ChatMessage]>.makeStream()

    func message(_ id: String, from sender: String) -> ChatMessage {
        ChatMessage(id: id, senderID: sender, senderName: sender, text: id, createdAt: Fixture.now)
    }
    func show(_ messages: [ChatMessage]) { stream.continuation.yield(messages) }

    func messages(in chatID: String) -> AsyncStream<[ChatMessage]> { stream.stream }
    func markRead(_ chatID: String) async throws { readCount += 1 }
    func send(_ content: ChatContent, in chatID: String) async throws {
        whileSending?()
        throw DeadlineError()
    }
    func open(_ target: ChatTarget) async throws -> ChatConversation {
        ChatConversation(
            id: target.id, kind: .challenge, title: "Walk", memberIDs: ["me", "ali"],
            memberNames: ["me": "Me", "ali": "Ali"], createdAt: Fixture.now
        )
    }

    func conversations() -> AsyncStream<[ChatConversation]> { AsyncStream { $0.finish() } }
    func conversation(id chatID: String) -> AsyncStream<ChatConversation> { AsyncStream { $0.finish() } }
    func presence(in chatID: String) -> AsyncStream<[ChatPresence]> { AsyncStream { $0.finish() } }
    func searchPeople(_ term: String) async throws -> [ChatPerson] { [] }
    func startDirectChat(with person: ChatPerson) async throws -> ChatConversation { throw DeadlineError() }
    func startGroupChat(title: String, with people: [ChatPerson]) async throws -> ChatConversation { throw DeadlineError() }
    func addPerson(_ person: ChatPerson, to chatID: String) async throws {}
    func removePerson(_ person: ChatPerson, from chatID: String) async throws {}
    func vote(for optionID: PollOption.ID, on messageID: ChatMessage.ID, in chatID: String) async throws {}
    func updatePresence(in chatID: String, typing: Bool) async {}
    func leave(_ chatID: String) async {}
    func leaveMembership(of chatID: String) async {}
    func close(_ chatID: String) async {}
    func setPinned(_ text: String?, in chatID: String) async throws {}
    func remove(messageID: ChatMessage.ID, in chatID: String) async throws {}
    func report(messageID: ChatMessage.ID, in chatID: String, reason: String) async throws {}
}
