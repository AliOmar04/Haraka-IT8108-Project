import Foundation

// Achievements (Goals, Habits & Achievements · Screens 9.1 and 9.2). XP is never stored: it is
// counted from what the member did (`ActivityStats`) plus the badges they earned. Only the earned
// badges are saved, so a badge stays earned after a streak ends.

/// Everything that earns XP or a badge, counted from the member's own data.
struct ActivityStats: Equatable, Sendable {
    var workouts = 0
    var earlyWorkouts = 0
    var runs = 0
    var personalRecords = 0
    /// Habits completed: two habits on one day count as two.
    var habitsDone = 0
    var longestStreak = 0
    var waterDays = 0
    var mindfulDays = 0
    var eatingDays = 0
    var ramadanDays = 0
    var activitiesJoined = 0
    var challengesFinished = 0
    var challengesWon = 0
}

extension ActivityStats {
    init(
        workouts: [CompletedWorkout], habits: [Habit], activitiesJoined: Int,
        challenges: [Challenge], memberID: String, now: Date, calendar: Calendar = .current
    ) {
        self.workouts = workouts.count
        earlyWorkouts = workouts.count { calendar.component(.hour, from: $0.startedAt) < 7 }
        runs = workouts.count { $0.kind == .outdoorRun }
        personalRecords = workouts.reduce(0) { $0 + $1.personalRecords.count }

        habitsDone = habits.reduce(0) { $0 + $1.doneDays.count }
        longestStreak = HabitMath.streaks(of: habits, now: now, calendar: calendar).longest
        func days(_ kind: HabitKind) -> Int {
            habits.filter { $0.kind == kind }.reduce(into: Set<String>()) { $0.formUnion($1.doneDays) }.count
        }
        waterDays = days(.water)
        mindfulDays = days(.mindful)
        eatingDays = days(.eating)
        ramadanDays = habits.reduce(into: Set<String>()) { $0.formUnion($1.doneDays) }.count { Self.isInRamadan($0) }

        self.activitiesJoined = activitiesJoined
        // Every new account gets the sample challenges, so their scores aren't something the member did.
        let finished = challenges.filter {
            !SampleChallenges.ids.contains($0.id)
                && $0.phase(at: now, calendar: calendar) == .ended && $0.participant(id: memberID)?.hasAccepted == true
        }
        challengesFinished = finished.count
        challengesWon = finished.count { challenge in
            // A team challenge has no first place. When nobody scored, everyone is ranked first, but
            // nobody won.
            !challenge.kind.isTeam && challenge.acceptedParticipants.count > 1
                && challenge.standings(.overall, at: now, calendar: calendar).contains { $0.id == memberID && $0.rank == 1 && $0.score > 0 }
        }
    }

    /// Ramadan is the ninth month of the Islamic calendar.
    static func isInRamadan(_ day: String) -> Bool {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return false }
        var gregorian = Calendar(identifier: .gregorian)
        var islamic = Calendar(identifier: .islamicUmmAlQura)
        gregorian.timeZone = .gmt
        islamic.timeZone = .gmt
        // Midday, so the day is the same in both calendars.
        let date = gregorian.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
        return date.map { islamic.component(.month, from: $0) == 9 } ?? false
    }
}

/// The badge grid on Screen 9.1, in its order.
enum Badge: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case weekStreak, earlyBird, firstRun, hydrated
    case teamPlayer, ramadanStrong, challengeWin, hundredWorkouts
    case zenMonth, cleanWeek, level10, recordBreaker

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .weekStreak: "7-Day Streak"
        case .earlyBird: "Early Bird"
        case .firstRun: "First Run"
        case .hydrated: "Hydrated"
        case .teamPlayer: "Team Player"
        case .ramadanStrong: "Ramadan Strong"
        case .challengeWin: "Challenge Win"
        case .hundredWorkouts: "100 Workouts"
        case .zenMonth: "Zen Month"
        case .cleanWeek: "Clean Week"
        case .level10: "Level 10"
        case .recordBreaker: "Record Breaker"
        }
    }

    /// How to earn it, for a locked badge.
    var requirement: LocalizedStringResource {
        switch self {
        case .weekStreak: "Complete a habit 7 days in a row."
        case .earlyBird: "Finish 10 workouts that start before 7 AM."
        case .firstRun: "Finish an outdoor run."
        case .hydrated: "Reach your water target on 7 days."
        case .teamPlayer: "Join a live group activity."
        case .ramadanStrong: "Complete a habit on 10 days of Ramadan."
        case .challengeWin: "Finish first in a challenge with friends."
        case .hundredWorkouts: "Finish 100 workouts."
        case .zenMonth: "Reach your mindful minutes on 30 days."
        case .cleanWeek: "Reach your healthy eating target on 7 days."
        case .level10: "Reach level 10."
        case .recordBreaker: "Beat your best weight in an exercise."
        }
    }

    /// Why it was earned, for the celebration.
    var reason: LocalizedStringResource {
        switch self {
        case .weekStreak: "You completed a habit 7 days in a row."
        case .earlyBird: "You finished 10 workouts before 7 AM."
        case .firstRun: "You finished your first outdoor run."
        case .hydrated: "You reached your water target on 7 days."
        case .teamPlayer: "You joined a live group activity."
        case .ramadanStrong: "You kept your habits going on 10 days of Ramadan."
        case .challengeWin: "You finished first in a challenge."
        case .hundredWorkouts: "You finished 100 workouts."
        case .zenMonth: "You reached your mindful minutes on 30 days."
        case .cleanWeek: "You reached your healthy eating target on 7 days."
        case .level10: "You reached level 10."
        case .recordBreaker: "You beat your best weight in an exercise."
        }
    }

    var xp: Int {
        switch self {
        case .firstRun, .teamPlayer, .recordBreaker: 50
        case .weekStreak, .hydrated, .cleanWeek: 100
        case .earlyBird, .ramadanStrong, .challengeWin: 150
        case .zenMonth, .level10: 250
        case .hundredWorkouts: 500
        }
    }

    /// What has to be reached.
    var target: Int {
        switch self {
        case .firstRun, .teamPlayer, .challengeWin, .recordBreaker: 1
        case .weekStreak, .hydrated, .cleanWeek: 7
        case .earlyBird, .ramadanStrong, .level10: 10
        case .zenMonth: 30
        case .hundredWorkouts: 100
        }
    }

    /// How far the member is, from 0 to `target`.
    func progress(_ stats: ActivityStats, level: Int) -> Int {
        let value = switch self {
        case .weekStreak: stats.longestStreak
        case .earlyBird: stats.earlyWorkouts
        case .firstRun: stats.runs
        case .hydrated: stats.waterDays
        case .teamPlayer: stats.activitiesJoined
        case .ramadanStrong: stats.ramadanDays
        case .challengeWin: stats.challengesWon
        case .hundredWorkouts: stats.workouts
        case .zenMonth: stats.mindfulDays
        case .cleanWeek: stats.eatingDays
        case .level10: level
        case .recordBreaker: stats.personalRecords
        }
        return min(max(value, 0), target)
    }
}

