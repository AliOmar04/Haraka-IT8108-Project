import FirebaseAuth
@preconcurrency import FirebaseFirestore
import SwiftUI

/// A suspension or ban an admin put on the signed-in account (Feature 15), as saved in `users/{id}.sanction`.
struct AccountRestriction: Equatable, Sendable {
    var kind: UserSanction.Kind
    var reason: SanctionReason?
    var note: String
    /// When a suspension ends. A ban has none.
    var endsAt: Date?

    /// Nil when there is no decision, or it was lifted.
    init?(_ stored: [String: Any]?) {
        guard let stored,
              (stored["isLifted"] as? Bool) != true,
              let kind = (stored["kind"] as? String).flatMap(UserSanction.Kind.init(rawValue:)) else { return nil }
        self.kind = kind
        reason = (stored["reason"] as? String).flatMap(SanctionReason.init(rawValue:))
        note = stored["note"] as? String ?? ""
        endsAt = (stored["endsAt"] as? Timestamp)?.dateValue()
    }

    func isActive(at date: Date) -> Bool {
        guard let endsAt else { return true }
        return endsAt > date
    }
}

/// Shows the signed-in member, coach or advisor their app, or a full-screen notice while their
/// account is suspended or banned. It follows the account live, so an admin's decision takes
/// effect on the person's phone straight away, and lifting it gives the app back straight away.
/// With sample data (no Firebase account) it only shows the app.
struct AccountRestrictionGate<Content: View>: View {
    @ViewBuilder var content: Content

    /// The decision on the account, as last read; nil when there is none.
    @State private var restriction: AccountRestriction?
    /// Moves on when a suspension ends, so the app comes back by itself.
    @State private var now = Date.now

    var body: some View {
        Group {
            if let restriction, restriction.isActive(at: now) {
                AccountRestrictedView(restriction: restriction)
                    .transition(.opacity)
            } else {
                content
            }
        }
        .task { await follow() }
        .task(id: restriction) { await waitForTheEnd() }
    }

    /// Follows `users/{id}` while this view is on screen.
    private func follow() async {
        guard !FirebaseSetup.usesSampleData, let userID = Auth.auth().currentUser?.uid else { return }
        let document = Firestore.firestore().collection("users").document(userID)
        let changes = AsyncStream<AccountRestriction?> { continuation in
            let listener = document.addSnapshotListener { snapshot, _ in
                // A failed read keeps what was last known rather than letting someone in.
                guard let snapshot else { return }
                continuation.yield(AccountRestriction(snapshot.data()?["sanction"] as? [String: Any]))
            }
            continuation.onTermination = { _ in listener.remove() }
        }
        for await latest in changes {
            now = .now
            withAnimation { restriction = latest }
        }
    }

    /// Sleeps until a suspension ends, then checks again.
    private func waitForTheEnd() async {
        guard let endsAt = restriction?.endsAt, endsAt > .now else { return }
        try? await Task.sleep(for: .seconds(endsAt.timeIntervalSinceNow + 1))
        guard !Task.isCancelled else { return }
        withAnimation { now = .now }
    }
}

/// What a suspended or banned person sees instead of the app: why, until when, and Sign Out.
struct AccountRestrictedView: View {
    @Environment(AppState.self) private var appState
    let restriction: AccountRestriction

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.cardGap) {
                Image(symbol: .warning)
                    .font(.system(size: 56))
                    .foregroundStyle(.textSecondary)
                    .padding(.top, Spacing.cardGap * 3)
                    .accessibilityHidden(true)

                Text(restriction.kind == .ban ? "Your account is banned" : "Your account is suspended")
                    .font(.haraka.title)
                    .foregroundStyle(.textPrimary)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)

                Group {
                    if let endsAt = restriction.endsAt {
                        Text("You can use Haraka again on \(endsAt.formatted(date: .long, time: .shortened)).")
                    } else {
                        Text("An admin banned this account. You can't use Haraka until an admin lifts the ban.")
                    }
                }
                .font(.haraka.body)
                .foregroundStyle(.textSecondary)
                .multilineTextAlignment(.center)

                if restriction.reason != nil || !restriction.note.isEmpty {
                    HarakaCard {
                        VStack(alignment: .leading, spacing: Spacing.small) {
                            if let reason = restriction.reason {
                                LabeledContent("Reason") {
                                    Text(reason.title)
                                        .multilineTextAlignment(.trailing)
                                }
                            }
                            if !restriction.note.isEmpty {
                                Text(verbatim: restriction.note)
                                    .font(.haraka.subheadline)
                                    .foregroundStyle(.textSecondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                PrimaryButton("Sign Out", symbol: .signOut) {
                    Task { try? await appState.signOut() }
                }
                .frame(maxWidth: Size.controlMaxWidth)
                .accessibilityIdentifier("restricted.signOut")
            }
            .frame(maxWidth: .infinity)
            .screenMargins()
        }
        .background(.appBackground)
        .accessibilityIdentifier("restricted.screen")
    }
}

#Preview("Banned") {
    AccountRestrictedView(restriction: AccountRestriction(["kind": "ban", "reason": "spam", "note": "Repeated adverts."])!)
        .environment(AppState())
}
