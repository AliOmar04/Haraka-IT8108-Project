import Foundation
import Observation

/// The filter chips on Screen 10.1.
enum ChallengeFilter: String, CaseIterable, Identifiable, Hashable, Sendable {
    case active
    case invites
    case completed

    var id: Self { self }
}

/// The member's rank moved, for the toast on Screen 10.3.
struct RankChange: Equatable, Sendable {
    var challengeID: Challenge.ID
    var previousRank: Int
    var rank: Int
    /// The person directly ahead and how far ahead they are, or `nil` when the member leads.
    var aheadName: String?
    var gap: Int

    var movedUp: Bool { rank < previousRank }
}

/// Shared challenge data. Created once in `HarakaApp` and injected with `.environment(_:)`, like
/// `WorkoutStore`, so the list, the leaderboard and (later) the challenge chat stay in step.
@Observable
final class ChallengeStore {
    private(set) var challenges: [Challenge] = []
    private(set) var friends: [Friend] = []
    private(set) var groups: [FriendGroup] = []
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false
    /// The latest rank change, until the toast has been shown.
    private(set) var rankChange: RankChange?

    @ObservationIgnored private let service: any ChallengeService
    @ObservationIgnored private let clock: () -> Date

    init(service: any ChallengeService = MockChallengeService(), now: @escaping () -> Date = { .now }) {
        self.service = service
        self.clock = now
    }

    var now: Date { clock() }

    var member: Friend { service.member }

    func load() async {
        do {
            challenges = try await service.challenges()
            friends = try await service.friends()
            groups = try await service.friendGroups()
            didFailToLoad = false
        } catch {
            // A failed refresh keeps what is already on screen.
            if !hasLoaded { didFailToLoad = true }
        }
        hasLoaded = true
    }

    /// Who can be invited, after the member added a friend while making a challenge.
    func loadFriends() async {
        if let latest = try? await service.friends() { friends = latest }
    }

    func challenge(id: Challenge.ID) -> Challenge? {
        challenges.first { $0.id == id }
    }

    func isInvitation(_ challenge: Challenge) -> Bool {
        challenge.participant(id: member.id)?.hasAccepted == false
    }

    func isHost(of challenge: Challenge) -> Bool {
        challenge.isHosted(by: member)
    }

    /// Whether the member may leave (or, as the host, cancel): only while it isn't over.
    func canLeave(_ challenge: Challenge) -> Bool {
        !isInvitation(challenge) && challenge.phase(at: now) != .ended
    }

    /// Active includes accepted challenges that haven't started yet.
    func challenges(in filter: ChallengeFilter) -> [Challenge] {
        let now = self.now
        let matching = challenges.filter { challenge in
            let ended = challenge.phase(at: now) == .ended
            return switch filter {
            case .active: !isInvitation(challenge) && !ended
            case .invites: isInvitation(challenge) && !ended
            case .completed: !isInvitation(challenge) && ended
            }
        }
        return switch filter {
        case .active: matching.sorted { $0.startDate < $1.startDate }
        case .invites: matching
        case .completed: matching.sorted { $0.endDate() > $1.endDate() }
        }
    }

    /// The member's place in the overall standings.
    func myStanding(in challenge: Challenge, scope: LeaderboardScope = .overall) -> Standing? {
        challenge.standings(scope, at: now).first { $0.id == member.id }
    }

    /// The friends whose daily steps are closest to the member's, for a fair suggestion.
    func suggestedFriends(limit: Int = 3) -> [Friend] {
        // Friends whose steps aren't known come last, in the order they are listed.
        func distance(_ friend: Friend) -> Int {
            guard let theirs = friend.averageDailySteps, let mine = member.averageDailySteps else { return .max }
            return abs(theirs - mine)
        }
        return Array(friends.sorted { distance($0) < distance($1) }.prefix(limit))
    }

    @discardableResult
    func create(_ draft: ChallengeDraft) async throws -> Challenge {
        let challenge = try await service.create(draft)
        challenges.append(challenge)
        return challenge
    }

    func accept(_ challenge: Challenge) async throws {
        let updated = try await service.accept(challenge.id)
        replace(updated)
    }

