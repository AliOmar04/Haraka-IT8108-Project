import Charts
import SwiftUI

/// Screen 3.2 Wellness Score · Feature F3 · Owner: Naser. Pushed from the Home score card.
///
/// Explains the Wellness Score so the number is meaningful and actionable: a Day / Week / Month
/// control, the score trend, the four pillars with the real data behind each, and the AI tip for
/// the weakest pillar. Each pillar row opens the screen where that pillar is improved.
struct WellnessScoreView: View {
    @Environment(WellnessStore.self) private var store
    @Environment(WorkoutStore.self) private var workoutStore
    @Environment(NutritionStore.self) private var nutritionStore
    @Environment(MemberTabRouter.self) private var router: MemberTabRouter?
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var range: ScoreRange = .week
    @State private var isShowingExplanation = false
    /// Rest and Mind open Habits (6.1), where sleep, mood and breathing are logged.
    @State private var isShowingHabits = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                Picker("Range", selection: $range) {
                    ForEach(ScoreRange.allCases) { range in
                        Text(range.title).tag(range)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: Size.controlMaxWidth)
                .accessibilityIdentifier("wellness.range")

                AdaptiveColumns {
                    chartCard
                } trailing: {
                    pillarList
                    tipCard
                    explanationLink
                }
                if sizeClass == .regular { pillarTrends }
            }
            .screenMargins()
            .padding(.bottom, Spacing.cardGap)
        }
        .background(.appBackground)
        .navigationTitle("Wellness Score")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isShowingExplanation) {
            ScoreExplanationSheet(targets: store.targets)
        }
        .navigationDestination(isPresented: $isShowingHabits) {
            HomeDestination.habits.screen
        }
    }

    private var today: WellnessDay {
        store.today(including: workoutStore.history, meals: nutritionStore.entries)
    }

    // MARK: Chart

    private var chartCard: some View {
        let scores = store.scores(for: today)
        let points = store.trend(range, including: workoutStore.history, meals: nutritionStore.entries)
        let average = points.isEmpty ? 0 : points.reduce(0) { $0 + $1.score } / points.count

        return HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                HStack(alignment: .center, spacing: Spacing.cardPadding) {
                    WellnessRings(scores: scores, size: 88)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Today")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                        Text(scores.overall, format: .number)
                            .font(.haraka.statValue)
                            .foregroundStyle(.textPrimary)
                            .monospacedDigit()
                        if range != .day {
                            Text("Average \(average) over \(points.count) days")
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }

                if range == .day {
                    pillarChart(scores)
                } else {
                    trendChart(points)
                }
            }
        }
        .accessibilityIdentifier("wellness.chart")
    }

    /// Today's four pillars as bars, each in its pillar's colour.
    private func pillarChart(_ scores: PillarScores) -> some View {
        Chart(Pillar.allCases) { pillar in
            BarMark(
                x: .value("Pillar", String(localized: pillar.title)),
                y: .value("Score", scores[pillar])
            )
            .foregroundStyle(pillar.strong)
            .cornerRadius(4)
            .accessibilityLabel(Text(pillar.title))
            .accessibilityValue("\(scores[pillar])")
        }
        .chartYScale(domain: 0...100)
        .chartYAxis {
            AxisMarks(values: [0, 50, 100])
        }
        .chartHeight(160)
    }

    /// The daily Wellness Score over the week or month.
    private func trendChart(_ points: [ScorePoint]) -> some View {
        Chart(points) { point in
            LineMark(
                x: .value("Day", point.date, unit: .day),
                y: .value("Score", point.score)
            )
            .interpolationMethod(.catmullRom)
            .foregroundStyle(Color.primaryAction)

            PointMark(
                x: .value("Day", point.date, unit: .day),
                y: .value("Score", point.score)
            )
            .foregroundStyle(Color.primaryAction)
            .symbolSize(range == .week ? 40 : 12)
            .accessibilityLabel(point.date.formatted(.dateTime.weekday(.wide).day().month()))
            .accessibilityValue("\(point.score)")
        }
        .chartYScale(domain: 0...100)
        .chartYAxis {
            AxisMarks(values: [0, 50, 100])
        }
        .chartXAxis { dayAxis(range) }
        .chartHeight(160)
    }

    /// iPad: how each pillar changed, below the overall score. Day has no trend, so it shows the week.
    private var pillarTrends: some View {
        let range = range == .day ? ScoreRange.week : range
        return VStack(alignment: .leading, spacing: Spacing.cardGap) {
            Text(range == .week ? "Pillars, last 7 days" : "Pillars, last 30 days")
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)
                .accessibilityAddTraits(.isHeader)
            CardGrid {
                ForEach(Pillar.allCases) { pillar in
                    let points = store.trend(of: pillar, range, including: workoutStore.history, meals: nutritionStore.entries)
                    let average = points.isEmpty ? 0 : points.reduce(0) { $0 + $1.score } / points.count
                    HarakaCard {
                        VStack(alignment: .leading, spacing: Spacing.small) {
                            HStack {
                                Text(pillar.title)
                                    .font(.haraka.headline)
                                    .foregroundStyle(.textPrimary)
                                Spacer()
                                Text("Average \(average)")
                                    .font(.haraka.subheadline)
                                    .foregroundStyle(.textSecondary)
                            }
                            Chart(points) { point in
                                BarMark(x: .value("Day", point.date, unit: .day), y: .value("Score", point.score), width: .ratio(0.6))
                                    .foregroundStyle(pillar.strong)
                                    .cornerRadius(3)
                                    .accessibilityLabel(point.date.formatted(.dateTime.weekday(.wide).day().month()))
                                    .accessibilityValue("\(point.score)")
                            }
                            .chartYScale(domain: 0...100)
                            .chartYAxis { AxisMarks(values: [0, 50, 100]) }
                            .chartXAxis { dayAxis(range) }
                            .frame(height: 130)
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("wellness.trend.\(pillar.rawValue)")
                }
            }
        }
        .padding(.top, Spacing.small)
    }

    @AxisContentBuilder
    private func dayAxis(_ range: ScoreRange) -> some AxisContent {
        if range == .week {
            AxisMarks(values: .stride(by: .day)) { _ in
                AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
            }
        } else {
            AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
            }
        }
    }

    // MARK: Pillars

    private var pillarList: some View {
        let day = today
        let scores = store.scores(for: day)

        return VStack(spacing: 0) {
            ForEach(Pillar.allCases) { pillar in
                Button {
                    open(pillar)
                } label: {
                    HStack(spacing: Spacing.cardGap) {
                        Image(symbol: pillar.icon)
                            .foregroundStyle(pillar.strong)
                            .frame(width: Size.iconCircle, height: Size.iconCircle)
                            .background(pillar.tint, in: .circle)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(Text(pillar.title)) · \(scores[pillar])")
                                .font(.haraka.headline)
                                .foregroundStyle(.textPrimary)
                            HomeFormat.pillarDetail(pillar, day: day, targets: store.targets)
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        DisclosureIndicator()
                    }
                    .padding(.horizontal, Spacing.cardPadding)
                    .padding(.vertical, Spacing.cardGap)
                    .frame(minHeight: Size.minTouchTarget)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint(hint(for: pillar))
                .accessibilityIdentifier("wellness.pillar.\(pillar.rawValue)")

                if pillar != Pillar.allCases.last {
                    Divider()
                        .padding(.leading, Spacing.cardPadding + Size.iconCircle + Spacing.cardGap)
                }
            }
        }
        .background(.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(.border)
        }
    }

    /// Move opens Train, Eat opens Nutrition; Rest and Mind are habits (sleep, mood, breathing).
    private func open(_ pillar: Pillar) {
        switch pillar {
        case .move: router?.open(.train)
        case .eat: router?.open(.nutrition)
        case .rest, .mind: isShowingHabits = true
        }
    }

    private func hint(for pillar: Pillar) -> Text {
        switch pillar {
        case .move: Text("Opens Train")
        case .eat: Text("Opens Nutrition")
        case .rest, .mind: Text("Opens Habits")
        }
    }

    // MARK: Tip and explanation

    private var tipCard: some View {
        let tip = store.tip(for: today)
        return NavigationLink(value: HomeDestination.aiCoach) {
            IconRowCard(
                symbol: .aiPlan,
                tint: .ai,
                title: Text("Tip from Haraka AI"),
                subtitle: Text(tip.message)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("wellness.tip")
    }

    private var explanationLink: some View {
        Button {
            isShowingExplanation = true
        } label: {
            Label("How is my score calculated?", symbol: .info)
                .font(.haraka.body)
                .foregroundStyle(.textLink)
                .frame(maxWidth: .infinity, minHeight: Size.minTouchTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("wellness.explanation")
    }
}

/// "How is my score calculated?": the four pillars, what each counts, and the 25% weighting.
private struct ScoreExplanationSheet: View {
    let targets: WellnessTargets
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.cardGap) {
                    Text("Your Wellness Score is the average of four pillars, 25% each. Each pillar is scored from 0 to 100 against your daily targets.")
                        .font(.haraka.body)
                        .foregroundStyle(.textPrimary)

                    ForEach(Pillar.allCases) { pillar in
                        HarakaCard {
                            HStack(alignment: .top, spacing: Spacing.cardGap) {
                                Image(symbol: pillar.icon)
                                    .foregroundStyle(pillar.strong)
                                    .frame(width: Size.iconCircle, height: Size.iconCircle)
                                    .background(pillar.tint, in: .circle)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(pillar.title)
                                        .font(.haraka.headline)
                                        .foregroundStyle(.textPrimary)
                                    explanation(for: pillar)
                                        .font(.haraka.subheadline)
                                        .foregroundStyle(.textSecondary)
                                }
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .screenMargins()
                .padding(.vertical, Spacing.small)
            }
            .background(.appBackground)
            .navigationTitle("Your Wellness Score")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("wellness.explanation.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func explanation(for pillar: Pillar) -> Text {
        switch pillar {
        case .move:
            Text("Steps (target \(HomeFormat.count(targets.steps))) and active minutes (target \(targets.activeMinutes)), half each. Saved workouts count as active minutes.")
        case .eat:
            Text("Calories close to \(HomeFormat.count(targets.calories)) kcal, protein (target \(targets.proteinGrams) g) and water (target \(targets.waterGlasses) glasses), a third each. Foods in your Nutrition Diary count.")
        case .rest:
            Text("Last night's sleep against a target of \(HomeFormat.sleep(targets.sleepMinutes)).")
        case .mind:
            Text("Your mood check-in and mindful minutes (target \(targets.mindfulMinutes)), half each.")
        }
    }
}

#Preview("Wellness Score") {
    NavigationStack {
        WellnessScoreView()
    }
    .environment(WellnessStore.preview())
    .environment(HarakaAIStore())
    .environment(WorkoutStore())
    .environment(NutritionStore())
}

#Preview("Wellness Score — Dark") {
    NavigationStack {
        WellnessScoreView()
    }
    .environment(WellnessStore.preview())
    .environment(HarakaAIStore())
    .environment(WorkoutStore())
    .environment(NutritionStore())
    .preferredColorScheme(.dark)
}

extension WellnessStore {
    /// A store that has already started loading the sample data, for previews of pushed screens.
    static func preview() -> WellnessStore {
        let store = WellnessStore()
        Task { await store.load() }
        return store
    }
}
