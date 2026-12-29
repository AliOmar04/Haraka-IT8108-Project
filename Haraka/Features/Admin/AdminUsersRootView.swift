import SwiftUI

/// Admin › Users tab root — Screen 15.5 Suspended and Banned Users · Feature F15 · Owner: Tariq.
/// Lists every suspension and ban that is in force, with who, why and until when, and lets the
/// admin lift one early. A lifted or finished decision leaves the list.
struct AdminUsersRootView: View {
    @Environment(AdminStore.self) private var store
    @Environment(\.floatingTabBarHeight) private var tabBarHeight

    @State private var sanctionToLift: UserSanction?
    @State private var failedToLift = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                if !store.hasLoaded {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, Spacing.cardGap * 3)
                } else if store.activeSanctions.isEmpty {
                    ContentUnavailableView {
                        Label("No suspended or banned users", symbol: .done)
                    } description: {
                        Text("Suspend or ban a user from a report. They will be listed here.")
                    }
                    .accessibilityIdentifier("users.empty")
                } else {
                    ForEach(store.activeSanctions) { sanction in
                        row(for: sanction)
                    }
                }
            }
            .harakaAnimation(Motion.standard, value: store.activeSanctions.map(\.id))
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .contentMargins(.bottom, tabBarHeight, for: .scrollContent)
        .background(.appBackground)
        .navigationTitle("Users")
        .navigationBarTitleDisplayMode(.large)
        .task {
            if !store.hasLoaded { await store.load() }
        }
        .confirmationDialog(
            "Lift this decision?",
            isPresented: Binding(get: { sanctionToLift != nil }, set: { if !$0 { sanctionToLift = nil } }),
            titleVisibility: .visible,
            presenting: sanctionToLift
        ) { sanction in
            Button("Lift for \(sanction.userHandle)") { lift(sanction) }
                .accessibilityIdentifier("users.confirmLift")
            Button("Keep", role: .cancel) {}
        } message: { sanction in
            Text("\(sanction.userHandle) can use Haraka again straight away.")
        }
        .alert("Couldn't lift this decision", isPresented: $failedToLift) {
            Button("OK") {}
        } message: {
            Text("Please try again.")
        }
    }

    private func row(for sanction: UserSanction) -> some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                // Stacks at accessibility sizes so the handle and the pill are not cut off.
                AccessibleRow {
                    Text(verbatim: sanction.userHandle)
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ReportPill(
                        text: sanction.kind == .ban ? Text("Banned") : Text("Suspended"),
                        style: sanction.kind == .ban ? .dark : .caution
                    )
                }
                if let endsAt = sanction.endsAt {
                    Text("Until \(endsAt.formatted(date: .abbreviated, time: .omitted))")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                } else {
                    Text("Until an admin lifts it")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                Text(sanction.reason.title)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textPrimary)
                if !sanction.note.isEmpty {
                    Text(verbatim: sanction.note)
                        .font(.haraka.caption)
                        .foregroundStyle(.textSecondary)
                }
                Button("Lift", role: .destructive) { sanctionToLift = sanction }
                    .font(.haraka.subheadline)
                    .frame(minHeight: Size.minTouchTarget)
                    .accessibilityIdentifier("users.lift.\(sanction.userHandle)")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("users.row.\(sanction.userHandle)")
    }

    private func lift(_ sanction: UserSanction) {
        Task {
            do {
                try await store.lift(sanction.id)
            } catch {
                failedToLift = true
            }
        }
    }
}

#Preview("Users") {
    NavigationStack {
        AdminUsersRootView()
    }
    .environment(AdminStore())
}
