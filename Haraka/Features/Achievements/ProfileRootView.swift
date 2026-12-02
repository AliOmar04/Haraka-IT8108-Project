import SwiftUI

struct ProfileRootView: View {
    @Environment(AppState.self) private var appState
    let achievements: AchievementStore
    let nutrition: NutritionStore
    let workouts: WorkoutStore

    @State private var editing = false
    @State private var draftName = ""
    @State private var confirmingSignOut = false
    @State private var signOutFailed = false

    var body: some View {
        @Bindable var nutrition = nutrition
        List {
            Section {
                LabeledContent("Member", value: achievements.displayName ?? appState.currentUser?.name ?? "")
                LevelProgressView(store: achievements)
                Button("Edit Name") {
                    draftName = achievements.displayName ?? appState.currentUser?.name ?? ""
                    editing = true
                }
            }
            Section("Activity") {
                LabeledContent("Workouts", value: achievements.workoutCount.formatted())
                LabeledContent("Current streak", value: "\(achievements.streak) days")
                LabeledContent("Badges earned", value: achievements.earned.count.formatted())
                NavigationLink("Achievements") {
                    AchievementsView(store: achievements, workouts: workouts)
                }
            }
            Section("Preferences") {
                Toggle("Ramadan Mode", isOn: $nutrition.ramadan)
            }
            Section {
                Button("Sign Out", role: .destructive) { confirmingSignOut = true }
                #if DEBUG
                SwitchRoleButton()
                #endif
            }
        }
        .tint(.primaryAction)
        .navigationTitle("Profile")
        .alert("Edit Name", isPresented: $editing) {
            TextField("Name", text: $draftName)
            Button("Save") { achievements.rename(draftName) }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Sign out of Haraka?", isPresented: $confirmingSignOut, titleVisibility: .visible) {
            Button("Sign Out", role: .destructive) {
                Task {
                    do { try await appState.signOut() }
                    catch { signOutFailed = true }
                }
            }
        }
        .alert("Couldn’t sign out", isPresented: $signOutFailed) {
            Button("OK", role: .cancel) {}
        }
    }
}

private struct LevelProgressView: View {
    let store: AchievementStore

    var body: some View {
        ProgressView(value: Double(store.xp % 100), total: 100) {
            Text("Level \(store.level)").font(.headline)
        } currentValueLabel: {
            Text("\(store.xp % 100) / 100 XP")
        }
        .tint(.reward)
    }
}

private struct AchievementsView: View {
    let store: AchievementStore
    let workouts: WorkoutStore
    @State private var category: Category = .badges

    private enum Category: String, CaseIterable {
        case badges = "Badges"
        case milestones = "Milestones"
        case records = "Records"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                HarakaCard { LevelProgressView(store: store) }
                Picker("Achievement category", selection: $category) {
                    ForEach(Category.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                switch category {
                case .badges: badges
                case .milestones:
                    HarakaCard {
                        VStack(alignment: .leading, spacing: Spacing.small) {
                            LabeledContent("Total XP", value: store.xp.formatted())
                            LabeledContent("Workouts", value: store.workoutCount.formatted())
                            LabeledContent("Current streak", value: "\(store.streak) days")
                        }
                    }
                case .records:
                    HarakaCard {
                        let weights = workouts.bestWeights
                        VStack(alignment: .leading, spacing: Spacing.small) {
                            if weights.isEmpty { Text("No workout records yet").foregroundStyle(.secondary) }
                            ForEach(weights.keys.sorted(), id: \.self) { id in
                                if let weight = weights[id] {
                                    let exercise = workouts.exercises.first { $0.id == id }
                                    LabeledContent(exercise?.name ?? id, value: "\(weight.formatted()) kg")
                                }
                            }
                        }
                    }
                }
            }
            .screenMargins()
            .padding(.vertical, Spacing.cardGap)
        }
        .background(.appBackground)
        .navigationTitle("Achievements")
    }

    private var badges: some View {
        VStack(alignment: .leading, spacing: Spacing.cardGap) {
            CardGrid {
                ForEach(AchievementBadge.allCases) { badge in
                    HarakaCard {
                        VStack(alignment: .leading, spacing: Spacing.small) {
                            let earned = store.earned.contains(badge)
                            Label {
                                Text(badge.title)
                            } icon: {
                                Image(systemName: earned ? badge.symbol : "lock")
                                    .foregroundStyle(Color.reward)
                            }
                            .font(.headline)
                            Text(badge.requirement).foregroundStyle(.secondary)
                            Text(earned ? "Earned" : "Locked").font(.caption)
                        }
                    }
                }
            }
            if let next = AchievementBadge.allCases
                .filter({ !store.earned.contains($0) })
                .max(by: { Double(store.progress(for: $0)) / Double($0.target) < Double(store.progress(for: $1)) / Double($1.target) }) {
                HarakaCard {
                    ProgressView(value: Double(store.progress(for: next)), total: Double(next.target)) {
                        Text("Next badge · \(Text(next.title))")
                    } currentValueLabel: {
                        Text("\(store.progress(for: next)) / \(next.target)")
                    }
                    .tint(.reward)
                }
            }
        }
    }
}

struct BadgeUnlockedView: View {
    let badge: AchievementBadge
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: Spacing.cardGap) {
            Image(systemName: badge.symbol)
                .font(.system(size: 56))
                .foregroundStyle(.reward)
                .accessibilityHidden(true)
            Text("Badge Unlocked").font(.title2.bold())
            Text(badge.title).font(.headline)
            Text(badge.requirement).multilineTextAlignment(.center)
            Text("+\(badge.reward) XP").font(.headline).foregroundStyle(.reward)
            ShareLink(item: String(localized: "I earned the \(String(localized: badge.title)) badge in Haraka!"))
            PrimaryButton("Done", action: onDone)
                .accessibilityIdentifier("achievements.unlock.done")
        }
        .frame(maxWidth: 400)
        .padding(Spacing.screenMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.appBackground)
    }
}
