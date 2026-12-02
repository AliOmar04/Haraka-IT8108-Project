import Observation

/// App-wide session state. Created once in `HarakaApp` and injected with `.environment(_:)`.
/// `RootView` switches on `phase` to show the sign-in flow or the signed-in role's tab bar.
@Observable
final class AppState {
    enum Phase: Equatable {
        case signedOut
        case signedIn(UserRole)
    }

    private(set) var phase: Phase = .signedOut
    private(set) var currentUser: User?
    /// `true` while checking whether someone is still signed in from last time (app launch).
    private(set) var isRestoringSession = false
    /// A member who is signed in with the backend but hasn't finished onboarding (the app was
    /// closed during Goals or the Quick Tour). The sign-in flow takes them back to Goals.
    private(set) var onboardingUser: User?

    private let session: any SessionService

    init(session: any SessionService = MockSessionService()) {
        self.session = session
    }

    /// The signed-in user's role, or `nil` when signed out.
    var currentRole: UserRole? {
        if case .signedIn(let role) = phase { role } else { nil }
    }

    /// Signs in as `role`. On failure the app stays signed out and the error is rethrown.
    func signIn(as role: UserRole) async throws {
        let user = try await session.signIn(as: role)
        completeSignIn(as: user)
    }

    // MARK: Feature 1 · Sign in, create account, onboarding

    /// Signs in whoever is still signed in from last time. Called once when the app launches.
    func restoreSession() async {
        guard phase == .signedOut else { return }
        isRestoringSession = true
        defer { isRestoringSession = false }
        if let user = await session.restoredUser() {
            open(user)
        }
    }

    /// Signs in with an email and password (Screen 1.1). On failure the app stays signed out.
    func signIn(email: String, password: String) async throws {
        let user = try await session.signIn(email: email, password: password)
        open(user)
    }

    /// Creates the account (Screen 1.2) but stays signed out, so the new member can finish
    /// onboarding (1.3 Goals, 1.4 Quick Tour) first. Call `finishOnboarding(for:)` at the end.
    func createAccount(_ draft: AccountDraft) async throws -> User {
        try await session.createAccount(draft)
    }

    /// Saves the goals and health profile from Screen 1.3.
    func saveHealthProfile(_ profile: HealthProfile, for user: User) async throws {
        try await session.saveHealthProfile(profile, for: user)
    }

    /// "Forgot password?": emails a reset link.
    func sendPasswordReset(to email: String) async throws {
        try await session.sendPasswordReset(to: email)
    }

    /// The end of onboarding (Quick Tour or "Skip for now"): records it and shows the app.
    /// If recording fails (e.g. no internet), the member still gets in and sees onboarding again
    /// next time, which is harmless.
    func finishOnboarding(for user: User) async {
        try? await session.finishOnboarding(for: user)
        var user = user
        user.needsOnboarding = false
        completeSignIn(as: user)
    }

    /// Shows the user's role tab bar (the end of sign-in or onboarding).
    func completeSignIn(as user: User) {
        onboardingUser = nil
        currentUser = user
        phase = .signedIn(user.role)
    }

    /// Opens the app, or sends a member who hasn't finished onboarding back to it.
    private func open(_ user: User) {
        if user.needsOnboarding {
            onboardingUser = user
        } else {
            completeSignIn(as: user)
        }
    }

    /// Signs out and returns to the signed-out phase.
    func signOut() async throws {
        try await session.signOut()
        onboardingUser = nil
        currentUser = nil
        phase = .signedOut
    }
}
