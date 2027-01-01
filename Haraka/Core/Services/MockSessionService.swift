import Foundation

/// In-memory session service with sample users matching the mockups. Accounts created here are
/// kept until the app quits. The role picker never fails.
///
/// One sample account can sign in with an email: naser@example.com / Haraka123 (a member).
final class MockSessionService: SessionService {

    private struct Account {
        var user: User
        var password: String
    }

    private var accounts: [String: Account]
    private(set) var healthProfiles: [User.ID: HealthProfile] = [:]
    private(set) var passwordResets: [String] = []

    init() {
        let naser = Self.sampleUser(for: .member)
        accounts = [Self.sampleEmail: Account(user: naser, password: Self.samplePassword)]
    }

    static let sampleEmail = "naser@example.com"
    static let samplePassword = "Haraka123"

    func signIn(as role: UserRole) async throws -> User {
        Self.sampleUser(for: role)
    }

    func signIn(email: String, password: String) async throws -> User {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard AccountValidation.isValidEmail(email) else { throw SessionError.invalidEmail }
        guard let account = accounts[email], account.password == password else {
            throw SessionError.wrongEmailOrPassword
        }
        return account.user
    }

    func createAccount(_ draft: AccountDraft) async throws -> User {
        guard draft.isEmailValid else { throw SessionError.invalidEmail }
        guard draft.isPasswordValid else { throw SessionError.weakPassword }
        guard accounts[draft.trimmedEmail] == nil else { throw SessionError.emailAlreadyInUse }
        guard draft.isValid else { throw SessionError.unknown }

        let user = User(
            id: "mock-\(UUID().uuidString)", name: draft.trimmedName, role: draft.role,
            email: draft.trimmedEmail, gender: draft.gender, needsOnboarding: draft.role == .member
        )
        accounts[draft.trimmedEmail] = Account(user: user, password: draft.password)
        return user
    }

    func saveHealthProfile(_ profile: HealthProfile, for user: User) async throws {
        healthProfiles[user.id] = profile
    }

    func finishOnboarding(for user: User) async throws {
        guard let email = user.email, var account = accounts[email] else { return }
        account.user.needsOnboarding = false
        accounts[email] = account
    }

    func sendPasswordReset(to email: String) async throws {
        guard AccountValidation.isValidEmail(email.lowercased()) else { throw SessionError.invalidEmail }
        // Like Firebase, it doesn't reveal whether the email has an account.
        passwordResets.append(email.lowercased())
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
