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
/// `gender` ("male" or "female"; missing on older accounts), `createdAt`, `verification` ("pending" for new coaches and advisors, until an Admin approves
/// them in Feature 15), `onboardingComplete` (members: `false` until they finish or skip
/// Screens 1.3–1.4) and `healthProfile` (Screen 1.3). Admin accounts are made by the team:
/// create the user, then set `role` to "admin" in the console.
final class FirebaseSessionService: SessionService {

    private var users: CollectionReference { Firestore.firestore().collection("users") }

    /// Firestore waits for the network forever (e.g. with no internet), so saves and reads give
    /// up after this long and the member sees "No connection" instead of a spinner that never stops.
    static let timeout: Duration = .seconds(10)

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
        guard draft.isValid, let gender = draft.gender else { throw SessionError.unknown }
        do {
            let result = try await Auth.auth().createUser(withEmail: draft.trimmedEmail, password: draft.password)
            let user = User(
                id: result.user.uid, name: draft.trimmedName, role: draft.role,
                email: draft.trimmedEmail, gender: gender, needsOnboarding: draft.role == .member
            )

            var data: [String: Any] = [
                "name": user.name,
                "email": draft.trimmedEmail,
                "role": user.role.rawValue,
                "gender": gender.rawValue,
                "createdAt": FieldValue.serverTimestamp(),
            ]
            if user.role == .coach || user.role == .advisor {
                data["verification"] = "pending"
            }
            if user.role == .member {
                data["onboardingComplete"] = false
            }
            do {
                let document = users.document(user.id)
                let fields = data
                try await withDeadline(Self.timeout) { try await document.setData(fields) }
            } catch {
                // Without its document the account has no role. Remove it, so the member can
                // simply try again instead of being told the email is already registered.
                try? await result.user.delete()
                throw error
            }

            // The name also goes on the Auth account, so it shows in the Firebase console.
            let change = result.user.createProfileChangeRequest()
            change.displayName = user.name
            try? await change.commitChanges()

            // A new coach or advisor waits for an admin's approval (Feature 15), so admins are told.
            if user.role == .coach || user.role == .advisor {
                await FirestoreNotificationSender().send(AppNotification(
                    kind: .moderation,
                    title: String(localized: "New expert application"),
                    message: String(localized: "\(user.name) signed up as \(String(localized: user.role.title)) and is waiting for verification."),
                    date: .now
                ), to: .admins)
            }

            return user
        } catch {
            throw Self.sessionError(for: error)
        }
    }

    func saveHealthProfile(_ profile: HealthProfile, for user: User) async throws {
        do {
            let encoded = try Firestore.Encoder().encode(profile)
            let document = users.document(user.id)
            try await withDeadline(Self.timeout) {
                try await document.setData(["healthProfile": encoded], merge: true)
            }
        } catch {
            throw Self.sessionError(for: error)
        }
    }

    func finishOnboarding(for user: User) async throws {
        do {
            let document = users.document(user.id)
            try await withDeadline(Self.timeout) {
                try await document.setData(["onboardingComplete": true], merge: true)
            }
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
        let document = users.document(authUser.uid)
        let snapshot = try await withDeadline(Self.timeout) { try await document.getDocument() }
        let data = snapshot.data() ?? [:]
        let email = authUser.email
        let fallbackName = authUser.displayName ?? email?.split(separator: "@").first.map(String.init) ?? ""
        let role = (data["role"] as? String).flatMap(UserRole.init(rawValue:)) ?? .member
        return User(
            id: authUser.uid,
            name: data["name"] as? String ?? fallbackName,
            role: role,
            email: email,
            gender: Gender(field: data["gender"]),
            // Only a member whose document says so; older accounts without the field are done.
            needsOnboarding: role == .member && (data["onboardingComplete"] as? Bool) == false
        )
    }

    /// Turns a Firebase error into a message the member can act on.
    static func sessionError(for error: Error) -> SessionError {
        if let error = error as? SessionError { return error }
        if error is DeadlineError { return .network }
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
