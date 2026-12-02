import FirebaseAuth
import FirebaseFirestore
import Foundation

/// Signs users in with Firebase Authentication (email and password) and keeps each user's name,
/// role and health profile in the Firestore document `users/{uid}` (Feature 1).
///
/// Firebase must be configured before any method runs, so `Auth` and `Firestore` are only
/// touched inside the methods, never when the service is created.
///
/// Document fields: `name`, `email`, `role` ("member", "coach", "advisor" or "admin"),
/// `createdAt`, `verification` ("pending" for new coaches and advisors, until an Admin approves
/// them in Feature 15) and `healthProfile` (Screen 1.3). Admin accounts are made by the team:
/// create the user, then set `role` to "admin" in the console.
final class FirebaseSessionService: SessionService {

    private var users: CollectionReference { Firestore.firestore().collection("users") }

    // MARK: Developer role picker

    func signIn(as role: UserRole) async throws -> User {
        #if DEBUG
        // The Debug role picker keeps using the offline sample users.
        return MockSessionService.sampleUser(for: role)
        #else
        throw SessionError.unsupported
        #endif
    }

    // MARK: Email and password

    func signIn(email: String, password: String) async throws -> User {
        do {
            let result = try await Auth.auth().signIn(
                withEmail: email.trimmingCharacters(in: .whitespacesAndNewlines),
                password: password
            )
            return try await loadUser(result.user)
        } catch {
            throw Self.sessionError(for: error)
        }
    }

    func createAccount(_ draft: AccountDraft) async throws -> User {
        guard draft.isValid else { throw SessionError.unknown }
        do {
            let result = try await Auth.auth().createUser(withEmail: draft.trimmedEmail, password: draft.password)
            let user = User(id: result.user.uid, name: draft.trimmedName, role: draft.role, email: draft.trimmedEmail)

            var data: [String: Any] = [
                "name": user.name,
                "email": draft.trimmedEmail,
                "role": user.role.rawValue,
                "createdAt": FieldValue.serverTimestamp(),
            ]
            if user.role == .coach || user.role == .advisor {
                data["verification"] = "pending"
            }
            try await users.document(user.id).setData(data)

            // The name also goes on the Auth account, so it shows in the Firebase console.
            let change = result.user.createProfileChangeRequest()
            change.displayName = user.name
            try? await change.commitChanges()

            return user
        } catch {
            throw Self.sessionError(for: error)
        }
    }

    func saveHealthProfile(_ profile: HealthProfile, for user: User) async throws {
        do {
            let encoded = try Firestore.Encoder().encode(profile)
            try await users.document(user.id).setData(["healthProfile": encoded], merge: true)
        } catch {
            throw Self.sessionError(for: error)
        }
    }

    func sendPasswordReset(to email: String) async throws {
        do {
            try await Auth.auth().sendPasswordReset(withEmail: email.trimmingCharacters(in: .whitespacesAndNewlines))
        } catch {
            throw Self.sessionError(for: error)
        }
    }

    func restoredUser() async -> User? {
        guard let current = Auth.auth().currentUser else { return nil }
        return try? await loadUser(current)
    }

    func signOut() async throws {
        do {
            try Auth.auth().signOut()
        } catch {
            throw Self.sessionError(for: error)
        }
    }

    // MARK: Helpers

    /// Reads the user's document. A user without one (e.g. made in the console) is a member
    /// named after their email until they complete their profile.
    private func loadUser(_ authUser: FirebaseAuth.User) async throws -> User {
        let snapshot = try await users.document(authUser.uid).getDocument()
        let data = snapshot.data() ?? [:]
        let email = authUser.email
        let fallbackName = authUser.displayName ?? email?.split(separator: "@").first.map(String.init) ?? ""
        return User(
            id: authUser.uid,
            name: data["name"] as? String ?? fallbackName,
            role: (data["role"] as? String).flatMap(UserRole.init(rawValue:)) ?? .member,
            email: email
        )
    }

    /// Turns a Firebase error into a message the member can act on.
    static func sessionError(for error: Error) -> SessionError {
        if let error = error as? SessionError { return error }
        let nsError = error as NSError
        guard nsError.domain == AuthErrorDomain, let code = AuthErrorCode(rawValue: nsError.code) else {
            return nsError.domain == NSURLErrorDomain ? .network : .unknown
        }
        switch code {
        case .invalidEmail: return .invalidEmail
        case .emailAlreadyInUse: return .emailAlreadyInUse
        case .weakPassword: return .weakPassword
        case .wrongPassword, .userNotFound, .invalidCredential, .userDisabled: return .wrongEmailOrPassword
        case .tooManyRequests: return .tooManyAttempts
        case .networkError: return .network
        default: return .unknown
        }
    }
}
