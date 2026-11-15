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
        currentUser = user
        phase = .signedIn(user.role)
    }

    /// Signs out and returns to the signed-out phase.
    func signOut() async throws {
        try await session.signOut()
        currentUser = nil
        phase = .signedOut
    }
}
