import Foundation

/// In-memory challenge service with sample data based on the mockups (Screens 10.1–10.3).
/// Changes are kept until the app quits.
final class MockChallengeService: ChallengeService {

    let member: Friend

    private var stored: [Challenge]
    private let now: () -> Date
    private let calendar: Calendar
    private let liveDelay: Duration?
    /// The one score change the mock "receives" while the Steps Battle leaderboard is open.
    private var pendingSteps = [SampleChallenges.stepsBattleID: SampleChallenges.syncedSteps]
    /// Challenges the member created whose invited friends haven't "replied" yet.
    private var awaitingReplies: Set<Challenge.ID> = []

    /// - Parameters:
    ///   - now: the clock for the sample dates (injectable for tests).
    ///   - liveDelay: how long a listener waits for the sample score change; `nil` for none.
    init(now: @escaping () -> Date = { .now }, calendar: Calendar = .current, liveDelay: Duration? = .seconds(3)) {
        self.now = now
        self.calendar = calendar
        self.liveDelay = liveDelay
        // The signed-in sample member, so "You" matches the rest of the app.
        let user = MockSessionService.sampleUser(for: .member)
        let member = Friend(id: user.id, name: user.name, level: 7, averageDailySteps: 8_400)
        self.member = member
        stored = SampleChallenges.challenges(around: now(), calendar: calendar, member: member)
    }

    func challenges() async throws -> [Challenge] { stored }

    func friends() async throws -> [Friend] { SampleChallenges.friends }

    func friendGroups() async throws -> [FriendGroup] { SampleChallenges.groups }

    func create(_ draft: ChallengeDraft) async throws -> Challenge {
        guard draft.isValid else { throw ChallengeError.invalidDraft }

        let challenge = SampleChallenges.makeChallenge(from: draft, member: member, now: now(), calendar: calendar)
        stored.append(challenge)
        if SampleChallenges.hasFriendRepliesWaiting(in: challenge) {
            awaitingReplies.insert(challenge.id)
        }
        return challenge
    }

    func accept(_ challengeID: Challenge.ID) async throws -> Challenge {
        try update(challengeID) { challenge in
            if let index = challenge.participants.firstIndex(where: { $0.id == member.id }) {
                challenge.participants[index].hasAccepted = true
            }
        }
    }

    func decline(_ challengeID: Challenge.ID) async throws {
        guard stored.contains(where: { $0.id == challengeID }) else { throw ChallengeError.notFound }
        stored.removeAll { $0.id == challengeID }
    }

    func leave(_ challengeID: Challenge.ID) async throws {
        guard let challenge = stored.first(where: { $0.id == challengeID }) else { throw ChallengeError.notFound }
        guard !challenge.isHosted(by: member) else { throw ChallengeError.notAllowed }
        stored.removeAll { $0.id == challengeID }
    }

    func cancel(_ challengeID: Challenge.ID) async throws {
        guard let challenge = stored.first(where: { $0.id == challengeID }) else { throw ChallengeError.notFound }
        guard challenge.isHosted(by: member) else { throw ChallengeError.notAllowed }
        stored.removeAll { $0.id == challengeID }
    }

    func record(_ dailyScores: [Int], for challengeID: Challenge.ID) async throws -> Challenge {
        try update(challengeID) { challenge in
            if let index = challenge.participants.firstIndex(where: { $0.id == member.id }) {
                challenge.participants[index].dailyScores = dailyScores
            }
        }
    }

    func sendCheer(to challengeID: Challenge.ID) async throws {
        guard stored.contains(where: { $0.id == challengeID }) else { throw ChallengeError.notFound }
    }

