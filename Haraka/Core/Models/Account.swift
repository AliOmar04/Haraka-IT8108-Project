import Foundation

// Account models (Feature 1 · Onboarding & Health Profile). Plain value types, `Codable` so the
// health profile can be stored in the member's Firestore user document.

/// The wellness goals on Screen 1.3. They feed the Wellness Score targets and Haraka AI (Feature 2).
enum WellnessGoal: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case loseWeight
    case buildMuscle
    case eatHealthier
    case sleepBetter
    case reduceStress
    case stayActive
    case trainForRace

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .loseWeight: "Lose weight"
        case .buildMuscle: "Build muscle"
        case .eatHealthier: "Eat healthier"
        case .sleepBetter: "Sleep better"
        case .reduceStress: "Reduce stress"
        case .stayActive: "Stay active"
        case .trainForRace: "Train for a race"
        }
    }
}

/// How active the member is now; sets the starting difficulty of workouts and step targets.
enum MemberActivityLevel: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case low
    case moderate
    case high

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .low: "Low"
        case .moderate: "Moderate"
        case .high: "High"
        }
    }
}

/// Accessibility needs on Screen 1.3, so workouts can be adapted.
enum AccessibilityNeed: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case none
    case lowImpact
    case adaptive

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .none: "None"
        case .lowImpact: "Low-impact workouts"
        case .adaptive: "Adaptive workouts"
        }
    }
}

/// What the member tells Haraka about themselves on Screen 1.3. Everything is optional, so the
/// member can skip and complete it later from Profile.
struct HealthProfile: Hashable, Sendable, Codable {
    var goals: Set<WellnessGoal> = []
    var age: Int?
    var heightCm: Int?
    var weightKg: Double?
    var activityLevel: MemberActivityLevel = .low
    var ramadanMode = false
    var accessibilityNeed: AccessibilityNeed = .none
}

/// What the member types on Screen 1.2 Create Account.
struct AccountDraft: Hashable, Sendable {
    var name = ""
    var email = ""
    var password = ""
    /// Admins are never created from the app; they are set up by the team.
    var role: UserRole = .member
    /// Every new account picks one (Male or Female); it is saved in `users/{uid}`.
    var gender: Gender?

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    var isNameValid: Bool { !trimmedName.isEmpty }
    var isEmailValid: Bool { AccountValidation.isValidEmail(trimmedEmail) }
    var isPasswordValid: Bool { AccountValidation.passwordStrength(password) != .tooShort }
    var isGenderValid: Bool { gender != nil }
    var isValid: Bool { isNameValid && isEmailValid && isPasswordValid && isGenderValid && role != .admin }
}

/// How strong a new password is, shown beside the password field.
enum PasswordStrength: Int, Comparable, Sendable {
    case tooShort
    case weak
    case fair
    case strong

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .tooShort: "Too short"
        case .weak: "Weak"
        case .fair: "Fair"
        case .strong: "Strong"
        }
    }
}

enum AccountValidation {
    /// Passwords need at least this many characters (Firebase needs 6; the app asks for 8).
    static let minimumPasswordLength = 8

    /// A simple check: one "@", something before it, and a dot in the part after it.
    static func isValidEmail(_ email: String) -> Bool {
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, !email.contains(" ") else { return false }
        let domain = parts[1]
        guard let dot = domain.lastIndex(of: "."), dot != domain.startIndex else { return false }
        return domain.distance(from: dot, to: domain.endIndex) > 2 // at least two letters after the dot
    }

    /// Too short under 8 characters; otherwise one point each for upper case, lower case, digits,
    /// symbols and a length of 12 or more: 0–2 weak, 3 fair, 4–5 strong.
    static func passwordStrength(_ password: String) -> PasswordStrength {
        guard password.count >= minimumPasswordLength else { return .tooShort }
        var points = 0
        if password.contains(where: \.isUppercase) { points += 1 }
        if password.contains(where: \.isLowercase) { points += 1 }
        if password.contains(where: \.isNumber) { points += 1 }
        if password.contains(where: { !$0.isLetter && !$0.isNumber }) { points += 1 }
        if password.count >= 12 { points += 1 }
        switch points {
        case ...2: return .weak
        case 3: return .fair
        default: return .strong
        }
    }
}

/// Sign-in and sign-up problems, with a message the member can act on.
enum SessionError: Error, Equatable {
    case invalidEmail
    case emailAlreadyInUse
    case weakPassword
    case wrongEmailOrPassword
    case tooManyAttempts
    case network
    case notSignedIn
    /// The session service doesn't support this (e.g. the developer role picker in a release build).
    case unsupported
    case unknown

    var message: LocalizedStringResource {
        switch self {
        case .invalidEmail: "Enter a valid email address."
        case .emailAlreadyInUse: "This email is already registered. Sign in instead?"
        case .weakPassword: "Choose a longer password (at least 8 characters)."
        case .wrongEmailOrPassword: "The email or password is wrong. Check them and try again."
        case .tooManyAttempts: "Too many attempts. Wait a minute and try again."
        case .network: "No connection. Check the internet and try again."
        case .notSignedIn: "Your session ended. Sign in again."
        case .unsupported: "This isn't available yet."
        case .unknown: "Something went wrong. Try again."
        }
    }
}
