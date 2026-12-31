import Foundation

// Friend challenge models (Feature 10 · Friend Challenges). Plain value types, `Codable` so they
// can be stored in Firestore later without changes.

/// What a challenge measures, matching the type tiles on Screen 10.2.
enum ChallengeKind: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case steps
    case activeMinutes
    case workouts
    /// A team streak: everyone works towards the same daily habit.
    case habit

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .steps: "Steps"
        case .activeMinutes: "Active minutes"
        case .workouts: "Workouts"
        case .habit: "Habit"
        }
    }

    /// One line under the type tile: how you win.
    var subtitle: LocalizedStringResource {
        switch self {
        case .steps: "Most steps wins"
        case .activeMinutes: "Most minutes"
        case .workouts: "Most sessions"
        case .habit: "Team streak"
        }
    }

    var symbol: AppSymbol {
        switch self {
        case .steps: .outdoorRun
        case .activeMinutes: .duration
        case .workouts: .train
        case .habit: .water
        }
    }

    /// Team challenges are won together, so they show no rank.
    var isTeam: Bool { self == .habit }

    /// Whether the member's score comes from the workouts they save (Feature 4).
    var countsWorkouts: Bool { self == .workouts || self == .activeMinutes }
}

/// The lengths on the Duration control (Screen 10.2).
enum ChallengeDuration: Int, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case threeDays = 3
    case week = 7
    case twoWeeks = 14
    case month = 30

    var id: Self { self }
}

/// A friend who can be invited. Level and average steps help create fair challenges.
/// Real accounts have neither yet, because nothing in the app measures steps.
struct Friend: Identifiable, Hashable, Sendable, Codable {
    let id: String
    var name: String
    var level: Int?
    var averageDailySteps: Int?
}

/// A community group that can be invited as a whole (Feature 11 owns the group pages).
struct FriendGroup: Identifiable, Hashable, Sendable, Codable {
    let id: String
    var name: String
    var memberCount: Int
    /// Who gets an invitation when the group is invited.
    var people: [Friend] = []
}

/// Someone in a challenge, with what they scored on each day of it.
struct ChallengeParticipant: Identifiable, Hashable, Sendable, Codable {
    /// The user's identifier.
    let id: String
    var name: String
    /// `false` while the invitation is waiting for an answer.
    var hasAccepted = true
    /// Index 0 is the first day. Habit challenges use 1 (goal met) or 0.
    var dailyScores: [Int] = []
    /// The day (0 is the first) someone accepted, when that was after the start. A team isn't
    /// expected to have met its goal with them before that.
    var joinedDay: Int?

    var total: Int { dailyScores.reduce(0, +) }

    func score(onDay index: Int) -> Int {
        dailyScores.indices.contains(index) ? dailyScores[index] : 0
    }
}

/// Where a challenge is in time.
enum ChallengePhase: Hashable, Sendable {
    case upcoming
    case active
    case ended
}

/// Which totals the leaderboard ranks (the Today / Overall control on Screen 10.3).
enum LeaderboardScope: String, CaseIterable, Identifiable, Hashable, Sendable {
    case today
    case overall

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .today: "Today"
        case .overall: "Overall"
        }
    }
}

/// One leaderboard row.
struct Standing: Identifiable, Hashable, Sendable {
    var participant: ChallengeParticipant
    var score: Int
    /// 1-based. Equal scores share a rank (1, 2, 2, 4).
    var rank: Int

    var id: String { participant.id }
}

/// A challenge between friends (Screens 10.1 and 10.3).
struct Challenge: Identifiable, Hashable, Sendable, Codable {
    let id: String
    var name: String
    var kind: ChallengeKind
    /// Midnight at the start of the first day.
    var startDate: Date
    var durationDays: Int
    /// Optional friendly reward, e.g. "Loser buys karak".
    var stakes: String?
    /// The daily goal of a habit challenge, e.g. "8 glasses daily".
    var habitGoal: String?
    var hostName: String
    var invitedGroupName: String?
    var participants: [ChallengeParticipant]
    /// The member who made it. `nil` in challenges saved before hosts had an id.
    var hostID: String?

    /// Ids of challenges between real members start with this. The sample challenges have plain names.
    static let sharedPrefix = "friends-"

    /// One challenge for everyone in it, not the member's own copy of a sample.
    var isShared: Bool { id.hasPrefix(Self.sharedPrefix) }

    /// The host can cancel the challenge for everyone; anyone else can only leave it.
    func isHosted(by member: Friend) -> Bool {
        if let hostID { return hostID == member.id }
        return hostName == member.name
    }

