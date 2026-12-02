import Foundation

/// Signs users in and out. View models and `AppState` depend on this protocol, never on a
/// concrete implementation: `MockSessionService` keeps accounts in memory (previews and tests),
/// and `FirebaseSessionService` uses Firebase Authentication and the `users` collection (Feature 1).
protocol SessionService {
    /// Developer shortcut: signs in as a sample user for the given role (the Debug role picker).
    func signIn(as role: UserRole) async throws -> User

    /// Signs in with an email and password (Screen 1.1).
    func signIn(email: String, password: String) async throws -> User

    /// Creates an account and its user document (Screen 1.2). Returns the new user, who is signed
    /// in with the backend; `AppState` only shows the app once onboarding is finished.
    func createAccount(_ draft: AccountDraft) async throws -> User

    /// Saves the member's goals and health profile (Screen 1.3).
    func saveHealthProfile(_ profile: HealthProfile, for user: User) async throws

    /// Records that the member finished (or skipped) onboarding, so it isn't shown again.
    func finishOnboarding(for user: User) async throws

    /// Emails a link to reset the password ("Forgot password?").
    func sendPasswordReset(to email: String) async throws

    /// The user who is still signed in from last time, or `nil`.
    func restoredUser() async -> User?

    /// Ends the current session.
    func signOut() async throws
}

/// Defaults, so a session service only implements what it supports (e.g. test doubles).
extension SessionService {
    func signIn(email: String, password: String) async throws -> User { throw SessionError.unsupported }
    func createAccount(_ draft: AccountDraft) async throws -> User { throw SessionError.unsupported }
    func saveHealthProfile(_ profile: HealthProfile, for user: User) async throws {}
    func finishOnboarding(for user: User) async throws {}
    func sendPasswordReset(to email: String) async throws { throw SessionError.unsupported }
    func restoredUser() async -> User? { nil }
}
