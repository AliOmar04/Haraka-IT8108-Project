import Foundation

/// In-memory session service with sample users matching the mockups. Never fails.
struct MockSessionService: SessionService {

    func signIn(as role: UserRole) async throws -> User {
        Self.sampleUser(for: role)
    }

    func signOut() async throws {}

    /// Sample users taken from the mockups (3.1 Home, 13.1 Coach Dashboard,
    /// 8.1 Advisor Clients, 15.1 Admin Overview).
    static func sampleUser(for role: UserRole) -> User {
        switch role {
        case .member: User(id: "mock-member", name: "Naser", role: .member)
        case .coach: User(id: "mock-coach", name: "Sara M.", role: .coach)
        case .advisor: User(id: "mock-advisor", name: "Dr. Maryam S.", role: .advisor)
        case .admin: User(id: "mock-admin", name: "Haraka Admin", role: .admin)
        }
    }
}
