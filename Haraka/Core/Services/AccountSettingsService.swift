import Foundation

/// Data for Account Settings. `AccountSettingsStore` depends on this protocol, so the sample-data
/// mock can later be replaced by Firebase without changing the screens.
protocol AccountSettingsService {
    func profile() async throws -> ProfileDetails
    func privacy() async throws -> PrivacySettings

    func save(_ profile: ProfileDetails) async throws
    func save(_ privacy: PrivacySettings) async throws

    /// Changes the password after checking the current one. Throws `PasswordChangeError.wrongCurrentPassword`.
    func changePassword(current: String, new: String) async throws

    /// Deletes the account and everything saved with it.
    func deleteAccount() async throws
}

/// In-memory account settings with a sample member. Changes are kept until the app quits.
final class MockAccountSettingsService: AccountSettingsService {
    /// The password of the sample account, so the change-password flow can be tried.
    static let samplePassword = "Haraka2026"

    private var storedProfile: ProfileDetails
    private var storedPrivacy: PrivacySettings
    private var password = MockAccountSettingsService.samplePassword
    private(set) var isDeleted = false

    init(
        profile: ProfileDetails = ProfileDetails(
            name: "Naser",
            health: HealthProfile(
                goals: [.buildMuscle, .eatHealthier], age: 24, heightCm: 178, weightKg: 76,
                activityLevel: .moderate, connectsAppleHealth: false, ramadanMode: false, accessibilityNeed: .none
            )
        ),
        privacy: PrivacySettings = PrivacySettings()
    ) {
        storedProfile = profile
        storedPrivacy = privacy
    }

    func profile() async throws -> ProfileDetails { storedProfile }
    func privacy() async throws -> PrivacySettings { storedPrivacy }
    func save(_ profile: ProfileDetails) async throws { storedProfile = profile }
    func save(_ privacy: PrivacySettings) async throws { storedPrivacy = privacy }

    func changePassword(current: String, new: String) async throws {
        guard current == password else { throw PasswordChangeError.wrongCurrentPassword }
        password = new
    }

    func deleteAccount() async throws { isDeleted = true }
}
