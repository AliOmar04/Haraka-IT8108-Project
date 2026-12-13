import SwiftUI

/// The Verify tab, also opened from "Verify" on the Overview: experts waiting for a decision, oldest
/// first. Tapping one opens Expert Verification (Screen 15.3).
struct ApplicationQueueView: View {
    @Environment(AdminStore.self) private var store
    @Environment(\.floatingTabBarHeight) private var tabBarHeight

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                if !store.hasLoaded {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, Spacing.cardGap * 3)
                } else if store.didFailToLoad {
                    ContentUnavailableView {
                        Label("Couldn't load the applications", symbol: .verify)
                    } description: {
                        Text("Please try again.")
                    } actions: {
                        Button("Try Again") { Task { await store.load() } }
                    }
                } else if store.pendingApplications.isEmpty {
                    ContentUnavailableView {
                        Label("Everyone has been reviewed", symbol: .done)
                    } description: {
                        Text("New expert applications will show up here.")
                    }
                } else {
                    CardGrid {
                        ForEach(store.pendingApplications) { application in
                            NavigationLink(value: AdminRoute.application(application.id)) {
                                ApplicationRow(application: application)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("verify.row.\(application.id)")
                        }
                    }
                }
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .contentMargins(.bottom, tabBarHeight, for: .scrollContent)
        .background(.appBackground)
        .navigationTitle("Verify")
        .navigationBarTitleDisplayMode(.large)
        .task {
            if !store.hasLoaded { await store.load() }
        }
    }
}

extension ExpertKind {
    /// "Fitness Coach" or "Nutrition Advisor", for one person (the tabs use the plural).
    var singularTitle: LocalizedStringKey {
        switch self {
        case .fitnessCoach: "Fitness Coach"
        case .nutritionAdvisor: "Nutrition Advisor"
        }
    }

    /// The short title in front of a name: "Coach Reem A.", "Advisor Dana R.".
    var nameTitle: LocalizedStringKey {
        switch self {
        case .fitnessCoach: "Coach"
        case .nutritionAdvisor: "Advisor"
        }
    }
}

/// One applicant: who they are, what they applied as, and how long they have waited.
private struct ApplicationRow: View {
    let application: ExpertApplication

    var body: some View {
        HarakaCard {
            HStack(spacing: Spacing.cardGap) {
                ClientAvatar()

                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: application.name)
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    Text("\(Text(application.kind.singularTitle)) · \(application.appliedAt, format: .relative(presentation: .numeric, unitsStyle: .wide))")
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
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the application")
    }
}

#Preview("Applications") {
    NavigationStack {
        ApplicationQueueView()
    }
    .environment(AdminStore())
}
