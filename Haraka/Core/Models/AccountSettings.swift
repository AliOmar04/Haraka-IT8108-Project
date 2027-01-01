import Foundation

// Models for Account Settings & Notifications: editing the profile and health profile, privacy,
// changing the password, deleting the account, and the notifications list behind the bell.
// The Design Document did not number this feature, so it is named, not numbered.

/// Who can see the member's profile and activity (for example posts, challenges and streaks).
enum ProfileVisibility: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case everyone
    case friends
    case onlyMe

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .everyone: "Everyone"
        case .friends: "Friends only"
        case .onlyMe: "Only me"
        }
    }
}

/// What the member chose on the Privacy screen.
struct PrivacySettings: Hashable, Sendable, Codable {
    var visibility: ProfileVisibility = .friends
    /// Coaches and advisors the member works with can see their workouts and meals.
    var sharesProgressWithExperts = true
    /// Other members can send this member friend requests.
    var allowsFriendRequests = true
}

/// The details on the Edit Profile screen. The health profile is the one from sign-up (Screen 1.3).
struct ProfileDetails: Hashable, Sendable, Codable {
    var name: String
    var health: HealthProfile
    /// Nil for an older account that never chose one; it can be set in Edit Profile.
    var gender: Gender? = nil
}

/// Why the profile could not be saved. The age, height and weight rules keep out typing mistakes
/// (for example 1700 cm), not medical limits.
enum ProfileError: Error, Equatable {
    case nameRequired
    case ageOutOfRange
    case heightOutOfRange
    case weightOutOfRange
}

enum ProfileRules {
    static let ageRange = 13...100
    static let heightRange = 100...250
    static let weightRange = 30.0...300.0

    /// Returns the first problem with the details, or nil when they can be saved. Age, height and
    /// weight may be empty, because the member can complete them later.
    static func problem(in details: ProfileDetails) -> ProfileError? {
        if details.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .nameRequired }
        if let age = details.health.age, !ageRange.contains(age) { return .ageOutOfRange }
        if let height = details.health.heightCm, !heightRange.contains(height) { return .heightOutOfRange }
        if let weight = details.health.weightKg, !weightRange.contains(weight) { return .weightOutOfRange }
        return nil
    }
}

/// Why the password could not be changed.
enum PasswordChangeError: Error, Equatable {
    case wrongCurrentPassword
    /// The new password is shorter than `AccountValidation.minimumPasswordLength`.
    case tooShort
    case confirmationDoesNotMatch
    case sameAsCurrent
}

enum PasswordRules {
    /// Returns the first problem with the new password, or nil when it can be used. The current
    /// password is checked by the service, because only it knows the real one.
    static func problem(current: String, new: String, confirmation: String) -> PasswordChangeError? {
        if AccountValidation.passwordStrength(new) == .tooShort { return .tooShort }
        if new != confirmation { return .confirmationDoesNotMatch }
        if new == current { return .sameAsCurrent }
        return nil
    }
}

/// What a notification is about, which sets its icon.
enum NotificationKind: String, Hashable, Sendable, Codable {
    case booking
    case coachFeedback
    case challenge
    case community
    case moderation
    case reminder
}

/// One entry in the notifications list.
struct AppNotification: Identifiable, Hashable, Sendable, Codable {
    var id = UUID()
    var kind: NotificationKind
    var title: String
    var message: String
    var date: Date
    var isRead = false
}
