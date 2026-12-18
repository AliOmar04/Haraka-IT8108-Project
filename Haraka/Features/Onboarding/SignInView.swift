import SwiftUI

/// Screen 1.1 Welcome & Sign In · Feature F1 · Owner: Naser.
///
/// The first screen every user sees: the logo and name at the top, the sign-in form in the
/// middle, other ways in below it, and one primary action (Sign In). A wrong email or password
/// shows an inline message instead of an alert.
struct SignInView: View {
    @Environment(AppState.self) private var appState
    @Binding var path: [OnboardingRoute]

    @State private var email = ""
    @State private var password = ""
    @State private var error: SessionError?
    @State private var isSigningIn = false
    @State private var isShowingAppleNote = false
    @State private var resetMessage: LocalizedStringResource?
    #if DEBUG
    @State private var isShowingDeveloperLauncher = false
    #endif

    private var canSignIn: Bool {
        !email.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty && !isSigningIn
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.cardGap) {
                header

                LabeledField(label: "Email", error: error == .invalidEmail ? error?.message : nil) {
                    TextField("name@example.com", text: $email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .accessibilityIdentifier("signIn.email")
                }

                LabeledField(label: "Password") {
                    PasswordField(prompt: "Password", text: $password)
                        .submitLabel(.go)
                        .onSubmit(signIn)
                        .accessibilityIdentifier("signIn.password")
                }

                if let error, error != .invalidEmail {
                    Label {
                        Text(error.message)
                    } icon: {
                        Image(symbol: .warning)
                    }
                    .font(.haraka.subheadline)
                    .foregroundStyle(.alert)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("signIn.error")
                }

                Button("Forgot password?", action: sendPasswordReset)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textLink)
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, minHeight: Size.minTouchTarget, alignment: .trailing)
                    .accessibilityIdentifier("signIn.forgot")

                PrimaryButton(isSigningIn ? "Signing In…" : "Sign In", isLoading: isSigningIn, action: signIn)
                    // While signing in the button shows its own spinner (and ignores taps), so it is not dimmed.
                    .disabled(!canSignIn && !isSigningIn)
                    .accessibilityIdentifier("signIn.submit")

                orDivider

                SecondaryButton("Sign in with Apple", symbol: .apple) {
                    isShowingAppleNote = true
                }
                .accessibilityIdentifier("signIn.apple")

                HStack(spacing: Spacing.xSmall) {
                    Text("New to Haraka?")
                        .foregroundStyle(.textSecondary)
                    Button("Create an account") {
                        path.append(.createAccount)
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(.textLink)
                    .buttonStyle(.plain)
                    .frame(minHeight: Size.minTouchTarget)
                    .accessibilityIdentifier("signIn.createAccount")
                }
                .font(.haraka.body)
                .padding(.top, Spacing.small)

                #if DEBUG
                developerButton
                #endif
            }
            .frame(maxWidth: Size.controlMaxWidth)
            .frame(maxWidth: .infinity)
            .screenMargins()
            .padding(.bottom, Spacing.cardGap)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.appBackground)
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: email) { error = nil }
        .onChange(of: password) { error = nil }
        .alert("Sign in with Apple is coming soon", isPresented: $isShowingAppleNote) {
            Button("OK") {}
        } message: {
            Text("It needs the team's Apple Developer membership. Sign in with your email for now.")
        }
        .alert(
            Text("Check your email"),
            isPresented: Binding(get: { resetMessage != nil }, set: { if !$0 { resetMessage = nil } })
        ) {
            Button("OK") {}
        } message: {
            if let resetMessage { Text(resetMessage) }
        }
        #if DEBUG
        .sheet(isPresented: $isShowingDeveloperLauncher) {
            DevLauncherView()
        }
        #endif
    }

    private var header: some View {
        VStack(spacing: Spacing.small) {
            Image(.harakaLogo)
                .resizable()
                .scaledToFit()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            Text("Welcome to Haraka")
                .font(.haraka.largeTitle)
                .foregroundStyle(.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Move together. Feel the energy.")
                .font(.haraka.body)
                .foregroundStyle(.textSecondary)
        }
        .multilineTextAlignment(.center)
        .padding(.top, Spacing.cardGap * 3)
        .padding(.bottom, Spacing.cardGap)
    }

    private var orDivider: some View {
        HStack(spacing: Spacing.small) {
            Rectangle().fill(.border).frame(height: 1)
            Text("or")
                .font(.haraka.subheadline)
                .foregroundStyle(.textSecondary)
            Rectangle().fill(.border).frame(height: 1)
        }
        .accessibilityHidden(true)
    }

    #if DEBUG
    /// Opens the developer role picker, so teammates can still jump straight into a role.
    private var developerButton: some View {
        Button {
            isShowingDeveloperLauncher = true
        } label: {
            Text(verbatim: "Developer: choose a role")
                .font(.haraka.caption)
                .foregroundStyle(.textSecondary)
                .underline()
                .frame(minHeight: Size.minTouchTarget)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("signIn.developer")
    }
    #endif

    // MARK: Actions

    private func signIn() {
        guard canSignIn else { return }
        isSigningIn = true
        Task {
            defer { isSigningIn = false }
            do {
                try await appState.signIn(email: email, password: password)
            } catch {
                self.error = (error as? SessionError) ?? .unknown
            }
        }
    }

    private func sendPasswordReset() {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard AccountValidation.isValidEmail(email.lowercased()) else {
            error = .invalidEmail
            return
        }
        Task {
            do {
                try await appState.sendPasswordReset(to: email)
                resetMessage = "If \(email) has a Haraka account, we sent a link to reset the password."
            } catch {
                self.error = (error as? SessionError) ?? .unknown
            }
        }
    }
}

#Preview("Sign In") {
    NavigationStack {
        SignInView(path: .constant([]))
    }
    .environment(AppState())
}

#Preview("Sign In — Dark") {
    NavigationStack {
        SignInView(path: .constant([]))
    }
    .environment(AppState())
    .preferredColorScheme(.dark)
}
