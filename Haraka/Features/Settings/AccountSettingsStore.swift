import Foundation
import Observation

/// The member's profile, privacy choices, password and account (Account Settings). Created once in
/// `HarakaApp` and injected with `.environment(_:)`, so every settings screen shows the same data.
@Observable
final class AccountSettingsStore {
    private(set) var profile = ProfileDetails(name: "", health: HealthProfile())
    private(set) var privacy = PrivacySettings()
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false

    @ObservationIgnored private let service: any AccountSettingsService

    init(service: any AccountSettingsService = MockAccountSettingsService()) {
        self.service = service
    }

    /// Loads the profile and privacy choices. Safe to call again, e.g. to retry after a failure.
    func load() async {
        do {
            profile = try await service.profile()
            privacy = try await service.privacy()
            didFailToLoad = false
        } catch {
            didFailToLoad = true
        }
        hasLoaded = true
    }

    /// Saves the edited profile and health profile. Throws a `ProfileError` when the details don't
    /// pass `ProfileRules`; the saved profile is kept unchanged in that case.
    func save(_ details: ProfileDetails) async throws {
        var cleaned = details
        cleaned.name = details.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let problem = ProfileRules.problem(in: cleaned) { throw problem }
        try await service.save(cleaned)
        profile = cleaned
    }

    /// Saves the privacy choices.
    func save(_ settings: PrivacySettings) async throws {
        try await service.save(settings)
        privacy = settings
    }

    /// Changes the password. Throws a `PasswordChangeError` when the new password isn't acceptable
    /// or the current one is wrong.
    func changePassword(current: String, new: String, confirmation: String) async throws {
        if let problem = PasswordRules.problem(current: current, new: new, confirmation: confirmation) { throw problem }
        try await service.changePassword(current: current, new: new)
    }

    /// Deletes the account. The caller signs the user out afterwards.
    func deleteAccount() async throws {
        try await service.deleteAccount()
    }
}
