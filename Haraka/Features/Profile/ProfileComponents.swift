import SwiftUI

/// The pieces every role's Profile screen is built from: who is signed in, a few facts about
/// their role, a link to Account Settings and Sign out. Owner: Tariq.

/// The avatar, name and role of the signed-in person.
struct ProfileIdentityCard: View {
    let name: String
    let role: UserRole
    var email: String?

    var body: some View {
        HarakaCard {
            HStack(spacing: Spacing.cardGap) {
                Text(verbatim: String(name.prefix(1)).uppercased())
                    .font(.haraka.title)
                    .foregroundStyle(.textPrimary)
                    .frame(width: Size.iconCircle, height: Size.iconCircle)
                    .background(.border, in: .circle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: name)
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    Text(role.title)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                    if let email, !email.isEmpty {
                        Text(verbatim: email)
                            .font(.haraka.caption)
                            .foregroundStyle(.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("profile.header")
    }
}

/// One line of a facts card: a label and its value.
struct ProfileFact: Identifiable {
    let label: LocalizedStringKey
    let value: String
    var id: String { "\(label)" }
}

/// A titled card of label and value rows.
struct ProfileFactsCard: View {
    let title: LocalizedStringKey
    let facts: [ProfileFact]
    let identifier: String
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text(title)
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if sizeClass == .regular && !typeSize.isAccessibilitySize {
                    tiles
                } else {
                    rows
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier(identifier)
    }

    /// iPad: each value under its label, three across. In full-width rows they sit far apart.
    private var tiles: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.cardPadding, alignment: .topLeading), count: 3),
            alignment: .leading, spacing: Spacing.cardPadding
        ) {
            ForEach(Array(facts.enumerated()), id: \.offset) { _, fact in
                VStack(alignment: .leading, spacing: 2) {
                    Text(fact.label)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                    Text(verbatim: fact.value)
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, Spacing.small)
    }

    private var rows: some View {
        ForEach(Array(facts.enumerated()), id: \.offset) { index, fact in
            if index > 0 { Divider() }
            HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                Text(fact.label)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                Spacer(minLength: Spacing.small)
                Text(verbatim: fact.value)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textPrimary)
                    .multilineTextAlignment(.trailing)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// Signs out and goes back to the sign-in screen, after the person confirms it. On every role's
/// Profile. (Kept the old accessibility identifier so the UI tests that switch role still work.)
struct SwitchRoleButton: View {
    @Environment(AppState.self) private var appState
    @State private var isConfirming = false

    var body: some View {
        SecondaryButton("Sign out", symbol: .signOut) {
            isConfirming = true
        }
        .frame(maxWidth: Size.controlMaxWidth)
        .accessibilityIdentifier("devLauncher.switchRole")
        // The standard iOS confirmation: a sheet from the bottom on iPhone, a popover on iPad.
        .confirmationDialog("Sign out of Haraka?", isPresented: $isConfirming, titleVisibility: .visible) {
            Button("Sign Out", role: .destructive) {
                Task {
                    try? await appState.signOut()
                }
            }
            .accessibilityIdentifier("signOut.confirm")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You'll need your email and password to sign in again.")
        }
    }
}

/// Every role's Profile screen: the content, then Account settings and Sign out. All of it sits
/// in one scroll view, so nothing stays fixed while the rest moves.
struct ProfileScaffold<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                content
                SettingsLinkRow(route: .account, symbol: .settings, title: "Account settings", subtitle: "Profile, password and notifications", identifier: "profile.accountSettings")
                SwitchRoleButton()
                    .frame(maxWidth: .infinity)
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .clearsFloatingTabBar()
        .background(.appBackground)
        .navigationTitle("Profile")
        .navigationBarTitleDisplayMode(.large)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { NotificationBellButton() } }
        .settingsDestinations()
    }
}
