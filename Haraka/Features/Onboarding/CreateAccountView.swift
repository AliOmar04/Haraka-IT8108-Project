import SwiftUI

/// Screen 1.2 Create Account & Choose Role · Feature F1 · Owner: Naser.
///
/// A short sign-up step: name, email, password (with a strength label), gender and the role. Members go
/// on to Goals (1.3) and the Quick Tour (1.4); coaches and advisors go straight to their
/// workspace, where an Admin verifies their certificates (Feature 15) before they take clients.
struct CreateAccountView: View {
    @Environment(AppState.self) private var appState
    @Binding var path: [OnboardingRoute]

    @State private var draft = AccountDraft()
    /// Field errors appear after the first Continue, not while the member is still typing.
    @State private var showsErrors = false
    @State private var serverError: SessionError?
    @State private var isCreating = false

    /// Admins are set up by the team, never from the app.
    private let roles: [UserRole] = [.member, .coach, .advisor]

    private var totalSteps: Int { draft.role == .member ? 3 : 1 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                StepBar(step: 1, total: totalSteps)

                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text("Create your account")
                        .font(.haraka.largeTitle)
                        .foregroundStyle(.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text("Step 1 of \(totalSteps)")
                        .font(.haraka.body)
                        .foregroundStyle(.textSecondary)
                }

                LabeledField(label: "Full name", error: nameError) {
                    TextField("Naser Alrayes", text: $draft.name)
                        .textContentType(.name)
                        .submitLabel(.next)
                        .accessibilityIdentifier("createAccount.name")
                }

                LabeledField(label: "Email", error: emailError) {
                    TextField("name@example.com", text: $draft.email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .accessibilityIdentifier("createAccount.email")
                }
                if serverError == .emailAlreadyInUse {
                    Button("Sign in instead") {
                        path.removeAll()
                    }
                    .font(.haraka.subheadline.weight(.semibold))
                    .foregroundStyle(.textLink)
                    .buttonStyle(.plain)
                    .frame(minHeight: Size.minTouchTarget)
                    .accessibilityIdentifier("createAccount.signInInstead")
                }

                passwordField

                GenderPicker(
                    selection: $draft.gender,
                    error: showsErrors && !draft.isGenderValid ? "Choose Male or Female." : nil,
                    identifier: "createAccount.gender"
                )

                roleSection

                if let serverError, serverError != .emailAlreadyInUse, serverError != .invalidEmail {
                    Text(serverError.message)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.alert)
                        .accessibilityIdentifier("createAccount.error")
                }

                PrimaryButton(isCreating ? "Creating Account…" : "Continue", isLoading: isCreating, action: createAccount)
                    .padding(.top, Spacing.small)
                    .accessibilityIdentifier("createAccount.continue")
            }
            .frame(maxWidth: Size.controlMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            .screenMargins()
            .padding(.bottom, Spacing.cardGap)
        }
        .centersShortContent()
        .scrollDismissesKeyboard(.interactively)
        .background(.appBackground)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: draft.email) { serverError = nil }
    }

    // MARK: Fields

    private var nameError: LocalizedStringResource? {
        showsErrors && !draft.isNameValid ? "Enter your name." : nil
    }

    private var emailError: LocalizedStringResource? {
        if serverError == .emailAlreadyInUse || serverError == .invalidEmail { return serverError?.message }
        return showsErrors && !draft.isEmailValid ? "Enter a valid email address." : nil
    }

    private var passwordField: some View {
        let strength = AccountValidation.passwordStrength(draft.password)
        let error: LocalizedStringResource? = (showsErrors && !draft.isPasswordValid) || serverError == .weakPassword
            ? "Use at least \(AccountValidation.minimumPasswordLength) characters."
            : nil

        return LabeledField(label: "Password", error: error) {
            HStack(spacing: Spacing.small) {
                // UI tests (`-sampleData`) skip the "Use Strong Password?" sheet, which would swallow the typed password.
                PasswordField(prompt: "At least 8 characters", text: $draft.password, isNewPassword: !FirebaseSetup.usesSampleData)
                    .accessibilityIdentifier("createAccount.password")
                if !draft.password.isEmpty {
                    Text(strength.title)
                        .font(.haraka.caption)
                        .foregroundStyle(strength >= .fair ? Color.success : Color.textSecondary)
                        .padding(.horizontal, Spacing.small)
                        .padding(.vertical, 2)
                        .background(.border, in: .capsule)
                        .accessibilityLabel(Text("Password strength: \(Text(strength.title))"))
                }
            }
        }
    }

    // MARK: Role

    private var roleSection: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("I am joining as a…")
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)

            HStack(spacing: Spacing.small) {
                ForEach(roles) { role in
                    roleCard(role)
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            Text("Coaches and advisors upload certificates after sign-up and are verified by our team before they can accept clients.")
                .font(.haraka.caption)
                .foregroundStyle(.textSecondary)
        }
    }

    private func roleCard(_ role: UserRole) -> some View {
        let isSelected = draft.role == role
        return Button {
            draft.role = role
        } label: {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Image(symbol: symbol(for: role))
                    .font(.haraka.headline)
                    .foregroundStyle(isSelected ? Color.textLink : Color.textPrimary)
                    .accessibilityHidden(true)
                Text(title(for: role))
                    .font(.haraka.subheadline.weight(.semibold))
                    .foregroundStyle(.textPrimary)
                    .multilineTextAlignment(.leading)
            }
            .padding(Spacing.cardGap)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(isSelected ? Color.igniteTint : Color.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(isSelected ? Color.textLink : Color.border, lineWidth: isSelected ? 2 : 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("createAccount.role.\(role.rawValue)")
    }

    private func title(for role: UserRole) -> LocalizedStringResource {
        switch role {
        case .member: "Member"
        case .coach: "Fitness Coach"
        case .advisor: "Nutrition Advisor"
        case .admin: "Admin"
        }
    }

    private func symbol(for role: UserRole) -> AppSymbol {
        switch role {
        case .member: .profile
        case .coach: .train
        case .advisor: .food
        case .admin: .verify
        }
    }

    // MARK: Actions

    private func createAccount() {
        showsErrors = true
        serverError = nil
        guard draft.isValid, !isCreating else { return }
        isCreating = true
        Task {
            defer { isCreating = false }
            do {
                let user = try await appState.createAccount(draft)
                if user.role == .member {
                    path.append(.healthProfile(user))
                } else {
                    appState.completeSignIn(as: user)
                }
            } catch {
                serverError = (error as? SessionError) ?? .unknown
            }
        }
    }
}

#Preview("Create Account") {
    NavigationStack {
        CreateAccountView(path: .constant([]))
    }
    .environment(AppState())
}

#Preview("Create Account — Dark") {
    NavigationStack {
        CreateAccountView(path: .constant([]))
    }
    .environment(AppState())
    .preferredColorScheme(.dark)
}
