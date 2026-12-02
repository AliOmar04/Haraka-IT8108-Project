import Foundation

/// A signed-in HARAKA user.
struct User: Identifiable, Hashable, Sendable {
    /// Stable identifier from the session backend (a string, so a future Firebase UID fits).
    let id: String
    var name: String
    var role: UserRole
    /// The sign-in email, when the user signed in with one (not for the Debug role picker).
    var email: String? = nil
    /// A new member who hasn't finished Goals (1.3) and the Quick Tour (1.4) yet. They go back
    /// to onboarding the next time they sign in or open the app.
    var needsOnboarding = false
}
