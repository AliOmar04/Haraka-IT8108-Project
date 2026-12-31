import SwiftUI

/// Screen 9.1 Achievements · Goals, Habits & Achievements · Owner: Mohammed. Opened from Profile.
///
/// The level and XP bar, then badges (earned solid, locked dashed), milestones and personal records.
struct AchievementsView: View {
    @Environment(AchievementStore.self) private var store
    @Environment(WorkoutStore.self) private var workouts
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    private enum Section: CaseIterable, Identifiable {
        case badges, milestones, records
        var id: Self { self }

        var title: LocalizedStringKey {
            switch self {
            case .badges: "Badges"
            case .milestones: "Milestones"
            case .records: "Records"
            }
        }
    }

    @State private var section = Section.badges
    @State private var openBadge: Badge?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                LevelCard(xp: store.xp)
                if store.didFailToLoad {
                    ContentUnavailableView {
                        Label("Couldn't load your badges", symbol: .record)
                    } actions: {
                        Button("Try Again") { Task { await store.load() } }
                    }
                } else {
                    Picker("Section", selection: $section) {
                        ForEach(Section.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("achievements.section")
                    switch section {
                    case .badges:
                        badges
                        if sizeClass == .regular { lockedBadges }
                    case .milestones:
                        milestones
                        // iPad has room for both, so neither leaves half the page empty.
                        if sizeClass == .regular {
                            SectionHeader("Records").padding(.top, Spacing.small)
                            records
                        }
                    case .records:
                        records
                        if sizeClass == .regular {
                            SectionHeader("Milestones").padding(.top, Spacing.small)
                            milestones
                        }
                    }
                }
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .clearsFloatingTabBar()
        .background(.appBackground)
        .navigationTitle("Achievements")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $openBadge) { BadgeDetailSheet(badge: $0) }
    }

    // MARK: Badges

    /// Fewer, wider columns at accessibility text sizes, so badge names aren't split mid-word.
    private var badgeColumns: Int {
        if typeSize.isAccessibilitySize { return 2 }
        return sizeClass == .regular ? 6 : 4
    }

