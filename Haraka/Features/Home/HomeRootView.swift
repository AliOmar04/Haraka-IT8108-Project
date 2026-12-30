import SwiftUI

/// Member › Home tab root — Screen 3.1 Home · Feature F3 · Owner: Naser.
///
/// The member's home base. It answers "How am I doing today?" at a glance, from most to least
/// important: greeting, heat alert, Wellness Score, today's stats, today's workout, habits and
/// the Haraka AI shortcut. Every card is a shortcut to its full screen.
/// The tab view wraps it in its own NavigationStack, so this tab's routes are declared here.
struct HomeRootView: View {
    @Environment(WellnessStore.self) private var store
    @Environment(WorkoutStore.self) private var workoutStore
    @Environment(NutritionStore.self) private var nutritionStore
    @Environment(HabitStore.self) private var habitStore
    @Environment(AppState.self) private var appState
    @Environment(MemberTabRouter.self) private var router: MemberTabRouter?

    /// The workout shown in the full-screen Active Workout flow (Feature 4), if one is running.
    @State private var activeWorkout: WorkoutPlan?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                content
            }
            .screenMargins()
            .padding(.bottom, Spacing.cardGap)
        }
        .background(.appBackground)
        .clearsFloatingTabBar()
        .navigationTitle(greeting)
        .navigationSubtitle(Text(verbatim: HomeFormat.longDay(store.now)))
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                NavigationLink(value: HomeDestination.notifications) {
                    Label("Notifications", symbol: .notifications)
                }
                .accessibilityIdentifier("home.notifications")

                Button {
                    router?.open(.profile)
                } label: {
                    Label("Profile", symbol: .profile)
                }
                .accessibilityIdentifier("home.profile")
            }
        }
        .task {
            if store.hasLoaded { await store.refreshContext() } else { await store.load() }
            if !workoutStore.hasLoaded { await workoutStore.load() }
            // The Eat score counts the diary's foods.
            if !nutritionStore.hasLoaded { await nutritionStore.load() }
        }
        .navigationDestination(for: HomeDestination.self) { destination in
            destination.screen
        }
        .fullScreenCover(item: $activeWorkout) { plan in
            ActiveWorkoutFlow(plan: plan)
        }
    }

    /// "Good evening, Naser": the first name only, so a long name isn't cut off.
    private var greeting: Text {
        if let name = appState.currentUser?.name.split(separator: " ").first.map(String.init) {
            Text("\(Text(store.dayPart.greeting)), \(name)")
        } else {
            Text(store.dayPart.greeting)
        }
    }

    @ViewBuilder
    private var content: some View {
        if !store.hasLoaded {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.top, Spacing.cardGap * 3)
        } else if store.didFailToLoad {
            ContentUnavailableView {
                Label("Couldn't load your day", symbol: .home)
            } actions: {
                Button("Try Again") {
                    Task { await store.load() }
                }
            }
        } else {
            // iPhone: one column, as in the prototype. iPad: the score on the left, what to do
            // next on the right.
            AdaptiveColumns {
                if store.isHot, let feelsLike = store.context.feelsLikeCelsius {
                    HeatBanner(feelsLikeCelsius: feelsLike)
                }
                scoreCard
                stats
            } trailing: {
                todayCard
                AIPlanTodayCard()
                habitsCard
                askAICard
            }
        }
    }

    private var today: WellnessDay {
        store.today(including: workoutStore.history, meals: nutritionStore.entries)
    }

    // MARK: Wellness Score

    private var scoreCard: some View {
        let scores = store.scores(for: today)
        return NavigationLink(value: HomeDestination.wellnessScore) {
            HarakaCard {
                AccessibleRow(spacing: Spacing.cardPadding) {
                    WellnessRings(scores: scores)
                    VStack(spacing: Spacing.small) {
                        ForEach(Pillar.allCases) { pillar in
                            PillarBar(pillar: pillar, score: scores[pillar])
                        }
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Wellness Score \(scores.overall)")
        .accessibilityValue(
            Text("Move \(scores.move), Eat \(scores.eat), Rest \(scores.rest), Mind \(scores.mind)")
        )
        .accessibilityHint("Shows how your score is made")
        .accessibilityIdentifier("home.wellnessScore")
    }

    // MARK: Stats

    private var stats: some View {
        let day = today
        return AccessibleRow(spacing: Spacing.tileGap) {
            StatTile(symbol: .outdoorRun, tint: Pillar.move.strong, label: "Steps", value: HomeFormat.count(day.steps))
            // "kcal" with the flame, as on the workout screens: "kcal burned" wrapped to two lines on
            // narrower phones (iPhone 18 Pro) and threw the row out of line.
            StatTile(symbol: .move, tint: Pillar.move.strong, label: "kcal", value: HomeFormat.count(day.caloriesBurned))
            StatTile(
                symbol: .water,
                tint: Pillar.mind.strong,
                label: "Water",
                value: "\(day.waterGlasses)/\(store.targets.waterGlasses)"
            )
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("home.stats")
    }

    // MARK: Today's workout

    @ViewBuilder
    private var todayCard: some View {
        if let program = workoutStore.program {
            let plan = program.nextWorkout
            HarakaCard {
                HStack(alignment: .center, spacing: Spacing.cardGap) {
                    Image(symbol: .train)
                        .font(.haraka.headline)
                        .foregroundStyle(Pillar.move.strong)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Today: \(plan.name)")
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        Text("\(plan.estimatedMinutes) min · from \(program.coachName)'s program")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)

                    PillButton("Start") {
                        activeWorkout = plan
                    }
                    .accessibilityLabel(Text("Start \(plan.name)"))
                    .accessibilityIdentifier("home.today.start")
                }
            }
        }
    }

    // MARK: Habits and Haraka AI

    private var habitsCard: some View {
        NavigationLink(value: HomeDestination.habits) {
            if let habits = habitStore.summary {
                IconRowCard(
                    symbol: .habits,
                    tint: .reward,
                    title: Text("Today's habits · \(habits.done) of \(habits.total) done"),
                    subtitle: habitsSubtitle(habits)
                )
            } else {
                IconRowCard(
                    symbol: .habits,
                    tint: .reward,
                    title: Text("Habits & goals"),
                    subtitle: Text("Set a daily goal and build a streak")
                )
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.habits")
    }

    private func habitsSubtitle(_ habits: HabitSummary) -> Text {
        let left = max(habits.total - habits.done, 0)
        if let next = habits.nextHabit, left > 0 {
            return Text("\(habits.streakDays)-day streak · \(left) left: \(next)")
        }
        return Text("\(habits.streakDays)-day streak")
    }

    private var askAICard: some View {
        NavigationLink(value: HomeDestination.aiCoach) {
            IconRowCard(
                symbol: .aiPlan,
                tint: .ai,
                title: Text("Ask Haraka AI"),
                subtitle: Text("“\(Text(store.tip(for: today).message))”")
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.askAI")
    }
}

#Preview("Home") {
    NavigationStack {
        HomeRootView()
    }
    .environment(PreviewStores.signedInMember())
    .environment(WellnessStore())
    .environment(HarakaAIStore())
    .environment(HabitStore())
    .environment(WorkoutStore())
    .environment(NutritionStore())
}

#Preview("Home — Dark") {
    NavigationStack {
        HomeRootView()
    }
    .environment(PreviewStores.signedInMember())
    .environment(WellnessStore())
    .environment(HarakaAIStore())
    .environment(HabitStore())
    .environment(WorkoutStore())
    .environment(NutritionStore())
    .preferredColorScheme(.dark)
}

#Preview("Home — iPad", traits: .fixedLayout(width: 1032, height: 800)) {
    NavigationStack {
        HomeRootView()
    }
    .environment(PreviewStores.signedInMember())
    .environment(WellnessStore())
    .environment(HarakaAIStore())
    .environment(HabitStore())
    .environment(WorkoutStore())
    .environment(NutritionStore())
    .environment(\.horizontalSizeClass, .regular)
}

extension PreviewStores {
    /// An `AppState` already signed in as the sample member, so the greeting shows a name.
    static func signedInMember() -> AppState {
        let state = AppState()
        Task { try? await state.signIn(as: .member) }
        return state
    }
}
