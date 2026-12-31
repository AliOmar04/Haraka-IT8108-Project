import SwiftUI

/// Coach › Programs tab root — the coach's program library (Screen 13.2) · Feature F13 · Owner: Tariq.
/// Lists every program with its level, length and enrolled clients; opens the Program Builder.
struct ProgramsRootView: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        ProgramLibraryView()
            .task {
                if !store.hasLoaded { await store.load() }
            }
            .coachDestinations()
    }
}

/// The program library, shown as the Programs tab and when "My programs" is tapped on the
/// dashboard. Doesn't register destinations itself, so it works inside either tab.
struct ProgramLibraryView: View {
    @Environment(\.expertVerification) private var verification
    @Environment(CoachStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                // Only a verified coach creates and assigns programs (Feature 15).
                if !verification.isVerified {
                    VerificationRequiredNote(action: "create and assign programs")
                }
                if !store.hasLoaded {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, Spacing.cardGap * 3)
                } else if store.programs.isEmpty {
                    ContentUnavailableView {
                        Label("No programs yet", symbol: .programs)
                    } description: {
                        Text("Create a program to assign it to your clients.")
                    }
                } else {
                    CardGrid {
                        ForEach(store.programs) { program in
                            NavigationLink(value: CoachRoute.program(program.id)) {
                                ProgramCard(program: program)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("programs.\(program.name)")
                        }
                    }
                }
            }
            .screenMargins()
            .padding(.bottom, Spacing.cardGap)
        }
        .background(.appBackground)
        .clearsFloatingTabBar()
        .navigationTitle("Programs")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: CoachRoute.newProgram) {
                    Label("New Program", symbol: .add)
                }
                .disabled(!verification.isVerified)
                .accessibilityIdentifier("programs.new")
            }
        }
    }
}

/// One program: name, a Draft badge until it is assigned, its level and length, and who is enrolled.
private struct ProgramCard: View {
    let program: CoachProgram

    var body: some View {
        HarakaCard {
            HStack(spacing: Spacing.cardGap) {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                        Text(verbatim: program.name)
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        if program.isDraft {
                            Text("Draft")
                                .font(.haraka.caption)
                                .foregroundStyle(.textPrimary)
                                .padding(.horizontal, Spacing.small)
                                .padding(.vertical, 2)
                                .background(.border, in: .capsule)
                        }
                    }
                    program.summary
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                    if program.isDraft {
                        Text("Not assigned yet")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    } else {
                        Text("^[\(program.assignedClientIDs.count) clients](inflect: true) enrolled")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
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
    }
}

#Preview("Programs") {
    NavigationStack {
        ProgramsRootView()
    }
    .environment(CoachStore())
}

#Preview("Programs — Dark") {
    NavigationStack {
        ProgramsRootView()
    }
    .environment(CoachStore())
    .preferredColorScheme(.dark)
}
