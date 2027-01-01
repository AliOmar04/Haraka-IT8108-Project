import FirebaseAuth
import FirebaseFirestore
import Foundation

/// Account Settings for the signed-in Firebase account: the profile and privacy choices live in the
/// Firestore document `users/{uid}` (fields `name`, `gender`, `healthProfile` and `privacy`), and the password
/// and the account itself are changed in Firebase Authentication.
///
/// Firebase must be configured before any method runs, so `Auth` and `Firestore` are only touched
/// inside the methods. When nobody is signed in with Firebase (the Debug role picker signs in as an
/// offline sample user) every method uses the in-memory sample service instead, so the screens keep working.
final class FirebaseAccountSettingsService: AccountSettingsService {
    private let sample = MockAccountSettingsService()

    private var users: CollectionReference { Firestore.firestore().collection("users") }
    private static var timeout: Duration { FirebaseSessionService.timeout }

    /// The signed-in Firebase account, or nil for an offline sample user.
    private var account: FirebaseAuth.User? { Auth.auth().currentUser }

    // MARK: Profile and privacy

    func profile() async throws -> ProfileDetails {
        guard let account else { return try await sample.profile() }
        let data = try await userData(of: account)
        var health = HealthProfile()
        if let stored = data["healthProfile"] as? [String: Any] {
            health = try Firestore.Decoder().decode(HealthProfile.self, from: stored)
        }
        let name = data["name"] as? String ?? account.displayName ?? ""
        return ProfileDetails(name: name, health: health, gender: Gender(field: data["gender"]))
    }

    func privacy() async throws -> PrivacySettings {
        guard let account else { return try await sample.privacy() }
        let data = try await userData(of: account)
        guard let stored = data["privacy"] as? [String: Any] else { return PrivacySettings() }
        return try Firestore.Decoder().decode(PrivacySettings.self, from: stored)
    }

    func save(_ profile: ProfileDetails) async throws {
        guard let account else { return try await sample.save(profile) }
        let document = users.document(account.uid)
        var fields: [String: Any] = [
            "name": profile.name,
            "healthProfile": try Firestore.Encoder().encode(profile.health),
        ]
        // Booking screens read it from here, so a change shows to experts and members right away.
        if let gender = profile.gender { fields["gender"] = gender.rawValue }
        try await withDeadline(Self.timeout) { try await document.setData(fields, merge: true) }
        // The name also goes on the Auth account, as at sign-up.
        let change = account.createProfileChangeRequest()
        change.displayName = profile.name
        try? await change.commitChanges()
    }

    func save(_ privacy: PrivacySettings) async throws {
        guard let account else { return try await sample.save(privacy) }
        let document = users.document(account.uid)
        let fields: [String: Any] = ["privacy": try Firestore.Encoder().encode(privacy)]
        try await withDeadline(Self.timeout) { try await document.setData(fields, merge: true) }
    }

    // MARK: Password and account

    /// Signs in again with the current password (Firebase asks for this before a password change),
    /// then sets the new one. A wrong current password throws `PasswordChangeError.wrongCurrentPassword`.
    func changePassword(current: String, new: String) async throws {
        guard let account, let email = account.email else { return try await sample.changePassword(current: current, new: new) }
        do {
            try await account.reauthenticate(with: EmailAuthProvider.credential(withEmail: email, password: current))
        } catch {
            if Self.isWrongPassword(error) { throw PasswordChangeError.wrongCurrentPassword }
            throw error
        }
        try await account.updatePassword(to: new)
    }

    /// Deletes the account: the `users` document first, then the sign-in account. If Firebase
    /// refuses to delete the sign-in account, the document is put back so the person can still use the app.
    func deleteAccount() async throws {
        guard let account else { return try await sample.deleteAccount() }
        let document = users.document(account.uid)
        let saved = try await userData(of: account)
        // A coach's or advisor's ID and certificates go too (Feature 15). Members have none.
        if let role = saved["role"] as? String, role == "coach" || role == "advisor" {
            let documents = Firestore.firestore().collection("verificationDocuments").document(account.uid)
            try await withDeadline(Self.timeout) { try await documents.delete() }
        }
        try await withDeadline(Self.timeout) { try await document.delete() }
        do {
            try await account.delete()
        } catch {
            try? await document.setData(saved)
            throw error
        }
    }

    // MARK: Helpers

    private func userData(of account: FirebaseAuth.User) async throws -> [String: Any] {
        let document = users.document(account.uid)
        let snapshot = try await withDeadline(Self.timeout) { try await document.getDocument() }
        return snapshot.data() ?? [:]
    }

    private static func isWrongPassword(_ error: Error) -> Bool {
        let nsError = error as NSError
        guard nsError.domain == AuthErrorDomain, let code = AuthErrorCode(rawValue: nsError.code) else { return false }
        return code == .wrongPassword || code == .invalidCredential
    }
}
