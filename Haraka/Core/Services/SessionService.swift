import Foundation

/// Signs users in and out. View models and `AppState` depend on this protocol, never on a
/// concrete implementation, so the mock can later be replaced by a real backend (Feature 1).
protocol SessionService {
    /// Signs in and returns the user for the given role.
    func signIn(as role: UserRole) async throws -> User

    /// Ends the current session.
    func signOut() async throws
}
