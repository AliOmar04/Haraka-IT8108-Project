import Foundation
import Testing
@testable import Haraka

// Unit tests for the rules the mock and the Firestore challenge services share
// (`SampleChallengeRules`): creating a challenge, the sample friends' replies, synced steps and
// when the sample set is added. The Firestore calls themselves are checked against the live database.

private enum Fixture {
    static let calendar = Calendar.current
    static let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12)) ?? .now
    static let member = Friend(id: "device-1", name: "Naser", level: 7, averageDailySteps: 8_400)

    static func samples() -> [Challenge] {
        SampleChallenges.challenges(around: now, calendar: calendar, member: member)
    }

    static func draft(friends: Set<Friend.ID> = ["ali"], group: FriendGroup.ID? = nil) -> ChallengeDraft {
        var draft = ChallengeDraft()
        draft.name = "  Office Walk  "
        draft.kind = .steps
        draft.duration = .week
        draft.friendIDs = friends
        draft.groupID = group
        return draft
    }
}

@MainActor
struct MakeChallengeTests {

    @Test func startsTodayWithTheMemberAcceptedAndFriendsPending() {
        let challenge = SampleChallenges.makeChallenge(
            from: Fixture.draft(), member: Fixture.member, now: Fixture.now, calendar: Fixture.calendar
        )

        #expect(challenge.name == "Office Walk")
        #expect(challenge.startDate == Fixture.calendar.startOfDay(for: Fixture.now))
        #expect(challenge.durationDays == 7)
        #expect(challenge.hostName == "Naser")
        #expect(challenge.participant(id: "device-1")?.hasAccepted == true)
        #expect(challenge.participant(id: "ali")?.hasAccepted == false)
    }

    @Test func invitedGroupAddsItsMembersAndNamesTheGroup() {
        let challenge = SampleChallenges.makeChallenge(
            from: Fixture.draft(friends: [], group: "morning-runners"),
            member: Fixture.member, now: Fixture.now, calendar: Fixture.calendar
        )

        #expect(challenge.invitedGroupName == "Morning Runners")
        #expect(challenge.pendingParticipants.map(\.id).sorted() == ["fatima", "mohammed"])
    }

    @Test func realFriendsAndGroupMembersAreInvitedOnceEach() {
        let sara = Friend(id: "uid-sara", name: "Sara")
        let omar = Friend(id: "uid-omar", name: "Omar")
        let group = FriendGroup(id: "g", name: "Walkers", memberCount: 3, people: [sara, omar, Fixture.member])

        let challenge = SampleChallenges.makeChallenge(
            from: Fixture.draft(friends: ["uid-sara"], group: "g"), member: Fixture.member,
            friends: [sara], groups: [group], id: "friends-1", now: Fixture.now
        )

        #expect(challenge.id == "friends-1")
        #expect(challenge.hostID == "device-1")
        #expect(challenge.participants.map(\.id) == ["device-1", "uid-sara", "uid-omar"])
        #expect(!SampleChallenges.hasFriendRepliesWaiting(in: challenge), "Real members answer themselves")
    }

    @Test func aGroupInvitesOnlyItsRealMembers() throws {
        var group = try #require(SampleCommunity.groups(around: Fixture.now, calendar: Fixture.calendar).first)
        group.members.append(GroupMember(id: "uid-me", name: "Me"))
        #expect(SampleChallenges.inviteGroup(from: group, memberID: "uid-me") == nil, "Only sample people so far")

        group.members.append(GroupMember(id: "uid-sara", name: "Sara"))
        #expect(SampleChallenges.inviteGroup(from: group, memberID: "uid-me")?.people.map(\.id) == ["uid-sara"])
        #expect(SampleChallenges.inviteGroup(from: group, memberID: "uid-other") == nil, "Not in the group")
    }

    @Test func challengesSavedBeforeHostsHadAnIDUseTheName() {
        var challenge = SampleChallenges.makeChallenge(from: Fixture.draft(), member: Fixture.member, now: Fixture.now)
        #expect(challenge.isHosted(by: Fixture.member))
        #expect(!challenge.isHosted(by: Friend(id: "uid-2", name: "Naser")), "Same name, another account")

        challenge.hostID = nil
        #expect(challenge.isHosted(by: Fixture.member))
    }

    @Test func goalAndStakesAreKeptOnlyWhenTheyApply() {
        var draft = Fixture.draft()
        draft.stakes = "   "
        draft.habitGoal = "8 glasses daily"
        let steps = SampleChallenges.makeChallenge(from: draft, member: Fixture.member, now: Fixture.now)
        #expect(steps.stakes == nil)
        #expect(steps.habitGoal == nil, "Only habit challenges have a goal")

        draft.kind = .habit
        let habit = SampleChallenges.makeChallenge(from: draft, member: Fixture.member, now: Fixture.now)
        #expect(habit.habitGoal == "8 glasses daily")
    }

