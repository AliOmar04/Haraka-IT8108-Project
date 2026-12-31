import SwiftUI

/// Member › Profile tab root (Screen 9.0): who the member is, their level and badges, their training so far, their goals, then Account
/// settings and Sign out. Everything is in one scroll view, so the whole screen moves together.
/// The tab view wraps it in its own NavigationStack; `ProfileScaffold` registers the settings routes.
struct ProfileRootView: View {
    @Environment(AppState.self) private var appState
    @Environment(AccountSettingsStore.self) private var settings
    @Environment(WorkoutStore.self) private var workouts
    @Environment(AchievementStore.self) private var achievements
    @Environment(HabitStore.self) private var habits

    private var displayName: String {
        let saved = settings.profile.name
        return saved.isEmpty ? (appState.currentUser?.name ?? String(localized: "Member")) : saved
    }

    private var workoutsThisWeek: Int {
        workouts.history.filter { Calendar.current.isDate($0.startedAt, equalTo: .now, toGranularity: .weekOfYear) }.count
    }

    private var totalTime: String {
        Duration.seconds(workouts.history.reduce(0) { $0 + $1.duration })
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    private var goalsText: String {
        let goals = settings.profile.health.goals.map { String(localized: $0.title) }.sorted()
        return goals.isEmpty ? String(localized: "None chosen yet") : goals.joined(separator: ", ")
    }

    var body: some View {
        ProfileScaffold {
            ProfileIdentityCard(name: displayName, role: .member, email: appState.currentUser?.email)
            NavigationLink {
                AchievementsView()
            } label: {
                LevelCard(xp: achievements.xp)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("profile.level")
            AccessibleRow(spacing: Spacing.tileGap) {
                StatTile(symbol: .move, tint: .igniteStrong, label: "Day streak", value: "\(habits.streak.current)")
                StatTile(symbol: .record, tint: .reward, label: "Badges", value: "\(achievements.earned.count)")
            }
            .fixedSize(horizontal: false, vertical: true)
            NavigationLink {
                AchievementsView()
            } label: {
                IconRowCard(
                    symbol: .favoriteOutline, tint: .reward, title: Text("Achievements & badges"),
                    subtitle: achievements.nextBadge.map { Text("Next: \(Text($0.title))") }
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("profile.achievements")
            ProfileFactsCard(title: "Your training", facts: [
                ProfileFact(label: "Workouts finished", value: "\(workouts.history.count)"),
                ProfileFact(label: "This week", value: "\(workoutsThisWeek)"),
                ProfileFact(label: "Time trained", value: totalTime),
            ], identifier: "profile.training")
            ProfileFactsCard(title: "Your goals", facts: [
                ProfileFact(label: "Goals", value: goalsText),
                ProfileFact(label: "Activity level", value: String(localized: settings.profile.health.activityLevel.title)),
                ProfileFact(label: "Profile visible to", value: String(localized: settings.privacy.visibility.title)),
            ], identifier: "profile.goals")
        }
        .task {
            if !settings.hasLoaded { await settings.load() }
        }
    }
}

#Preview {
    NavigationStack {
        ProfileRootView()
    }
    .environment(AppState())
    .environment(AccountSettingsStore())
    .environment(NotificationStore())
    .environment(WorkoutStore())
    .environment(AchievementStore())
    .environment(HabitStore())
}
