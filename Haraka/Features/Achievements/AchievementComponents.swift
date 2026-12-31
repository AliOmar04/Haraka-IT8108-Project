import SwiftUI

/// Icons and colours of the badges, from the mockup.
extension Badge {
    var symbol: AppSymbol {
        switch self {
        case .weekStreak: .move
        case .earlyBird: .heat
        case .firstRun: .outdoorRun
        case .hydrated: .water
        case .teamPlayer: .community
        case .ramadanStrong: .rest
        case .challengeWin: .record
        case .hundredWorkouts: .train
        case .zenMonth: .mind
        case .cleanWeek: .food
        case .level10: .favoriteOutline
        case .recordBreaker: .finish
        }
    }

    var strong: Color {
        switch self {
        case .weekStreak, .firstRun, .hundredWorkouts, .recordBreaker: .igniteStrong
        case .earlyBird, .challengeWin, .level10: .amberStrong
        case .hydrated, .zenMonth: .lagoonStrong
        case .teamPlayer, .ramadanStrong: .indigoStrong
        case .cleanWeek: .mintStrong
        }
    }
}

/// A round badge: solid gold when earned, a dashed outline while locked.
struct BadgeMedal: View {
    let badge: Badge
    let isEarned: Bool
    var size: CGFloat = 60

    var body: some View {
        Image(symbol: badge.symbol)
            .font(.system(size: size * 0.38))
            .foregroundStyle(isEarned ? badge.strong : .textSecondary)
            .frame(width: size, height: size)
            .background(isEarned ? Color.amberTint : .clear, in: .circle)
            .overlay {
                Circle().strokeBorder(
                    isEarned ? Color.amberStrong : .border,
                    style: StrokeStyle(lineWidth: isEarned ? 2.5 : 2, dash: isEarned ? [] : [5, 4])
                )
            }
            .accessibilityHidden(true)
    }
}

/// Counts the member's activity for XP and badges, and shows the Badge Unlocked celebration over
/// whichever tab is open. `MemberTabView` applies it once.
private struct ProgressTracking: ViewModifier {
    @Environment(AchievementStore.self) private var achievements
    @Environment(HabitStore.self) private var habits
    @Environment(WellnessStore.self) private var wellness
    @Environment(WorkoutStore.self) private var workouts
    @Environment(ChallengeStore.self) private var challenges
    @Environment(GroupActivityStore.self) private var activities
    @Environment(\.scenePhase) private var scenePhase

    /// Saved workouts score in the member's challenges whichever tab is open, so friends see them
    /// without the member opening Challenges.
    private struct ScoreKey: Equatable {
        var workouts: [CompletedWorkout]
        var challenges: [Challenge]
    }

    /// `nil` until both have loaded: an empty history that couldn't load must not score zeros.
    private var scoreKey: ScoreKey? {
        guard workouts.hasLoaded, !workouts.didFailToLoadHistory, challenges.hasLoaded else { return nil }
        return ScoreKey(workouts: workouts.history, challenges: challenges.challenges)
    }

    private var stats: ActivityStats {
        ActivityStats(
            workouts: workouts.history, habits: habits.habits, activitiesJoined: activities.joinedIDs.count,
            challenges: challenges.challenges, memberID: challenges.member.id, now: habits.now
        )
    }

    /// Reads as a value, so a change to either the habits or the day's record starts a new sync.
    private struct SyncKey: Equatable {
        var days: [WellnessDay]
        var goals: [HabitPlan]
        var pausedCount: Int
        var hasLoaded: Bool
    }

    private var syncKey: SyncKey {
        SyncKey(
            days: wellness.days, goals: habits.active.flatMap(\.plans),
            pausedCount: habits.paused.count, hasLoaded: habits.hasLoaded
        )
    }

    func body(content: Content) -> some View {
        content
            .overlay {
                if let badge = achievements.celebrations.first {
                    BadgeUnlockedView(badge: badge) { achievements.finishCelebration() }
                        .id(badge)
                        .transition(.opacity)
                }
            }
            .harakaAnimation(value: achievements.celebrations.first)
            .task {
                if !habits.hasLoaded { await habits.load() }
                if !wellness.hasLoaded { await wellness.load() }
                if !workouts.hasLoaded { await workouts.load() }
                if !challenges.hasLoaded { await challenges.load() }
                if !achievements.hasLoaded { await achievements.load() }
            }
            .task(id: syncKey) {
                if habits.hasLoaded, wellness.hasLoaded { await habits.sync(with: wellness.days) }
            }
            // Recording the same scores again changes nothing, so this doesn't loop.
            .task(id: scoreKey) {
                if let scoreKey { await challenges.recordActivity(scoreKey.workouts) }
            }
            // Back in the app, perhaps the next day: new invitations and scores, and a new "today".
            .onChange(of: scenePhase) {
                guard scenePhase == .active, challenges.hasLoaded else { return }
                challenges.dayChanged()
                Task { await challenges.load() }
            }
            .task {
                for await _ in NotificationCenter.default.notifications(named: .NSCalendarDayChanged) {
                    challenges.dayChanged()
                }
            }
            .task(id: stats) { await achievements.update(with: stats) }
    }
}

extension View {
    func tracksProgress() -> some View { modifier(ProgressTracking()) }
}
