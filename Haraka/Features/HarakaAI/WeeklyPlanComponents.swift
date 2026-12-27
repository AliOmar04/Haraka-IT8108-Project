import SwiftUI

// Cards shared by the member's AI Weekly Plan (Screen 2.2), the coach's review of a client's plan,
// and the "today" card on Home and Train (Feature 2).

/// One day of the plan: what to do, how long, how hard and when.
struct PlanDayCard: View {
    let day: PlanDay
    /// Shows an Edit button when set.
    var edit: (() -> Void)?

    var body: some View {
        HarakaCard {
            HStack(alignment: .top, spacing: Spacing.cardGap) {
                Image(symbol: day.activity.symbol)
                    .font(.haraka.headline)
                    .foregroundStyle(day.activity.pillar.strong)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "\(day.date.formatted(.dateTime.weekday(.abbreviated))) · \(day.name)")
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    Text(PlanFormat.detail(of: day))
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)

                if let edit {
                    PillButton("Edit", action: edit)
                        .accessibilityLabel(Text("Edit \(day.name)"))
                        .accessibilityIdentifier("plan.edit")
                }
            }
        }
    }
}

/// Daily calories, protein and water.
struct PlanNutritionCard: View {
    let plan: WeeklyPlan

    var body: some View {
        HarakaCard {
            HStack(alignment: .top, spacing: Spacing.cardGap) {
                Image(symbol: .food)
                    .font(.haraka.headline)
                    .foregroundStyle(Pillar.eat.strong)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Daily nutrition targets")
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    Text("\(plan.calories.formatted()) kcal · \(plan.proteinGrams) g protein · \(plan.waterLitres.formatted()) L water")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("plan.nutrition")
    }
}

/// "Why this plan?": the reasoning, and what wrote the plan.
struct PlanReasonCard: View {
    let plan: WeeklyPlan

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.cardGap) {
            Image(symbol: .aiPlan)
                .font(.haraka.headline)
                .foregroundStyle(.ai)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text("Why this plan?")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                Text(verbatim: plan.reason)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textPrimary)
                Text(PlanFormat.source(of: plan))
                    .font(.haraka.caption)
                    .foregroundStyle(.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Spacing.cardPadding)
        .background(.indigoTint, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("plan.reason")
    }
}

enum PlanFormat {
    static func detail(of day: PlanDay) -> LocalizedStringKey {
        let steps = day.steps.formatted()
        let intensity = String(localized: day.intensity.title)
        let time = String(localized: day.time.title)
        switch day.activity {
        case .rest:
            return "Take it easy · \(steps) steps if you feel like it"
        case .recovery:
            return "\(day.minutes) min stretching · \(steps) steps"
        case .strength, .cardio, .hiit, .yoga:
            return "\(day.minutes) min · \(intensity) · \(time) · \(steps) steps"
        }
    }

    static func source(of plan: WeeklyPlan) -> LocalizedStringKey {
        switch plan.source {
        case .cloud: "Written by Gemini, checked by Haraka"
        case .onDevice: "Written on your iPhone, checked by Haraka"
        case .offline, .guarded, .safety: "Made by the offline coach"
        }
    }
}

/// Today's part of the accepted AI plan, on Home and Train. Shows nothing without an accepted plan.
struct AIPlanTodayCard: View {
    @Environment(HarakaAIStore.self) private var ai: HarakaAIStore?
    @Environment(WorkoutStore.self) private var workouts
    @State private var isShowingPlan = false
    @State private var activeWorkout: WorkoutPlan?

    var body: some View {
        if let day = ai?.acceptedToday {
            HarakaCard {
                HStack(spacing: Spacing.cardGap) {
                    Button {
                        isShowingPlan = true
                    } label: {
                        HStack(spacing: Spacing.cardGap) {
                            Image(symbol: day.activity.symbol)
                                .font(.haraka.headline)
                                .foregroundStyle(day.activity.pillar.strong)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("AI plan: \(day.name)")
                                    .font(.haraka.headline)
                                    .foregroundStyle(.textPrimary)
                                Text(PlanFormat.detail(of: day))
                                    .font(.haraka.subheadline)
                                    .foregroundStyle(.textSecondary)
                            }
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Shows your week plan")
                    .accessibilityIdentifier("aiPlan.today")

                    if let kind = day.activity.workoutKind, let workout = workouts.quickStart(kind) {
                        PillButton("Start") { activeWorkout = workout }
                            .accessibilityLabel(Text("Start \(day.name)"))
                            .accessibilityIdentifier("aiPlan.today.start")
                    }
                }
            }
            .sheet(isPresented: $isShowingPlan) {
                NavigationStack {
                    AIWeeklyPlanView()
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Close") { isShowingPlan = false }
                            }
                        }
                }
            }
            .fullScreenCover(item: $activeWorkout) { plan in
                ActiveWorkoutFlow(plan: plan)
            }
        }
    }
}