    func decline(_ challenge: Challenge) async throws {
        try await service.decline(challenge.id)
        challenges.removeAll { $0.id == challenge.id }
    }

    func leave(_ challenge: Challenge) async throws {
        try await service.leave(challenge.id)
        challenges.removeAll { $0.id == challenge.id }
    }

    func cancel(_ challenge: Challenge) async throws {
        try await service.cancel(challenge.id)
        challenges.removeAll { $0.id == challenge.id }
    }

    func sendCheer(to challenge: Challenge) async throws {
        try await service.sendCheer(to: challenge.id)
    }

    /// Applies score changes while a leaderboard is open. Cancel the task to stop listening.
    func observe(_ challengeID: Challenge.ID) async {
        for await updated in service.liveUpdates(for: challengeID) {
            if let updated {
                apply(updated)
            } else {
                challenges.removeAll { $0.id == challengeID }
            }
        }
    }

    /// Scores the member's saved workouts in running Workouts and Active minutes challenges.
    func recordActivity(_ workouts: [CompletedWorkout], calendar: Calendar = .current) async {
        let now = self.now
        for challenge in challenges where challenge.kind.countsWorkouts && challenge.phase(at: now) == .active {
            guard let me = challenge.participant(id: member.id), me.hasAccepted else { continue }

            let scores = (0..<challenge.elapsedDays(at: now, calendar: calendar)).map { offset in
                let day = calendar.date(byAdding: .day, value: offset, to: challenge.startDate) ?? challenge.startDate
                let done = workouts.filter { calendar.isDate($0.startedAt, inSameDayAs: day) }
                return challenge.kind == .workouts
                    ? done.count
                    : done.reduce(0) { $0 + Int($1.duration) / 60 }
            }
            guard scores != me.dailyScores else { continue }
            // A failed update keeps the old scores; the next refresh tries again.
            if let updated = try? await service.record(scores, for: challenge.id) {
                apply(updated)
            }
        }
    }

    /// Whether the member records today's score by hand: steps and habits, which nothing in the
    /// app measures yet. Workouts and active minutes come from saved workouts instead.
    func canLogToday(_ challenge: Challenge) -> Bool {
        !challenge.kind.countsWorkouts
            && challenge.phase(at: now) == .active
            && challenge.participant(id: member.id)?.hasAccepted == true
    }

    /// What the member has recorded for today.
    func todayScore(in challenge: Challenge) -> Int {
        challenge.participant(id: member.id)?.score(onDay: challenge.dayIndex(at: now)) ?? 0
    }

    /// Sets today's score: the day's step total, or 1 when a habit's goal is met.
    func logToday(_ value: Int, in challenge: Challenge) async throws {
        // The latest copy: the caller's may be older than a live update.
        guard let challenge = self.challenge(id: challenge.id), canLogToday(challenge),
              let me = challenge.participant(id: member.id) else { return }

        let today = challenge.dayIndex(at: now)
        var scores = me.dailyScores
        if scores.count <= today {
            scores += Array(repeating: 0, count: today + 1 - scores.count)
        }
        let highest = challenge.kind == .habit ? 1 : 100_000
        scores[today] = min(max(value, 0), highest)

        apply(try await service.record(scores, for: challenge.id))
    }

    func clearRankChange() {
        rankChange = nil
    }

    /// Replaces a challenge and notes whether the member's rank moved.
    private func apply(_ updated: Challenge) {
        let before = challenge(id: updated.id).flatMap { myStanding(in: $0) }
        replace(updated)

        guard !updated.kind.isTeam, let before, let after = myStanding(in: updated),
              before.rank != after.rank else { return }
        let ahead = updated.standings(.overall, at: now).last { $0.score > after.score }
        rankChange = RankChange(
            challengeID: updated.id,
            previousRank: before.rank,
            rank: after.rank,
            aheadName: ahead?.participant.name,
            gap: ahead.map { $0.score - after.score } ?? 0
        )
    }

    private func replace(_ challenge: Challenge) {
        if let index = challenges.firstIndex(where: { $0.id == challenge.id }) {
            challenges[index] = challenge
        }
    }
}