/// XP and levels. Reaching level n takes 50 × n × (n − 1) XP in total, so every level needs 100 XP
/// more than the one before it: 100 for level 2, 300 for level 3, 600 for level 4…
enum XPMath {
    static let perHabit = 10
    static let perPersonalRecord = 25
    static let perWorkout = 50
    static let perChallenge = 100

    static func xp(for stats: ActivityStats, badges: some Collection<Badge>) -> Int {
        stats.habitsDone * perHabit
            + stats.personalRecords * perPersonalRecord
            + stats.workouts * perWorkout
            + stats.challengesFinished * perChallenge
            + badges.reduce(0) { $0 + $1.xp }
    }

    /// The total XP at which a level starts.
    static func xpToReach(level: Int) -> Int { 50 * level * (level - 1) }

    static func level(for xp: Int) -> Int {
        var level = 1
        while xpToReach(level: level + 1) <= xp { level += 1 }
        return level
    }

    /// How much of the current level is done, from 0 to 1.
    static func share(of xp: Int) -> Double {
        let level = level(for: xp)
        let start = xpToReach(level: level)
        return Double(xp - start) / Double(xpToReach(level: level + 1) - start)
    }

    static func title(forLevel level: Int) -> LocalizedStringResource {
        switch level {
        case ..<3: "Fresh Start"
        case 3..<5: "Warming Up"
        case 5..<7: "Steady Mover"
        case 7..<10: "Consistent Mover"
        case 10..<15: "Haraka Pro"
        default: "Haraka Legend"
        }
    }
}

/// The Milestones tab: totals that keep growing after the badges are earned.
struct Milestone: Identifiable, Hashable, Sendable {
    enum Kind: String, CaseIterable, Sendable {
        case workouts, habits, streak, challenges
    }

    let kind: Kind
    let value: Int
    /// The next total to reach, or the last one when all are reached.
    let goal: Int

    var id: Kind { kind }

    static func all(for stats: ActivityStats) -> [Milestone] {
        [
            make(.workouts, stats.workouts, [1, 10, 25, 50, 100, 250, 500]),
            make(.habits, stats.habitsDone, [10, 50, 100, 250, 500, 1_000]),
            make(.streak, stats.longestStreak, [3, 7, 14, 30, 60, 100, 365]),
            make(.challenges, stats.challengesFinished, [1, 5, 10, 25, 50]),
        ]
    }

    private static func make(_ kind: Kind, _ value: Int, _ goals: [Int]) -> Milestone {
        Milestone(kind: kind, value: value, goal: goals.first { $0 > value } ?? goals.last ?? value)
    }
}

/// The member's best weight in one exercise, for the Records tab.
struct ExerciseRecord: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let weight: Double
    let reps: Int
    let date: Date

    /// The heaviest completed set of each exercise, newest record first. Bodyweight sets have no record.
    static func all(in history: [CompletedWorkout]) -> [ExerciseRecord] {
        var best: [String: ExerciseRecord] = [:]
        // Oldest first, so a record keeps the date it was first set.
        for workout in history.sorted(by: { $0.startedAt < $1.startedAt }) {
            for log in workout.exercises {
                for set in log.sets where set.isDone && set.weight > (best[log.id]?.weight ?? 0) {
                    best[log.id] = ExerciseRecord(
                        id: log.id, name: log.exercise.name, weight: set.weight, reps: set.reps, date: workout.startedAt
                    )
                }
            }
        }
        return best.values.sorted { ($0.date, $1.name) > ($1.date, $0.name) }
    }
}