    /// Midnight of the first day where this phone is. `startDate` is midnight where the host was, so
    /// with a friend in another time zone it can fall an hour or more to either side of midnight here.
    func firstDay(calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: startDate.addingTimeInterval(12 * 3_600))
    }

    /// Midnight of a day of the challenge; 0 is the first day.
    func date(ofDay index: Int, calendar: Calendar = .current) -> Date {
        let first = firstDay(calendar: calendar)
        return calendar.date(byAdding: .day, value: index, to: first) ?? first
    }

    /// The last moment of the last day.
    func endDate(calendar: Calendar = .current) -> Date {
        date(ofDay: durationDays, calendar: calendar).addingTimeInterval(-1)
    }

    func phase(at now: Date, calendar: Calendar = .current) -> ChallengePhase {
        if now < firstDay(calendar: calendar) { return .upcoming }
        return now > endDate(calendar: calendar) ? .ended : .active
    }

    /// 0 on the first day, kept within the challenge.
    func dayIndex(at now: Date, calendar: Calendar = .current) -> Int {
        let days = calendar.dateComponents([.day], from: firstDay(calendar: calendar), to: calendar.startOfDay(for: now)).day ?? 0
        return min(max(days, 0), max(durationDays - 1, 0))
    }

    /// Days that have started, including today.
    func elapsedDays(at now: Date, calendar: Calendar = .current) -> Int {
        switch phase(at: now, calendar: calendar) {
        case .upcoming: 0
        case .active: dayIndex(at: now, calendar: calendar) + 1
        case .ended: durationDays
        }
    }

    /// Days still to play, including today.
    func daysLeft(at now: Date, calendar: Calendar = .current) -> Int {
        switch phase(at: now, calendar: calendar) {
        case .upcoming: durationDays
        case .active: durationDays - dayIndex(at: now, calendar: calendar)
        case .ended: 0
        }
    }

    func participant(id: ChallengeParticipant.ID) -> ChallengeParticipant? {
        participants.first { $0.id == id }
    }

    var acceptedParticipants: [ChallengeParticipant] {
        participants.filter(\.hasAccepted)
    }

    var pendingParticipants: [ChallengeParticipant] {
        participants.filter { !$0.hasAccepted }
    }

    /// Whether anyone taking part has scored anything yet.
    var hasScores: Bool { acceptedParticipants.contains { $0.total > 0 } }

    /// Everyone who has accepted, best score first. Ties are listed by name.
    func standings(_ scope: LeaderboardScope, at now: Date, calendar: Calendar = .current) -> [Standing] {
        let today = dayIndex(at: now, calendar: calendar)
        let scored = acceptedParticipants
            .map { (participant: $0, score: scope == .today ? $0.score(onDay: today) : $0.total) }
            .sorted {
                $0.score != $1.score
                    ? $0.score > $1.score
                    : $0.participant.name.localizedStandardCompare($1.participant.name) == .orderedAscending
            }
        return scored.map { entry in
            Standing(
                participant: entry.participant,
                score: entry.score,
                rank: 1 + scored.count(where: { $0.score > entry.score })
            )
        }
    }

    /// Days on which everyone taking part that day met the goal.
    func teamDaysMet(at now: Date, calendar: Calendar = .current) -> Int {
        let team = acceptedParticipants
        guard !team.isEmpty else { return 0 }
        return (0..<elapsedDays(at: now, calendar: calendar)).count(where: { day in
            let playing = team.filter { day >= ($0.joinedDay ?? 0) }
            return !playing.isEmpty && playing.allSatisfy { $0.score(onDay: day) > 0 }
        })
    }

    /// The member takes up the invitation.
    mutating func accept(memberID: ChallengeParticipant.ID, at now: Date, calendar: Calendar = .current) {
        guard let index = participants.firstIndex(where: { $0.id == memberID }), !participants[index].hasAccepted else { return }
        participants[index].hasAccepted = true
        let today = dayIndex(at: now, calendar: calendar)
        if today > 0 { participants[index].joinedDay = today }
    }
}

/// What the member has filled in on New Challenge (Screen 10.2).
struct ChallengeDraft: Equatable, Sendable {
    /// Stays the same when creating is tried again, so a slow first try that still arrives later
    /// can't invite everyone twice.
    let id = UUID().uuidString
    var name = ""
    var kind: ChallengeKind = .steps
    var duration: ChallengeDuration = .week
    var friendIDs: Set<Friend.ID> = []
    var groupID: FriendGroup.ID?
    var stakes = ""
    /// Only used for habit challenges, e.g. "8 glasses daily".
    var habitGoal = ""

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var hasInvitees: Bool { !friendIDs.isEmpty || groupID != nil }

    var isValid: Bool { !trimmedName.isEmpty && hasInvitees }
}
