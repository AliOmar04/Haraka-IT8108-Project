import SwiftUI

/// Admin › Users tab root — Screen 15.5 Users · Feature F15 · Owner: Tariq.
/// Every account with its role and whether it can use Haraka (Active, Suspended or Banned), with a
/// search and an All / Suspended / Banned filter. The admin suspends or bans an account with the
/// same sheet as from a report, and lifts a decision early. A lifted or finished decision stays as
/// history but no longer counts.
struct AdminUsersRootView: View {
    @Environment(AdminStore.self) private var store
    @Environment(\.floatingTabBarHeight) private var tabBarHeight

    @State private var search = ""
    /// Nil shows everyone.
    @State private var filter: AdminUserStatus?
    @State private var userToSanction: AdminUser?
    @State private var sanctionToLift: UserSanction?
    @State private var failedToLift = false

    private var shownUsers: [AdminUser] { store.users(matching: search, status: filter) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                filterPicker
                if !store.hasLoaded {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, Spacing.cardGap * 3)
                } else if shownUsers.isEmpty {
                    emptyState
                } else {
                    ForEach(shownUsers) { user in
                        row(for: user)
                    }
                }
            }
            .harakaAnimation(Motion.standard, value: shownUsers.map(\.id))
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .contentMargins(.bottom, tabBarHeight, for: .scrollContent)
        .background(.appBackground)
        .navigationTitle("Users")
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $search, prompt: "Search by name")
        // Pull down for accounts made since the list was loaded.
        .refreshable { await store.load() }
        .task {
            if !store.hasLoaded { await store.load() }
        }
        .sheet(item: $userToSanction) { user in
            SanctionSheet(userHandle: user.handle, userID: user.id)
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

    private var filterPicker: some View {
        Picker("Show", selection: $filter) {
            Text("All").tag(AdminUserStatus?.none)
            Text(AdminUserStatus.suspended.title).tag(Optional(AdminUserStatus.suspended))
            Text(AdminUserStatus.banned.title).tag(Optional(AdminUserStatus.banned))
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("users.filter")
    }

    @ViewBuilder
    private var emptyState: some View {
        if !search.trimmingCharacters(in: .whitespaces).isEmpty {
            ContentUnavailableView.search(text: search)
        } else {
            ContentUnavailableView {
                switch filter {
                case .suspended: Label("No suspended users", symbol: .done)
                case .banned: Label("No banned users", symbol: .done)
                case .active, nil: Label("No users yet", symbol: .community)
                }
            } description: {
                if filter != nil {
                    Text("Suspend or ban someone from a report or from All. They will be listed here.")
                }
            }
            .accessibilityIdentifier("users.empty")
        }
    }

    private func row(for user: AdminUser) -> some View {
        let sanction = store.activeSanction(for: user)
        return HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                // Stacks at accessibility sizes so the name and the pill are not cut off.
                AccessibleRow {
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text(verbatim: user.name)
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        Text("\(user.handle) · \(Text(user.role.title))")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    statusPill(store.status(of: user))
                }
                if let sanction {
                    details(of: sanction)
                    Button("Lift", role: .destructive) { sanctionToLift = sanction }
                        .font(.haraka.subheadline)
                        .frame(minHeight: Size.minTouchTarget)
                        .accessibilityIdentifier("users.lift.\(user.handle)")
                } else {
                    Button("Suspend or Ban") { userToSanction = user }
                        .font(.haraka.subheadline)
                        .frame(minHeight: Size.minTouchTarget)
                        .accessibilityIdentifier("users.sanction.\(user.handle)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("users.row.\(user.handle)")
    }

    private func statusPill(_ status: AdminUserStatus) -> some View {
        let style: ReportPill.Style = switch status {
        case .banned: .dark
        case .suspended: .caution
        case .active: .neutral
        }
        return ReportPill(text: Text(status.title), style: style)
    }

    @ViewBuilder
    private func details(of sanction: UserSanction) -> some View {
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
