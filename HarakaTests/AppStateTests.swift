import Testing
@testable import Haraka

@MainActor
struct AppStateTests {

    @Test func startsSignedOut() {
        let appState = AppState()

        #expect(appState.phase == .signedOut)
        #expect(appState.currentUser == nil)
        #expect(appState.currentRole == nil)
    }

    @Test(arguments: UserRole.allCases)
    func signInRoutesToRole(_ role: UserRole) async throws {
        let appState = AppState()

        try await appState.signIn(as: role)

        #expect(appState.phase == .signedIn(role))
        #expect(appState.currentRole == role)
        #expect(appState.currentUser?.role == role)
    }

    @Test func signOutReturnsToSignedOut() async throws {
        let appState = AppState()
        try await appState.signIn(as: .coach)

        try await appState.signOut()

        #expect(appState.phase == .signedOut)
        #expect(appState.currentUser == nil)
    }

    @Test func failedSignInStaysSignedOut() async {
        let appState = AppState(session: FailingSessionService())

        await #expect(throws: FailingSessionService.SignInError.self) {
            try await appState.signIn(as: .member)
        }
        #expect(appState.phase == .signedOut)
        #expect(appState.currentUser == nil)
    }

    @Test func mockUsersMatchMockups() {
        #expect(MockSessionService.sampleUser(for: .member).name == "Naser")
        #expect(MockSessionService.sampleUser(for: .coach).name == "Sara M.")
        #expect(MockSessionService.sampleUser(for: .advisor).name == "Dr. Maryam S.")
    }
}

/// Session service that always fails, to check `AppState` stays signed out on errors.
@MainActor
private struct FailingSessionService: SessionService {
    struct SignInError: Error {}

    func signIn(as role: UserRole) async throws -> User {
        throw SignInError()
    }

    func signOut() async throws {}
}
