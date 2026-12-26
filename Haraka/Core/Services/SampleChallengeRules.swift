import Foundation

// The rules that both challenge services share: the in-memory `MockChallengeService` and the
// Firestore-backed `FirestoreChallengeService`. They are plain functions, so they can be tested
// without a database.

extension SampleChallenges {

    /// Steps the member's phone "syncs" while the Steps Battle leaderboard is open.
    static let syncedSteps = 3_200

    /// The challenge a draft creates: starts today, the member has accepted, invited friends haven't.
    ///
    /// - Parameters:
    ///   - friends: the friends the draft's `friendIDs` are picked from.
    ///   - groups: the groups its `groupID` is picked from.
    static func makeChallenge(
        from draft: ChallengeDraft, member: Friend,
        friends: [Friend] = SampleChallenges.friends, groups: [FriendGroup] = SampleChallenges.groups,
        id: Challenge.ID = UUID().uuidString, now: Date, calendar: Calendar = .current
    ) -> Challenge {
        // Friends picked one by one, plus the members of an invited group. Nobody is invited twice.
        let group = groups.first { $0.id == draft.groupID }
        let picked = friends.filter { draft.friendIDs.contains($0.id) }
        let pickedIDs = Set(picked.map(\.id))
        let fromGroup = (group?.people ?? []).filter { !pickedIDs.contains($0.id) && $0.id != member.id }
        let invited = (picked + fromGroup)
            .map { ChallengeParticipant(id: $0.id, name: $0.name, hasAccepted: false) }
        let stakes = draft.stakes.trimmingCharacters(in: .whitespacesAndNewlines)
        let habitGoal = draft.habitGoal.trimmingCharacters(in: .whitespacesAndNewlines)

        return Challenge(
            id: id,
            name: draft.trimmedName,
            kind: draft.kind,
            startDate: calendar.startOfDay(for: now),
            durationDays: draft.duration.rawValue,
            stakes: stakes.isEmpty ? nil : stakes,
            habitGoal: draft.kind == .habit && !habitGoal.isEmpty ? habitGoal : nil,
            hostName: member.name,
            invitedGroupName: group?.name,
            participants: [ChallengeParticipant(id: member.id, name: member.name)] + invited,
            hostID: member.id
        )
    }

    /// Most people one challenge invites from a group.
    static let maxGroupInvites = 50

    /// A community group the member can invite: they are in it, and so is at least one other real
    /// member. The sample people in the sample groups have no phone to answer on, so they are left out.
    static func inviteGroup(from group: CommunityGroup, memberID: Friend.ID) -> FriendGroup? {
        guard group.members.contains(where: { $0.id == memberID }) else { return nil }
        let people = group.members
            .filter { $0.id != memberID && !SampleCommunity.sampleMemberIDs.contains($0.id) }
            .prefix(maxGroupInvites)
            .map { Friend(id: $0.id, name: $0.name) }
        guard !people.isEmpty else { return nil }
        return FriendGroup(id: group.id, name: group.name, memberCount: people.count, people: people)
    }

    /// Whether an invited sample friend still has to answer. Real members answer on their own
    /// phone, so only the sample friends are answered on their behalf.
    static func hasFriendRepliesWaiting(in challenge: Challenge) -> Bool {
        challenge.pendingParticipants.contains { pending in
            SampleChallenges.friends.contains { $0.id == pending.id }
        }
    }

    /// The invited sample friends accept and post a first score. Anyone else is left as they are,
    /// so applying it twice changes nothing.
    static func applyingFriendReplies(
        to challenge: Challenge, now: Date, calendar: Calendar = .current
    ) -> Challenge {
        var challenge = challenge
        let today = challenge.dayIndex(at: now, calendar: calendar)
        for index in challenge.participants.indices where !challenge.participants[index].hasAccepted {
            let friendID = challenge.participants[index].id
            guard let friend = SampleChallenges.friends.first(where: { $0.id == friendID }) else { continue }
            let score = switch challenge.kind {
            case .steps: (friend.averageDailySteps ?? 0) * 6 / 10
            case .activeMinutes: (friend.level ?? 0) * 5
            case .workouts, .habit: 1
            }
            challenge.participants[index].hasAccepted = true
            challenge.participants[index].dailyScores = Array(repeating: 0, count: today) + [score]
        }
        return challenge
    }

    /// Adds steps the member's phone newly "synced" to today's score. `nil` when the member has no
    /// score for today to add them to.
    static func addingSyncedSteps(
        _ steps: Int, to challenge: Challenge, memberID: Friend.ID, now: Date, calendar: Calendar = .current
    ) -> Challenge? {
        var challenge = challenge
        let today = challenge.dayIndex(at: now, calendar: calendar)
        guard let index = challenge.participants.firstIndex(where: { $0.id == memberID }),
              challenge.participants[index].dailyScores.indices.contains(today) else { return nil }
        challenge.participants[index].dailyScores[today] += steps
        return challenge
    }

    /// Whether the sample challenges should be (re)added for a member: they never had them, or
    /// nothing is running or coming up any more, which would leave the demo with an empty list.
    static func needsSampleSet(
        existing: [Challenge], hasBeenSeeded: Bool, now: Date, calendar: Calendar = .current
    ) -> Bool {
        guard hasBeenSeeded else { return true }
        return !existing.contains { $0.phase(at: now, calendar: calendar) != .ended }
    }
}
