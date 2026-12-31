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

    /// Goes up with every change to the list, so a refresh that began earlier doesn't undo it.
    @ObservationIgnored private var changeCount = 0
    /// Challenges the member is leaving or cancelling right now.
    @ObservationIgnored private var leaving: Set<Challenge.ID> = []
    /// Challenges whose leaderboard is open.
    @ObservationIgnored private var observed: Set<Challenge.ID> = []

    init(service: any ChallengeService = MockChallengeService(), now: @escaping () -> Date = { .now }) {
        self.service = service
        self.clock = now
    }

    /// Reading it makes a screen follow `dayChanged()` too, so days left and "today" move on at
    /// midnight, and when the app is opened again the next morning.
    var now: Date {
        _ = dayChanges
        return clock()
    }
    private var dayChanges = 0

    func dayChanged() { dayChanges += 1 }

    var member: Friend { service.member }

    func load() async {
        // "Try Again" shows the spinner, not the same message without a sign that it's trying.
        if didFailToLoad {
            didFailToLoad = false
            hasLoaded = false
        }
        let started = changeCount
        do {
            var latest = try await service.challenges()
            // Something changed meanwhile, so this list may be older than what is on screen.
            if changeCount != started { latest = try await service.challenges() }
            challenges = latest
            // Only needed to invite people, so a failure here doesn't hide the challenges.
            if let latest = try? await service.friends() { friends = latest }
            if let latest = try? await service.friendGroups() { groups = latest }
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
        remove(challenge.id)
        challenges.append(challenge)
        return challenge
    }

    func accept(_ challenge: Challenge) async throws {
        do {
            replace(try await service.accept(challenge.id))
        } catch ChallengeError.notFound {
            // The host cancelled it: the invitation goes, and the member is told why.
            remove(challenge.id)
            throw ChallengeError.notFound
        }
    }

    func decline(_ challenge: Challenge) async throws {
        try await takeOut(challenge) { try await service.decline(challenge.id) }
    }

    func leave(_ challenge: Challenge) async throws {
        try await takeOut(challenge) { try await service.leave(challenge.id) }
    }

    func cancel(_ challenge: Challenge) async throws {
        try await takeOut(challenge) { try await service.cancel(challenge.id) }
    }

    /// Runs `action`, then takes the challenge off the list. One that is already gone counts as done.
    private func takeOut(_ challenge: Challenge, _ action: () async throws -> Void) async throws {
        leaving.insert(challenge.id)
        defer { leaving.remove(challenge.id) }
        do {
            try await action()
        } catch ChallengeError.notFound {}
        remove(challenge.id)
    }

    private func remove(_ challengeID: Challenge.ID) {
        changeCount += 1
        challenges.removeAll { $0.id == challengeID }
    }

    func sendCheer(to challenge: Challenge) async throws {
        try await service.sendCheer(to: challenge.id)
    }

    /// Applies score changes while a leaderboard is open. Cancel the task to stop listening.
    func observe(_ challengeID: Challenge.ID) async {
        observed.insert(challengeID)
        defer { observed.remove(challengeID) }
        for await updated in service.liveUpdates(for: challengeID) {
            if let updated {
                apply(updated)
            } else if !leaving.contains(challengeID) {
                // While the member is leaving, this may be the phone's own unconfirmed change.
                remove(challengeID)
            }
        }
    }

    /// How long after a challenge ends a workout from its last day is still sent.
    private static let lateScores: TimeInterval = 2 * 24 * 3_600

    /// Scores the member's saved workouts in running Workouts and Active minutes challenges, and in
    /// one that has just ended, so a workout saved late on the last day isn't lost.
    func recordActivity(_ workouts: [CompletedWorkout], calendar: Calendar = .current) async {
        let now = self.now
        for challenge in challenges where challenge.kind.countsWorkouts
            && challenge.phase(at: now, calendar: calendar) != .upcoming
            && now < challenge.endDate(calendar: calendar).addingTimeInterval(Self.lateScores) {
            guard let me = challenge.participant(id: member.id), me.hasAccepted else { continue }

            let scores = (0..<challenge.elapsedDays(at: now, calendar: calendar)).map { offset in
                let day = challenge.date(ofDay: offset, calendar: calendar)
                let done = workouts.filter { calendar.isDate($0.startedAt, inSameDayAs: day) }
                return challenge.kind == .workouts
                    ? done.count
                    : done.reduce(0) { $0 + Int($1.duration) / 60 }
            }
            guard scores != me.dailyScores else { continue }
            // A failed update keeps the old scores; the next refresh tries again.
            if let updated = try? await service.record(scores, for: challenge.id) {
                // The rank message belongs to an open leaderboard, not to the next visit.
                if observed.contains(challenge.id) { apply(updated) } else { replace(updated) }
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

    static let maxDailySteps = 100_000

    /// Sets today's score: the day's step total, or 1 when a habit's goal is met.
    func logToday(_ value: Int, in challenge: Challenge) async throws {
        // The latest copy: the caller's may be older than a live update.
        guard let challenge = self.challenge(id: challenge.id), canLogToday(challenge),
              let me = challenge.participant(id: member.id) else { throw ChallengeError.notAllowed }

        let today = challenge.dayIndex(at: now)
        var scores = me.dailyScores
        if scores.count <= today {
            scores += Array(repeating: 0, count: today + 1 - scores.count)
        }
        let highest = challenge.kind == .habit ? 1 : Self.maxDailySteps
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
        if let index = challenges.firstIndex(where: { $0.id == challenge.id }), challenges[index] != challenge {
            changeCount += 1
            challenges[index] = challenge
        }
    }
}
