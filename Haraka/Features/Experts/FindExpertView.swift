import SwiftUI

/// Screen 14.1 Find an Expert · Feature F14 · Owner: Tariq.
///
/// A marketplace of verified fitness coaches and nutrition advisors. The member switches between the two
/// kinds, searches by name or specialty, narrows the list with filter chips, and opens an expert's profile.
struct FindExpertView: View {
    @Environment(ExpertStore.self) private var store
    @Environment(\.floatingTabBarHeight) private var tabBarHeight

    @State private var kind: ExpertKind = .fitnessCoach
    @State private var query = ""
    @State private var filters: Set<ExpertFilter> = []

    private var results: [Expert] {
        store.experts(of: kind, matching: query, filters: filters)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                // The member's booked sessions, with Cancel. Hidden until something is booked.
                UpcomingSessionsCard(title: "Your upcoming sessions")
                // Finished sessions, each with Review. Hidden until one has finished.
                PastSessionsCard()

                Picker("Expert type", selection: $kind) {
                    ForEach(ExpertKind.allCases) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("findExpert.kind")

                filterChips

                if !store.hasLoaded {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, Spacing.cardGap * 3)
                } else if store.didFailToLoad {
                    ContentUnavailableView {
                        Label("Couldn't load experts", symbol: .verify)
                    } description: {
                        Text("Please try again.")
                    } actions: {
                        Button("Try Again") { Task { await store.load() } }
                    }
                } else if results.isEmpty {
                    ContentUnavailableView {
                        Label("No experts found", symbol: .search)
                    } description: {
                        Text("Try another search or remove a filter.")
                    }
                } else {
                    ForEach(results) { expert in
                        ExpertRow(expert: expert)
                    }
                }
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        // Pushed under the floating tab bar, so leave room for it at the bottom.
        .contentMargins(.bottom, tabBarHeight, for: .scrollContent)
        .background(.appBackground)
        .navigationTitle("Find an Expert")
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $query, prompt: "Search by name or specialty")
        .task {
            await store.refresh()
        }
    }

    private var filterChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.small) {
                ForEach(ExpertFilter.allCases) { filter in
                    SelectableChip(Text(filter.title), isSelected: filters.contains(filter)) {
                        if filters.contains(filter) {
                            filters.remove(filter)
                        } else {
                            filters.insert(filter)
                        }
                    }
                    .accessibilityIdentifier("findExpert.filter.\(filter.rawValue)")
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

/// One expert in the list: name with the verified badge, specialties, rating and price.
private struct ExpertRow: View {
    let expert: Expert
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        NavigationLink(value: TrainDestination.expertProfile(name: expert.name, id: expert.id)) {
            HarakaCard {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                        Text(verbatim: expert.name)
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        if expert.isVerified {
                            Label("Verified", symbol: .verify)
                                .labelStyle(.iconOnly)
                                .foregroundStyle(.success)
                        }
                        Spacer(minLength: 0)
                        Image(symbol: .disclosure)
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                            .accessibilityHidden(true)
                    }
                    if let gender = expert.gender {
                        Text(gender.title)
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                            .accessibilityIdentifier("findExpert.gender.\(expert.id)")
                    }
                    if !expert.specialties.isEmpty {
                        Text(verbatim: expert.specialties.joined(separator: " · "))
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                    HStack(spacing: Spacing.xSmall) {
                        Image(symbol: .rating)
                            .foregroundStyle(.igniteStrong)
                            .accessibilityHidden(true)
                        Text(verbatim: "\(expert.ratingText) · \(expert.priceText)")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                    // iPad has room to say more about each expert before opening their profile.
                    if sizeClass == .regular {
                        if !expert.bio.isEmpty {
                            Text(verbatim: expert.bio)
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textPrimary)
                                .lineLimit(3)
                                .multilineTextAlignment(.leading)
                                .padding(.top, Spacing.xSmall)
                        }
                        Text("\(expert.yearsExperience) years · \(expert.languages.joined(separator: ", "))")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the expert's profile")
        .accessibilityIdentifier("findExpert.row.\(expert.id)")
    }
}

extension Expert {
    /// "4.9 · 86 reviews", or "New" before the first review.
    var ratingText: String {
        reviewCount == 0
            ? String(localized: "New")
            : "\(rating.formatted(.number.precision(.fractionLength(1)))) · \(reviewCount) reviews"
    }

    var priceText: String {
        pricePerSession == 0 ? String(localized: "Free") : "\(pricePerSession) BD"
    }
}

extension ExpertKind {
    var title: LocalizedStringKey {
        switch self {
        case .fitnessCoach: "Fitness Coaches"
        case .nutritionAdvisor: "Nutrition Advisors"
        }
    }
}

extension ExpertFilter {
    var title: LocalizedStringKey {
        switch self {
        case .female: "Female coach"
        case .arabic: "Arabic"
        case .beginner: "Beginner"
        case .budget: "Up to 10 BD"
        }
    }
}

#Preview("Find an Expert") {
    NavigationStack {
        FindExpertView()
    }
    .environment(previewExpertStore())
}

#Preview("Find an Expert — Dark") {
    NavigationStack {
        FindExpertView()
    }
    .environment(previewExpertStore())
    .preferredColorScheme(.dark)
}

/// A store with the sample experts already loaded, for previews.
@MainActor
private func previewExpertStore() -> ExpertStore {
    let store = ExpertStore()
    Task { await store.load() }
    return store
}
