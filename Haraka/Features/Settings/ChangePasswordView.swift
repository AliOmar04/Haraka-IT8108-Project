import SwiftUI

/// Change Password · Owner: Tariq. Current password, new password with a strength label, and a
/// confirmation. The button spins, turns green with "Password changed" and the screen closes.
struct ChangePasswordView: View {
    @Environment(AccountSettingsStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.floatingTabBarHeight) private var tabBarHeight
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var current = ""
    @State private var new = ""
    @State private var confirmation = ""
    @State private var problem: PasswordChangeError?
    @State private var isSaving = false
    @State private var didSave = false
    @State private var didFail = false

    private var strength: PasswordStrength { AccountValidation.passwordStrength(new) }
    private var canSave: Bool { !current.isEmpty && !new.isEmpty && !confirmation.isEmpty && !isSaving }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                LabeledField(label: "Current password", error: problem == .wrongCurrentPassword ? "That isn't your current password." : nil) {
                    PasswordField(prompt: "Current password", text: $current)
                        .accessibilityIdentifier("password.current")
                }

                LabeledField(label: "New password", error: newPasswordError) {
                    PasswordField(prompt: "New password", text: $new, isNewPassword: true)
                        .accessibilityIdentifier("password.new")
                }
                if !new.isEmpty {
                    Text(strength.title)
                        .font(.haraka.caption)
                        .foregroundStyle(strength >= .fair ? Color.success : Color.textSecondary)
                        .accessibilityIdentifier("password.strength")
                }

                LabeledField(label: "Confirm new password", error: problem == .confirmationDoesNotMatch ? "The passwords don't match." : nil) {
                    PasswordField(prompt: "Confirm new password", text: $confirmation, isNewPassword: true)
                        .accessibilityIdentifier("password.confirm")
                }

                // iPad: right below the form, not at the far end of a tall screen.
                if sizeClass == .regular {
                    saveButton.padding(.top, Spacing.small)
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
                saveButton
                    .frame(maxWidth: Size.controlMaxWidth)
                    .screenMargins()
                    .padding(.top, Spacing.small)
                    .padding(.bottom, tabBarHeight + Spacing.small)
            }
        }
        .navigationTitle("Change Password")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Couldn't change your password", isPresented: $didFail) {
            Button("OK") {}
        } message: {
            Text("Please try again.")
        }
    }

    private var saveButton: some View {
        PrimaryButton("Change Password", isLoading: isSaving, isSuccess: didSave, successTitle: "Password changed") { save() }
            .disabled(!canSave && !didSave)
            .accessibilityIdentifier("password.save")
    }

    private var newPasswordError: LocalizedStringResource? {
        switch problem {
        case .tooShort: "Use at least \(AccountValidation.minimumPasswordLength) characters."
        case .sameAsCurrent: "Choose a password you haven't used here."
        default: nil
        }
    }

    private func save() {
        guard canSave else { return }
        isSaving = true
        problem = nil
        Task {
            do {
                try await store.changePassword(current: current, new: new, confirmation: confirmation)
                isSaving = false
                didSave = true
                try? await Task.sleep(for: .seconds(1.2))
                dismiss()
            } catch let error as PasswordChangeError {
                isSaving = false
                problem = error
            } catch {
                isSaving = false
                didFail = true
            }
        }
    }
}

#Preview("Change Password") {
    NavigationStack {
        ChangePasswordView()
    }
    .environment(AccountSettingsStore())
}