    func liveUpdates(for challengeID: Challenge.ID) -> AsyncStream<Challenge?> {
        AsyncStream { continuation in
            let task = Task {
                defer { continuation.finish() }
                guard let liveDelay else { return }
                do {
                    try await Task.sleep(for: liveDelay)
                } catch {
                    return
                }
                if let updated = applyFriendReplies(to: challengeID) ?? applyPendingSteps(to: challengeID) {
                    continuation.yield(updated)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// The invited friends accept and post a first score, once.
    private func applyFriendReplies(to challengeID: Challenge.ID) -> Challenge? {
        guard awaitingReplies.remove(challengeID) != nil else { return nil }
        return try? update(challengeID) { challenge in
            challenge = SampleChallenges.applyingFriendReplies(to: challenge, now: now(), calendar: calendar)
        }
    }

    /// Adds the member's newly "synced" steps to today, once.
    private func applyPendingSteps(to challengeID: Challenge.ID) -> Challenge? {
        guard let steps = pendingSteps.removeValue(forKey: challengeID) else { return nil }
        return try? update(challengeID) { challenge in
            if let updated = SampleChallenges.addingSyncedSteps(
                steps, to: challenge, memberID: member.id, now: now(), calendar: calendar
            ) {
                challenge = updated
            }
        }
    }

    private func update(_ challengeID: Challenge.ID, _ change: (inout Challenge) -> Void) throws -> Challenge {
        guard let index = stored.firstIndex(where: { $0.id == challengeID }) else {
            throw ChallengeError.notFound
        }
        change(&stored[index])
        return stored[index]
    }
}

/// Sample friends and challenges, for the demo and previews.
enum SampleChallenges {

    static let stepsBattleID = "weekly-steps-battle"

    static let friends = [
        Friend(id: "khalid", name: "Khalid A.", level: 8, averageDailySteps: 9_100),
        Friend(id: "ali", name: "Ali S.", level: 6, averageDailySteps: 7_400),
        Friend(id: "tariq", name: "Tariq G.", level: 5, averageDailySteps: 6_800),
        Friend(id: "mohammed", name: "Mohammed J.", level: 7, averageDailySteps: 8_000),
        Friend(id: "fatima", name: "Fatima K.", level: 4, averageDailySteps: 5_900),
    ]

    static let groups = [
        // The friends who are in the group (the rest of its members aren't modelled).
        FriendGroup(
            id: "morning-runners", name: "Morning Runners", memberCount: 1_240,
            people: friends.filter { ["mohammed", "fatima"].contains($0.id) }
        ),
    ]

    /// The ids of the sample challenges. They never earn XP or badges (`ActivityStats`).
    static let ids = Set(challenges(around: .now, calendar: .current, member: friends[0]).map(\.id))

    /// Dates are relative to `now`, so the sample data never goes stale.
    static func challenges(around now: Date, calendar: Calendar, member: Friend) -> [Challenge] {
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int) -> Date {
            calendar.date(byAdding: .day, value: offset, to: today) ?? today
        }
        let nextSaturday = calendar.nextDate(after: now, matching: DateComponents(hour: 0, weekday: 7), matchingPolicy: .nextTime) ?? day(7)

        func me(_ scores: [Int] = [], hasAccepted: Bool = true) -> ChallengeParticipant {
            ChallengeParticipant(id: member.id, name: member.name, hasAccepted: hasAccepted, dailyScores: scores)
        }
        func friend(_ id: String, _ scores: [Int] = []) -> ChallengeParticipant {
            let name = friends.first { $0.id == id }?.name ?? id
            return ChallengeParticipant(id: id, name: name, dailyScores: scores)
        }

        return [
            Challenge(
                id: stepsBattleID, name: "Steps Battle", kind: .steps,
                startDate: day(-3), durationDays: 7, stakes: "Loser buys karak", habitGoal: nil,
                hostName: "Khalid A.", invitedGroupName: nil,
                participants: [
                    friend("khalid", [10_500, 12_000, 13_200, 10_180]),
                    me([7_200, 10_400, 12_300, 8_100]),
                    friend("ali", [9_000, 9_800, 10_900, 8_350]),
                    friend("tariq", [7_000, 8_100, 8_400, 6_910]),
                    friend("mohammed", [6_500, 7_900, 8_000, 6_500]),
                    friend("fatima", [5_800, 6_200, 6_900, 5_400]),
                ]
            ),
            Challenge(
                id: "hydration-hero", name: "Hydration Hero", kind: .habit,
                startDate: day(-9), durationDays: 14, stakes: nil, habitGoal: "8 glasses daily",
                hostName: member.name, invitedGroupName: nil,
                participants: [
                    me(Array(repeating: 1, count: 9)),
                    friend("ali", Array(repeating: 1, count: 9)),
                    friend("fatima", Array(repeating: 1, count: 9)),
                ]
            ),
            Challenge(
                id: "thirty-minute-workouts", name: "30-minute workouts", kind: .workouts,
                startDate: nextSaturday, durationDays: 7, stakes: nil, habitGoal: nil,
                hostName: "Tariq G.", invitedGroupName: nil,
                participants: [friend("tariq"), me(hasAccepted: false)]
            ),
            Challenge(
                id: "active-week", name: "Active Week", kind: .activeMinutes,
                startDate: day(1), durationDays: 7, stakes: "Winner picks the next walk", habitGoal: nil,
                hostName: "Ali S.", invitedGroupName: nil,
                participants: [friend("ali"), friend("mohammed"), me(hasAccepted: false)]
            ),
            Challenge(
                id: "weekend-step-off", name: "Weekend Step-Off", kind: .steps,
                startDate: day(-12), durationDays: 3, stakes: nil, habitGoal: nil,
                hostName: member.name, invitedGroupName: nil,
                participants: [
                    me([11_000, 12_500, 9_800]),
                    friend("ali", [9_400, 10_100, 8_700]),
                    friend("tariq", [8_000, 9_300, 7_200]),
                ]
            ),
        ]
    }
}
