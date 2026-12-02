import Foundation

/// A signed-in HARAKA user.
struct User: Identifiable, Hashable, Sendable {
    /// Stable identifier from the session backend (a string, so a future Firebase UID fits).
    let id: String
    var name: String
    var role: UserRole
    /// The sign-in email, when the user signed in with one (not for the Debug role picker).
    var email: String? = nil
}
