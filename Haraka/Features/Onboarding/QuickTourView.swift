import SwiftUI

/// Screen 1.4 Quick Tour · Feature F1 · Owner: Naser. Shown once, after Goals (1.3).
///
/// Three short cards: what Haraka is, the Quick Log `+`, and the four colour-coded pillars of the
/// Wellness Score. The last card teaches the colour code used on every screen, so members later
/// recognise information at a glance. Skip is always available.
struct QuickTourView: View {
    @Environment(AppState.self) private var appState
    let user: User

    @State private var page = 0
    private let lastPage = 2

    var body: some View {
        VStack(spacing: Spacing.cardGap) {
            TabView(selection: $page) {
                welcomeCard.tag(0)
                quickLogCard.tag(1)
                pillarsCard.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .accessibilityIdentifier("tour.pages")

            PrimaryButton(page < lastPage ? "Next" : "Let's go") {
                if page < lastPage {
                    withAnimation { page += 1 }
                } else {
                    finish()
                }
            }
            .frame(maxWidth: Size.controlMaxWidth)
            .screenMargins()
            .padding(.bottom, Spacing.cardGap)
            .accessibilityIdentifier(page < lastPage ? "tour.next" : "tour.done")
        }
        .background(.appBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Skip", action: finish)
                    .accessibilityIdentifier("tour.skip")
            }
        }
    }

    private func finish() {
        Task { await appState.finishOnboarding(for: user) }
    }

    // MARK: Cards

    private var welcomeCard: some View {
        card(
            title: "Move together",
            message: "Track workouts, meals, sleep and mood in one place, and do it with friends, groups and verified coaches."
        ) {
            Image(.harakaLogo)
                .resizable()
                .scaledToFit()
                .frame(width: 120, height: 120)
                .accessibilityHidden(true)
        }
    }

    private var quickLogCard: some View {
        card(
            title: "Log anything in one tap",
            message: "The orange + next to the tab bar opens Quick Log on every screen: water, a meal, a workout, your mood or last night's sleep."
        ) {
            Image(symbol: .add)
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(.textOnAction)
                .frame(width: 104, height: 104)
                .background(.primaryAction, in: .circle)
                .accessibilityHidden(true)
        }
    }

    private var pillarsCard: some View {
        card(
            title: "Four pillars, four colours",
            message: "Your Wellness Score combines everything you do. Each pillar keeps the same colour everywhere in Haraka, so you always know what you're looking at."
        ) {
            VStack(spacing: Spacing.cardGap) {
                WellnessRings(scores: PillarScores(move: 85, eat: 74, rest: 68, mind: 80), size: 150)
                    .accessibilityHidden(true)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: Spacing.small) {
                    ForEach(Pillar.allCases) { pillar in
                        pillarTile(pillar)
                    }
                }
            }
        }
    }

    private func pillarTile(_ pillar: Pillar) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label {
                Text(pillar.title)
            } icon: {
                Image(symbol: pillar.icon)
            }
            .font(.haraka.headline)
            .foregroundStyle(pillar.strong)
            Text(description(for: pillar))
                .font(.haraka.caption)
                .foregroundStyle(.textSecondary)
        }
        .padding(Spacing.cardGap)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(pillar.tint, in: .rect(cornerRadius: Radius.small + 2, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func description(for pillar: Pillar) -> LocalizedStringResource {
        switch pillar {
        case .move: "Workouts & steps"
        case .eat: "Meals & nutrition"
        case .rest: "Sleep & recovery"
        case .mind: "Mood & mindfulness"
        }
    }

    private func card(
        title: LocalizedStringKey, message: LocalizedStringKey, @ViewBuilder art: () -> some View
    ) -> some View {
        ScrollView {
            VStack(spacing: Spacing.cardGap * 2) {
                art()
                VStack(spacing: Spacing.small) {
                    Text(title)
                        .font(.haraka.largeTitle)
                        .foregroundStyle(.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text(message)
                        .font(.haraka.body)
                        .foregroundStyle(.textSecondary)
                }
                .multilineTextAlignment(.center)
            }
            .frame(maxWidth: Size.controlMaxWidth)
            .frame(maxWidth: .infinity)
            .screenMargins()
            .padding(.top, Spacing.cardGap * 2)
            // Room for the page dots.
            .padding(.bottom, Spacing.cardGap * 4)
        }
        .centersShortContent()
        .scrollBounceBehavior(.basedOnSize)
    }
}

#Preview("Quick Tour") {
    NavigationStack {
        QuickTourView(user: MockSessionService.sampleUser(for: .member))
    }
    .environment(AppState())
}

#Preview("Quick Tour — Dark") {
    NavigationStack {
        QuickTourView(user: MockSessionService.sampleUser(for: .member))
    }
    .environment(AppState())
    .preferredColorScheme(.dark)
}
