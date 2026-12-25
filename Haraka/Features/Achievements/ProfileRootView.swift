import SwiftUI

/// Member › Profile tab root: who the member is, their training so far, their goals, then Account
/// settings and Sign out. Everything is in one scroll view, so the whole screen moves together.
/// The tab view wraps it in its own NavigationStack; `ProfileScaffold` registers the settings routes.
struct ProfileRootView: View {
    @Environment(AppState.self) private var appState
    @Environment(AccountSettingsStore.self) private var settings
    @Environment(WorkoutStore.self) private var workouts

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
}