    @Test func everyChallengeGetsItsOwnID() {
        let first = SampleChallenges.makeChallenge(from: Fixture.draft(), member: Fixture.member, now: Fixture.now)
        let second = SampleChallenges.makeChallenge(from: Fixture.draft(), member: Fixture.member, now: Fixture.now)

        #expect(first.id != second.id)
    }
}

@MainActor
struct SampleFriendTests {

    @Test func invitedSampleFriendsAcceptAndPostAFirstScore() {
        let created = SampleChallenges.makeChallenge(
            from: Fixture.draft(friends: ["ali", "tariq"]), member: Fixture.member, now: Fixture.now,
            calendar: Fixture.calendar
        )
        #expect(SampleChallenges.hasFriendRepliesWaiting(in: created))

        let replied = SampleChallenges.applyingFriendReplies(to: created, now: Fixture.now, calendar: Fixture.calendar)

        #expect(replied.pendingParticipants.isEmpty)
        #expect(replied.participant(id: "ali")?.total == 7_400 * 6 / 10)
        #expect(replied.participant(id: "device-1")?.dailyScores == [], "The member's own scores are untouched")
        #expect(!SampleChallenges.hasFriendRepliesWaiting(in: replied))
    }

    @Test func applyingRepliesTwiceChangesNothing() {
        let created = SampleChallenges.makeChallenge(from: Fixture.draft(), member: Fixture.member, now: Fixture.now)
        let once = SampleChallenges.applyingFriendReplies(to: created, now: Fixture.now, calendar: Fixture.calendar)
        let twice = SampleChallenges.applyingFriendReplies(to: once, now: Fixture.now, calendar: Fixture.calendar)

        #expect(once == twice)
    }

    @Test func theMembersOwnPendingInvitationIsNotAnsweredForThem() throws {
        // "30-minute workouts": a friend invited the member, who has to answer it themselves.
        let invitation = try #require(Fixture.samples().first { $0.id == "thirty-minute-workouts" })

        #expect(invitation.participant(id: "device-1")?.hasAccepted == false)
        #expect(!SampleChallenges.hasFriendRepliesWaiting(in: invitation))
        #expect(SampleChallenges.applyingFriendReplies(to: invitation, now: Fixture.now, calendar: Fixture.calendar) == invitation)
    }

    @Test func syncedStepsAreAddedToTodaysScore() throws {
        let battle = try #require(Fixture.samples().first { $0.id == SampleChallenges.stepsBattleID })
        let before = try #require(battle.participant(id: "device-1")?.dailyScores)

        let updated = try #require(SampleChallenges.addingSyncedSteps(
            SampleChallenges.syncedSteps, to: battle, memberID: "device-1", now: Fixture.now, calendar: Fixture.calendar
        ))
        let after = try #require(updated.participant(id: "device-1")?.dailyScores)

        #expect(after.last == (before.last ?? 0) + 3_200)
        #expect(Array(after.dropLast()) == Array(before.dropLast()))
    }

    @Test func syncedStepsNeedTheMemberAndADayToAddThemTo() throws {
        let battle = try #require(Fixture.samples().first { $0.id == SampleChallenges.stepsBattleID })

        #expect(SampleChallenges.addingSyncedSteps(100, to: battle, memberID: "someone-else", now: Fixture.now) == nil)

        let created = SampleChallenges.makeChallenge(from: Fixture.draft(), member: Fixture.member, now: Fixture.now)
        #expect(SampleChallenges.addingSyncedSteps(100, to: created, memberID: "device-1", now: Fixture.now) == nil,
                "No score for today yet")
    }
}

@MainActor
struct SampleSetTests {

    @Test func theFirstTimeAddsTheSampleSet() {
        #expect(SampleChallenges.needsSampleSet(existing: [], hasBeenSeeded: false, now: Fixture.now))
    }

    @Test func aMemberWhoStillHasChallengesRunningIsLeftAlone() {
        #expect(!SampleChallenges.needsSampleSet(existing: Fixture.samples(), hasBeenSeeded: true, now: Fixture.now))
    }

    @Test func whenEverythingHasEndedTheSampleSetComesBack() {
        let weeksLater = Fixture.calendar.date(byAdding: .day, value: 60, to: Fixture.now) ?? Fixture.now

        #expect(SampleChallenges.needsSampleSet(existing: Fixture.samples(), hasBeenSeeded: true, now: weeksLater))
    }

    @Test func aMemberWhoClearedEverythingGetsTheSampleSetAgain() {
        #expect(SampleChallenges.needsSampleSet(existing: [], hasBeenSeeded: true, now: Fixture.now))
    }
}
