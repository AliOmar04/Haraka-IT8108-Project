import SwiftUI

// The three sections of the Train Hub (Screen 4.1) and search results, plus the cards and
// rows they are built from.

// MARK: - For You

/// Continue-program card, quick-start tiles, and links to group activities and experts.
///
/// iPhone (compact width): one column, as in the prototype.
/// iPad (regular width): the program card and the two links side by side, then the
/// quick-start tiles four across.
struct ForYouSection: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    let start: (WorkoutPlan) -> Void

    /// Two tiles across on iPhone (compact width), four on iPad (regular width).
    private var columnCount: Int { sizeClass == .regular ? 4 : 2 }

    /// The quick-start kinds that have a template, split into rows of `columnCount`.
    private var tileRows: [[WorkoutKind]] {
        let kinds = WorkoutKind.allCases.filter { store.quickStart($0) != nil }
        return stride(from: 0, to: kinds.count, by: columnCount).map {
            Array(kinds[$0..<min($0 + columnCount, kinds.count)])
        }
    }

    var body: some View {
        if sizeClass == .regular {
            AdaptiveColumns {
                programCard
                AIPlanTodayCard()
            } trailing: {
                links
            }
            quickStart
        } else {
            programCard
            AIPlanTodayCard()
            quickStart
            links
        }
    }

    @ViewBuilder
    private var programCard: some View {
        if let program = store.program {
            ProgramCard(program: program) {
                start(program.nextWorkout)
            }
        }
    }

    @ViewBuilder
    private var quickStart: some View {
        SectionHeader("Quick start")
            .padding(.top, Spacing.small)

        // A Grid (not LazyVGrid) so every tile in a row is as tall as the tallest one.
        Grid(horizontalSpacing: Spacing.tileGap, verticalSpacing: Spacing.tileGap) {
            ForEach(tileRows, id: \.self) { row in
                GridRow {
                    ForEach(row) { kind in
                        QuickStartTile(kind: kind) {
                            if let plan = store.quickStart(kind) { start(plan) }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var links: some View {
        NavigationLink(value: TrainDestination.groupActivities) {
            LinkCard(
                symbol: .community,
                tint: .igniteStrong,
                title: "Group activities near you",
                subtitle: "Walks, runs and classes on a map"
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("train.groupActivities")

        NavigationLink(value: TrainDestination.findExpert) {
            LinkCard(
                symbol: .verify,
                tint: .success,
                title: "Work with a coach or advisor",
                subtitle: "Verified experts · online or in person"
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("train.findExpert")

        NavigationLink(value: TrainDestination.coachFeedback) {
            LinkCard(
                symbol: .video,
                tint: .igniteStrong,
                title: "Coach feedback",
                subtitle: "Send a form video · read your coach's replies"
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("train.coachFeedback")
    }
}

/// The member's coach program with its progress and the one primary action, Start Workout.
private struct ProgramCard: View {
    let program: Program
    let start: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Side by side normally; stacked at accessibility text sizes, where side by side breaks words apart.
    private func row(spacing: CGFloat, alignment: VerticalAlignment = .center) -> AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.cardGap) {
            let captionRow = row(spacing: Spacing.xSmall)
            captionRow {
                Text("Continue program")
                    .textCase(.uppercase)
                Text(verbatim: "· \(program.coachName)")
            }
            .font(.haraka.caption)
            .foregroundStyle(.textSecondary)

            let titleRow = row(spacing: Spacing.small, alignment: .firstTextBaseline)
            titleRow {
                Text(program.name)
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text("Week \(program.currentWeek) · Day \(program.currentDay)")
                    .font(.haraka.caption)
                    .foregroundStyle(.textPrimary)
                    .padding(.horizontal, Spacing.small)
                    .padding(.vertical, Spacing.xSmall)
                    .background(.border, in: .capsule)
            }

            ProgressView(value: program.progress)
                .tint(.primaryAction)
                .accessibilityLabel("Program progress")

            PrimaryButton("Start Workout", symbol: .play, action: start)
                .accessibilityIdentifier("train.program.start")
        }
        .padding(Spacing.cardPadding)
        .background(.igniteTint, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(.igniteBase.opacity(0.3))
        }
    }
}

/// One quick-start tile: starts that kind of workout in one tap.
private struct QuickStartTile: View {
    let kind: WorkoutKind
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HarakaCard {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Label {
                        Text(kind.title)
                    } icon: {
                        Image(symbol: kind.symbol)
                    }
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)

                    Text(kind.subtitle)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                .frame(maxHeight: .infinity, alignment: .topLeading)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Starts a workout")
        .accessibilityIdentifier("train.quickStart.\(kind.rawValue)")
    }
}

/// A card that opens another screen: icon, title, subtitle and a chevron.
private struct LinkCard: View {
    let symbol: AppSymbol
    let tint: Color
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey

    var body: some View {
        HarakaCard {
            HStack(spacing: Spacing.cardGap) {
                Image(symbol: symbol)
                    .font(.title3)
                    .foregroundStyle(tint)
                    .frame(minWidth: 32)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    Text(subtitle)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(symbol: .disclosure)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(.rect)
    }
}

// MARK: - Library

/// Every workout that can be started, then the exercise library.
struct LibrarySection: View {
    @Environment(WorkoutStore.self) private var store
    let start: (WorkoutPlan) -> Void

    var body: some View {
        SectionHeader("Workouts")
        CardGrid {
            ForEach(store.allWorkouts) { plan in
                WorkoutRow(plan: plan) { start(plan) }
            }
        }

        SectionHeader("Exercises")
            .padding(.top, Spacing.small)
        CardGrid {
            ForEach(store.exercises) { exercise in
                ExerciseRow(exercise: exercise)
            }
        }
    }
}

/// A workout with what it contains and a Start button.
private struct WorkoutRow: View {
    let plan: WorkoutPlan
    let start: () -> Void

    var body: some View {
        HarakaCard {
            HStack(spacing: Spacing.cardGap) {
                Image(symbol: plan.kind.symbol)
                    .font(.title3)
                    .foregroundStyle(.textPrimary)
                    .frame(minWidth: 32)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.name)
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    Group {
                        if plan.isTimedSession {
                            Text("Timed session · \(plan.estimatedMinutes) min")
                        } else {
                            Text("^[\(plan.exercises.count) exercise](inflect: true) · \(plan.estimatedMinutes) min")
                        }
                    }
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                PillButton("Start", action: start)
                    .accessibilityLabel(Text("Start \(plan.name)"))
            }
        }
    }
}

/// An exercise from the library. Tapping it opens its form guide.
struct ExerciseRow: View {
    let exercise: Exercise
    @State private var isShowingGuide = false

    var body: some View {
        Button {
            isShowingGuide = true
        } label: {
            HarakaCard {
                HStack(spacing: Spacing.cardGap) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exercise.name)
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        Text(exercise.muscleGroup)
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Image(symbol: .disclosure)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows the form guide")
        .sheet(isPresented: $isShowingGuide) {
            FormGuideSheet(exercise: exercise)
        }
    }
}

// MARK: - History

/// Completed workouts, newest first.
struct HistorySection: View {
    @Environment(WorkoutStore.self) private var store

    var body: some View {
        if store.didFailToLoadHistory {
            ContentUnavailableView {
                Label("Couldn't load your history", symbol: .offline)
            } description: {
                Text("Check your internet connection and try again.")
            } actions: {
                Button("Try Again") {
                    Task { await store.loadHistory() }
                }
            }
        } else if store.history.isEmpty {
            ContentUnavailableView {
                Label("No workouts yet", symbol: .duration)
            } description: {
                Text("Finished workouts appear here.")
            }
        } else {
            CardGrid {
                ForEach(store.history) { workout in
                    NavigationLink(value: TrainDestination.workout(workout.id)) {
                        HistoryRow(workout: workout)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Shows the sets, effort and notes")
                    .accessibilityIdentifier("train.history.row")
                }
            }
        }
    }
}

private struct HistoryRow: View {
    let workout: CompletedWorkout

    var body: some View {
        HarakaCard {
            HStack(spacing: Spacing.cardGap) {
                Image(symbol: workout.kind.symbol)
                    .font(.title3)
                    .foregroundStyle(.textPrimary)
                    .frame(minWidth: 32)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(workout.name)
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    Text(WorkoutFormat.day(workout.startedAt))
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(WorkoutFormat.duration(workout.duration))
                        .font(.haraka.headline)
                        .monospacedDigit()
                        .foregroundStyle(.textPrimary)
                    Text(workout.volume > 0 ? WorkoutFormat.volume(workout.volume) : "\(workout.calories) kcal")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }

                DisclosureIndicator()
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Search

/// Workouts and exercises matching the search text.
struct TrainSearchResults: View {
    @Environment(WorkoutStore.self) private var store
    let query: String
    let start: (WorkoutPlan) -> Void

    var body: some View {
        let results = store.search(query)

        if results.workouts.isEmpty && results.exercises.isEmpty {
            ContentUnavailableView.search(text: query)
        } else {
            if !results.workouts.isEmpty {
                SectionHeader("Workouts")
                CardGrid {
                    ForEach(results.workouts) { plan in
                        WorkoutRow(plan: plan) { start(plan) }
                    }
                }
            }
            if !results.exercises.isEmpty {
                SectionHeader("Exercises")
                    .padding(.top, Spacing.small)
                CardGrid {
                    ForEach(results.exercises) { exercise in
                        ExerciseRow(exercise: exercise)
                    }
                }
            }
        }
    }
}
