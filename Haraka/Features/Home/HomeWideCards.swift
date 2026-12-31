import SwiftUI

// Home's cards on iPad (Feature F3). They show the same things as the iPhone cards, larger and with
// the detail behind each one, so the page uses the whole screen. iPhone doesn't use this file.

/// The Wellness Score with large rings, and what each pillar's score is made of.
struct HomeWideScoreCard: View {
    let scores: PillarScores
    let day: WellnessDay
    let targets: WellnessTargets
    let ringSize: CGFloat

    var body: some View {
        HarakaCard(padding: Spacing.columnGap) {
            HStack(spacing: Spacing.columnGap) {
                WellnessRings(scores: scores, size: ringSize)
                VStack(spacing: 0) {
                    ForEach(Pillar.allCases) { pillar in
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            PillarBar(pillar: pillar, score: scores[pillar])
                            HomeFormat.pillarDetail(pillar, day: day, targets: targets)
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                        }
                        .frame(maxHeight: .infinity)
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
        .contentShape(.rect)
    }
}

/// Today's workout with its exercises.
struct HomeWideWorkoutCard: View {
    let plan: WorkoutPlan
    let coachName: String
    let start: () -> Void

    /// More than this would push the rest of Home off the screen.
    private static let maximumRows = 5

    /// A short workout has room for its form tips, and keeps its rows together at the top.
    private var isShort: Bool { plan.exercises.count <= 3 }

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                HStack(spacing: Spacing.cardGap) {
                    Image(symbol: .train)
                        .font(.haraka.headline)
                        .foregroundStyle(Pillar.move.strong)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Today: \(plan.name)")
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        Text("\(plan.estimatedMinutes) min · from \(coachName)'s program")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)

                    PillButton("Start", action: start)
                        .accessibilityLabel(Text("Start \(plan.name)"))
                        .accessibilityIdentifier("home.today.start")
                }

                ForEach(plan.exercises.prefix(Self.maximumRows)) { planned in
                    Divider()
                    HStack(spacing: Spacing.cardGap) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: planned.exercise.name)
                                .font(.haraka.body)
                                .foregroundStyle(.textPrimary)
                            Text(verbatim: planned.exercise.muscleGroup)
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if let reps = planned.sets.first?.reps {
                            Text(verbatim: "\(planned.sets.count) × \(reps)")
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                                .monospacedDigit()
                        }
                    }
                    .frame(maxHeight: isShort ? nil : .infinity)
                    .accessibilityElement(children: .combine)
                    if isShort {
                        ForEach(planned.exercise.formCues, id: \.self) { cue in
                            Label {
                                Text(verbatim: cue)
                            } icon: {
                                Image(symbol: .done)
                                    .foregroundStyle(Pillar.move.strong)
                            }
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                        }
                    }
                }
                if plan.exercises.count > Self.maximumRows {
                    Text("+\(plan.exercises.count - Self.maximumRows) more")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                if isShort { Spacer(minLength: 0) }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }
}

/// Today's habits, each with its progress. The whole card opens Habits.
struct HomeWideHabitsCard: View {
    let title: Text
    let subtitle: Text
    let habits: [Habit]
    let value: (Habit) -> Int
    let isDone: (Habit) -> Bool

    private static let maximumRows = 5

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                HStack(spacing: Spacing.cardGap) {
                    Image(symbol: .habits)
                        .font(.haraka.headline)
                        .foregroundStyle(.reward)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        title
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        subtitle
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    DisclosureIndicator()
                }

                ForEach(habits.prefix(Self.maximumRows)) { habit in
                    Divider()
                    HStack(spacing: Spacing.cardGap) {
                        HabitIcon(kind: habit.kind)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: HabitFormat.title(habit))
                                .font(.haraka.body)
                                .foregroundStyle(.textPrimary)
                            Text(verbatim: HabitFormat.progress(value(habit), of: habit.target, habit.kind))
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if isDone(habit) {
                            Image(symbol: .confirmed)
                                .foregroundStyle(.success)
                                .accessibilityLabel("Done")
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
                if habits.count > Self.maximumRows {
                    Text("+\(habits.count - Self.maximumRows) more")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                if habits.isEmpty { Spacer(minLength: 0) }
            }
            .multilineTextAlignment(.leading)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .contentShape(.rect)
    }
}

/// Shown instead of today's workout when no coach program is running: a new member, or a finished
/// program. The same workouts as Quick start on Train.
struct HomeWideQuickStartCard: View {
    let kinds: [WorkoutKind]
    let start: (WorkoutKind) -> Void

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                HStack(spacing: Spacing.cardGap) {
                    Image(symbol: .train)
                        .font(.haraka.headline)
                        .foregroundStyle(Pillar.move.strong)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Quick start")
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        Text("No coach program right now")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }

                ForEach(kinds) { kind in
                    Divider()
                    HStack(spacing: Spacing.cardGap) {
                        Image(symbol: kind.symbol)
                            .foregroundStyle(Pillar.move.strong)
                            .frame(width: Size.iconCircle, height: Size.iconCircle)
                            .background(Pillar.move.tint, in: .rect(cornerRadius: Radius.small, style: .continuous))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kind.title)
                                .font(.haraka.body)
                                .foregroundStyle(.textPrimary)
                            Text(kind.subtitle)
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        PillButton("Start") { start(kind) }
                            .accessibilityLabel(Text("Start \(Text(kind.title))"))
                            .accessibilityIdentifier("home.quickStart.\(kind.rawValue)")
                    }
                    .frame(maxHeight: .infinity)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }
}

/// Shown until the member has a goal: ideas to start from. The whole card opens Habits.
struct HomeWideHabitIdeasCard: View {
    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                HStack(spacing: Spacing.cardGap) {
                    Image(symbol: .habits)
                        .font(.haraka.headline)
                        .foregroundStyle(.reward)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Habits & goals")
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        Text("Set a daily goal and build a streak")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    DisclosureIndicator()
                }

                ForEach(HabitKind.allCases.filter { $0 != .custom }) { kind in
                    Divider()
                    HStack(spacing: Spacing.cardGap) {
                        HabitIcon(kind: kind)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kind.title)
                                .font(.haraka.body)
                                .foregroundStyle(.textPrimary)
                            Text("Try \(HabitFormat.amount(kind.defaultTarget, kind)) a day")
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: .infinity)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .contentShape(.rect)
    }
}
