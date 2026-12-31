import SwiftUI

/// Delete Account · Owner: Tariq. Explains what is lost and asks the member to type DELETE before
/// the account is removed and they are signed out. Deleting cannot be undone.
struct DeleteAccountView: View {
    @Environment(AccountSettingsStore.self) private var store
    @Environment(AppState.self) private var appState
    @Environment(\.floatingTabBarHeight) private var tabBarHeight
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// The word the member types to confirm.
    static let confirmationWord = "DELETE"

    @State private var typed = ""
    @State private var isDeleting = false
    @State private var didDelete = false
    @State private var didFail = false

    private var isConfirmed: Bool {
        typed.trimmingCharacters(in: .whitespaces).uppercased() == Self.confirmationWord
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                HarakaCard {
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        Label {
                            Text("This can't be undone")
                                .font(.haraka.headline)
                                .foregroundStyle(.textPrimary)
                        } icon: {
                            Image(symbol: .delete).foregroundStyle(.alert)
                        }
                        Text("Your profile, workouts, meals, posts and bookings are removed for good. Coaches and advisors you work with lose access to your progress.")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                LabeledField(label: "Type DELETE to confirm") {
                    TextField("DELETE", text: $typed)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("deleteAccount.field")
                }

                // iPad: right below the form, not at the far end of a tall screen.
                if sizeClass == .regular {
                    deleteButton.padding(.top, Spacing.small)
                }
            }
            .readableColumn()
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .background(.appBackground)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom) {
            if sizeClass != .regular {
                deleteButton
                    .frame(maxWidth: Size.controlMaxWidth)
                    .screenMargins()
                    .padding(.top, Spacing.small)
                    .padding(.bottom, tabBarHeight + Spacing.small)
            }
        }
        .navigationTitle("Delete Account")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Couldn't delete your account", isPresented: $didFail) {
            Button("OK") {}
        } message: {
            Text("Please try again.")
        }
    }

    private var deleteButton: some View {
        PrimaryButton("Delete My Account", isLoading: isDeleting, isSuccess: didDelete, successTitle: "Account deleted") { delete() }
            .disabled(!isConfirmed || isDeleting)
            .accessibilityIdentifier("deleteAccount.confirm")
    }

    private func delete() {
        guard isConfirmed, !isDeleting, !didDelete else { return }
        isDeleting = true
        Task {
            do {
                try await store.deleteAccount()
                isDeleting = false
                didDelete = true
                try? await Task.sleep(for: .seconds(1.2))
                try await appState.signOut()
            } catch {
                isDeleting = false
                didDelete = false
                didFail = true
            }
        }
    }
}

#Preview("Delete Account") {
    NavigationStack {
        DeleteAccountView()
    }
    .environment(AccountSettingsStore())
    .environment(AppState())
}