    @ViewBuilder
    private var badges: some View {
        LazyVGrid(
            // 12 badges: three full rows on iPhone, two on iPad.
            columns: Array(
                repeating: GridItem(.flexible(), spacing: Spacing.small, alignment: .top),
                count: badgeColumns
            ),
            spacing: Spacing.cardPadding
        ) {
            ForEach(Badge.allCases) { badge in
                let isEarned = store.earned[badge] != nil
                Button {
                    openBadge = badge
                } label: {
                    VStack(spacing: Spacing.small) {
                        BadgeMedal(badge: badge, isEarned: isEarned)
                        Text(badge.title)
                            .font(.haraka.caption)
                            .foregroundStyle(isEarned ? .textPrimary : .textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
                }
                .buttonStyle(HarakaPressStyle())
                .accessibilityLabel(Text(badge.title))
                .accessibilityValue(isEarned ? "Earned" : "Locked, \(store.progress(of: badge)) of \(badge.target)")
                .accessibilityIdentifier("achievements.badge.\(badge.rawValue)")
            }
        }
        .padding(.vertical, Spacing.small)

        if let next = store.nextBadge {
            HarakaCard {
                HStack(spacing: Spacing.cardGap) {
                    Image(symbol: next.symbol)
                        .foregroundStyle(next.strong)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        Text("Next: \(Text(next.title))")
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        ProgressBar(value: Double(store.progress(of: next)) / Double(next.target), tint: .igniteStrong)
                    }
                    CountPill(value: store.progress(of: next), goal: next.target)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("achievements.next")
        }
    }

    /// iPad: how to earn each badge that is still locked, and how far along it is.
    @ViewBuilder
    private var lockedBadges: some View {
        let locked = Badge.allCases.filter { store.earned[$0] == nil && $0 != store.nextBadge }
        if !locked.isEmpty {
            SectionHeader("Still to earn")
                .padding(.top, Spacing.small)
            CardGrid {
                ForEach(locked) { badge in
                    HarakaCard {
                        VStack(alignment: .leading, spacing: Spacing.small) {
                            HStack {
                                Label { Text(badge.title) } icon: { Image(symbol: badge.symbol) }
                                    .font(.haraka.headline)
                                    .foregroundStyle(.textPrimary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                CountPill(value: store.progress(of: badge), goal: badge.target)
                            }
                            Text(badge.requirement)
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                            ProgressBar(value: Double(store.progress(of: badge)) / Double(badge.target), tint: .igniteStrong)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("achievements.locked.\(badge.rawValue)")
                }
            }
        }
    }

    // MARK: Milestones

    private var milestones: some View {
        CardGrid {
            ForEach(Milestone.all(for: store.stats)) { milestone in
                HarakaCard {
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        HStack {
                            Label(title(milestone.kind), symbol: symbol(milestone.kind))
                                .font(.haraka.headline)
                                .foregroundStyle(.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            CountPill(value: milestone.value, goal: milestone.goal)
                        }
                        ProgressBar(value: Double(milestone.value) / Double(milestone.goal), tint: .igniteStrong)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("achievements.milestone.\(milestone.kind.rawValue)")
            }
        }
    }

    private func title(_ kind: Milestone.Kind) -> LocalizedStringKey {
        switch kind {
        case .workouts: "Workouts finished"
        case .habits: "Habits completed"
        case .streak: "Longest streak in days"
        case .challenges: "Challenges finished"
        }
    }

    private func symbol(_ kind: Milestone.Kind) -> AppSymbol {
        switch kind {
        case .workouts: .train
        case .habits: .habits
        case .streak: .move
        case .challenges: .record
        }
    }

    // MARK: Personal records

    @ViewBuilder
    private var records: some View {
        let records = ExerciseRecord.all(in: workouts.history)
        if records.isEmpty {
            ContentUnavailableView(
                "No records yet", systemImage: AppSymbol.record.rawValue,
                description: Text("Finish a strength workout and your best weights show up here.")
            )
        } else {
            CardGrid {
                ForEach(records) { record in
                    HarakaCard {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: record.name)
                                    .font(.haraka.headline)
                                    .foregroundStyle(.textPrimary)
                                Text(record.date, format: .dateTime.day().month().year())
                                    .font(.haraka.subheadline)
                                    .foregroundStyle(.textSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(HabitFormat.kilograms(record.weight)) × \(record.reps)")
                                .font(.haraka.headline)
                                .foregroundStyle(.igniteStrong)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("achievements.record.\(record.id)")
                }
            }
        }
    }
}

/// The level, its title and the XP to the next one. Used on Achievements and Profile.
struct LevelCard: View {
    let xp: Int

    var body: some View {
        let level = XPMath.level(for: xp)
        VStack(alignment: .leading, spacing: Spacing.small) {
            Label {
                Text("Level \(level) · \(Text(XPMath.title(forLevel: level)))")
                    .foregroundStyle(.textPrimary)
            } icon: {
                Image(symbol: .favoriteOutline).foregroundStyle(.igniteStrong)
            }
            .font(.haraka.headline)
            ProgressBar(value: XPMath.share(of: xp), tint: .igniteStrong)
            Text("\(xp.formatted()) / \(XPMath.xpToReach(level: level + 1).formatted()) XP to Level \(level + 1)")
                .font(.haraka.subheadline)
                .foregroundStyle(.textPrimary)
                .monospacedDigit()
        }
        .padding(Spacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.igniteTint, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("achievements.level")
    }
}

/// "22/30" in a small grey capsule.
private struct CountPill: View {
    let value: Int
    let goal: Int

    var body: some View {
        Text("\(value)/\(goal)")
            .font(.haraka.pill)
            .foregroundStyle(.textPrimary)
            .monospacedDigit()
            .padding(.horizontal, Spacing.cardGap)
            .frame(minHeight: Size.pillHeight)
            .background(.border, in: .capsule)
            .fixedSize()
    }
}

/// How to earn a badge, or when it was earned.
private struct BadgeDetailSheet: View {
    @Environment(AchievementStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let badge: Badge

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.cardGap) {
                    BadgeMedal(badge: badge, isEarned: store.earned[badge] != nil, size: 96)
                    Text(badge.title)
                        .font(.haraka.title)
                        .foregroundStyle(.textPrimary)
                    Text(badge.requirement)
                        .font(.haraka.body)
                        .foregroundStyle(.textSecondary)
                        .accessibilityIdentifier("badge.requirement")
                    if let date = store.earned[badge] {
                        Text("Earned on \(date.formatted(.dateTime.day().month().year()))")
                            .font(.haraka.headline)
                            .foregroundStyle(.success)
                    } else {
                        ProgressBar(value: Double(store.progress(of: badge)) / Double(badge.target), tint: .igniteStrong)
                        Text("\(store.progress(of: badge)) of \(badge.target)")
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                            .accessibilityIdentifier("badge.progress")
                    }
                    Text("+\(badge.xp) XP")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .screenMargins()
            }
            .background(.appBackground)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("badge.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    @Previewable @State var store = AchievementStore()
    NavigationStack { AchievementsView() }
        .environment(store)
        .environment(WorkoutStore())
        .task { await store.load() }
}

#Preview("Dark") {
    @Previewable @State var store = AchievementStore()
    NavigationStack { AchievementsView() }
        .environment(store)
        .environment(WorkoutStore())
        .task { await store.load() }
        .preferredColorScheme(.dark)
}
