import Foundation

/// A signed-in HARAKA user.
struct User: Identifiable, Hashable, Sendable {
    /// Stable identifier from the session backend (a string, so a future Firebase UID fits).
    let id: String
    var name: String
    var role: UserRole
    /// The sign-in email, when the user signed in with one (not for the Debug role picker).
    var email: String? = nil
    /// Nil for accounts made before gender was asked at sign-up.
    var gender: Gender? = nil
    /// A new member who hasn't finished Goals (1.3) and the Quick Tour (1.4) yet. They go back
    /// to onboarding the next time they sign in or open the app.
    var needsOnboarding = false
}

/// A person's gender, chosen at sign-up and changed in Edit Profile. Saved as `gender` ("male" or
/// "female") in `users/{uid}`, the one place every screen reads it from. Older accounts have none.
enum Gender: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case male
    case female

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .male: "Male"
        case .female: "Female"
        }
    }

    /// Reads the saved `gender` field; nil when it is missing or unknown.
    init?(field: Any?) {
        guard let raw = field as? String, let gender = Gender(rawValue: raw) else { return nil }
        self = gender
    }
}
