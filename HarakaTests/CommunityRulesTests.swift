import Foundation
import Testing
@testable import Haraka

// Unit tests for the rules the Firestore community service uses (`SampleCommunityRules`): when the
// sample posts and events are added again, dated event ids, and who may see which post. The
// Firestore calls themselves are checked against the live database.

private enum Fixture {
    static let calendar = Calendar.current
    static let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12)) ?? .now

    static func hours(_ hours: Double) -> Date { now.addingTimeInterval(hours * 3_600) }

    static func post(
        _ id: String, by author: String = "someone", age: Double = 1, audience: PostAudience = .everyone
    ) -> CommunityPost {
        CommunityPost(
            id: id, authorID: author, authorName: author, createdAt: hours(-age), text: "Hello",
            likeCount: 0, audience: audience
        )
    }
}

struct SamplePostRuleTests {

    @Test func samplePostsAreAddedWhenMissing() {
        #expect(SampleCommunity.needsSamplePosts(existing: [], now: Fixture.now))
        #expect(SampleCommunity.needsSamplePosts(existing: [Fixture.post("written-by-a-member")], now: Fixture.now),
                "A member's own post is not a sample post")
    }

    @Test func freshSamplePostsAreLeftAlone() {
        let sample = SampleCommunity.posts(around: Fixture.now)

        #expect(!SampleCommunity.needsSamplePosts(existing: sample, now: Fixture.now))
    }

    @Test func staleSamplePostsAreAddedAgainOnceAllAreOld() {
        let sample = SampleCommunity.posts(around: Fixture.now)
        let dayAfter = Fixture.hours(24)
        let twoDaysAfter = Fixture.hours(48)

        #expect(!SampleCommunity.needsSamplePosts(existing: sample, now: dayAfter), "Newest is about 25 hours old")
        #expect(SampleCommunity.needsSamplePosts(existing: sample, now: twoDaysAfter))
    }

    @Test func aRecentPostByAMemberDoesNotKeepOldSamplePostsAlive() {
        let old = SampleCommunity.posts(around: Fixture.hours(-72))
        let mine = Fixture.post("mine", by: "device-1", age: 0.5)

        #expect(SampleCommunity.needsSamplePosts(existing: old + [mine], now: Fixture.now))
    }
}

struct SampleGroupRuleTests {

    @Test func storedEventIDsIncludeTheirDate() throws {
        let groups = SampleCommunity.storedGroups(around: Fixture.now, calendar: Fixture.calendar)
        let event = try #require(groups.first?.events.first)
        let parts = Fixture.calendar.dateComponents([.year, .month, .day], from: event.startDate)
        let expected = String(format: "%04d%02d%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)

        #expect(event.id.hasSuffix("-\(expected)"))
    }

    @Test func eventsOnADifferentDayGetADifferentID() throws {
        let now = SampleCommunity.storedGroups(around: Fixture.now, calendar: Fixture.calendar)
        let later = SampleCommunity.storedGroups(around: Fixture.hours(24 * 14), calendar: Fixture.calendar)
        let first = try #require(now.first?.events.first)
        let second = try #require(later.first?.events.first)

        #expect(first.id != second.id, "A new set must not inherit the old set's \"going\" records")
    }

    @Test func groupsWithNoEventLeftGetNewEvents() {
        var groups = SampleCommunity.storedGroups(around: Fixture.now, calendar: Fixture.calendar)
        #expect(SampleCommunity.groupsNeedingNewEvents(in: groups, now: Fixture.now).isEmpty)

        let weeksLater = Fixture.hours(24 * 30)
        let needing = SampleCommunity.groupsNeedingNewEvents(in: groups, now: weeksLater)
        #expect(Set(needing) == Set(groups.map(\.id)))

        // One group with an upcoming event keeps its events.
        groups[0].events[0].startDate = weeksLater.addingTimeInterval(3_600)
        #expect(!SampleCommunity.groupsNeedingNewEvents(in: groups, now: weeksLater).contains(groups[0].id))
    }

    @Test func missingSampleGroupsAreFoundAndMembersGroupsAreIgnored() {
        let stored = SampleCommunity.storedGroups(around: Fixture.now, calendar: Fixture.calendar)
        #expect(SampleCommunity.missingSampleGroups(in: []).count == stored.count)
        #expect(SampleCommunity.missingSampleGroups(in: stored).isEmpty)
        #expect(SampleCommunity.missingSampleGroups(in: Array(stored.dropFirst())) == [stored[0].id])
    }

    @Test func storedGroupsDoNotListTheSampleMemberTwice() {
        let stored = SampleCommunity.storedGroups(around: Fixture.now, calendar: Fixture.calendar)

        #expect(stored.allSatisfy { group in !group.members.contains { $0.id == "mock-member" } })
    }

    @Test func aGroupMembersMadeIsNotRenewed() {
        let mine = CommunityGroup(
            id: "made-by-a-member", name: "Mine", isPublic: true, memberCount: 1, location: "Manama",
            about: "", rules: [], isJoined: true, events: [], members: []
        )

        #expect(SampleCommunity.groupsNeedingNewEvents(in: [mine], now: Fixture.now).isEmpty)
    }
}

struct PostVisibilityTests {

    @Test func everyonePostsAreVisibleToAll() {
        #expect(SampleCommunity.isVisible(Fixture.post("p", by: "device-2", audience: .everyone), to: "device-1"))
    }

    @Test func friendsPostsOfOtherPhonesAreHiddenButOwnAndSampleOnesShow() {
        #expect(!SampleCommunity.isVisible(Fixture.post("p", by: "device-2", audience: .friends), to: "device-1"))
        #expect(SampleCommunity.isVisible(Fixture.post("p", by: "device-1", audience: .friends), to: "device-1"))
        #expect(SampleCommunity.isVisible(Fixture.post("p", by: "ahmed", audience: .friends), to: "device-1"))
    }

    @Test func groupPostsAreLeftToTheGroupMembershipCheck() {
        // The store hides them for members who haven't joined; the service doesn't hide them.
        #expect(SampleCommunity.isVisible(Fixture.post("p", by: "device-2", audience: .group), to: "device-1"))
    }

    @Test func deviceIDsStartWithThePrefix() {
        let defaults = UserDefaults(suiteName: "CommunityRulesTests-\(UUID().uuidString)") ?? .standard

        #expect(DeviceMemberID.current(defaults: defaults).hasPrefix(DeviceMemberID.prefix))
    }
}
