import Foundation
import Testing
@testable import Haraka

// Tests for Account Settings and the notifications list: profile rules, privacy, changing the
// password, deleting the account, and reading, clearing and posting notifications.

struct ProfileAndPasswordRuleTests {
    private func details(name: String = "Naser", age: Int? = 24, height: Int? = 178, weight: Double? = 76) -> ProfileDetails {
        ProfileDetails(name: name, health: HealthProfile(age: age, heightCm: height, weightKg: weight))
    }

    @Test func aGoodProfileHasNoProblem() {
        #expect(ProfileRules.problem(in: details()) == nil)
    }

    @Test func nameIsRequired() {
        #expect(ProfileRules.problem(in: details(name: "   ")) == .nameRequired)
    }

    @Test func ageHeightAndWeightMustBeSensible() {
        #expect(ProfileRules.problem(in: details(age: 9)) == .ageOutOfRange)
        #expect(ProfileRules.problem(in: details(age: 140)) == .ageOutOfRange)
        #expect(ProfileRules.problem(in: details(height: 1700)) == .heightOutOfRange)
        #expect(ProfileRules.problem(in: details(weight: 12)) == .weightOutOfRange)
    }

    @Test func ageHeightAndWeightCanBeLeftEmpty() {
        #expect(ProfileRules.problem(in: details(age: nil, height: nil, weight: nil)) == nil)
    }

    @Test func newPasswordNeedsLengthAMatchAndToDifferFromTheCurrent() {
        #expect(PasswordRules.problem(current: "Haraka2026", new: "short", confirmation: "short") == .tooShort)
        #expect(PasswordRules.problem(current: "Haraka2026", new: "NewPassword9", confirmation: "NewPassword8") == .confirmationDoesNotMatch)
        #expect(PasswordRules.problem(current: "Haraka2026", new: "Haraka2026", confirmation: "Haraka2026") == .sameAsCurrent)
        #expect(PasswordRules.problem(current: "Haraka2026", new: "NewPassword9", confirmation: "NewPassword9") == nil)
    }
}

@MainActor
struct AccountSettingsStoreTests {
    private func loadedStore(service: (any AccountSettingsService)? = nil) async -> AccountSettingsStore {
        let store = AccountSettingsStore(service: service ?? MockAccountSettingsService())
        await store.load()
        return store
    }

    @Test func loadsTheSampleProfileAndPrivacy() async {
        let store = await loadedStore()
        #expect(store.hasLoaded)
        #expect(store.profile.name == "Naser")
        #expect(store.profile.health.heightCm == 178)
        #expect(store.privacy.visibility == .friends)
    }

    @Test func savingTheProfileTrimsTheNameAndKeepsTheChange() async throws {
        let store = await loadedStore()
        var edited = store.profile
        edited.name = "  Naser A.  "
        edited.health.weightKg = 74.5

        try await store.save(edited)

        #expect(store.profile.name == "Naser A.")
        #expect(store.profile.health.weightKg == 74.5)
    }

    @Test func aBadProfileIsRefusedAndTheOldOneStays() async {
        let store = await loadedStore()
        var edited = store.profile
        edited.health.heightCm = 1700

        do {
            try await store.save(edited)
            Issue.record("The height should be refused")
        } catch let error as ProfileError {
            #expect(error == .heightOutOfRange)
        } catch {
            Issue.record("Unexpected error \(error)")
        }
        #expect(store.profile.health.heightCm == 178)
    }

    @Test func privacyChoicesAreSaved() async throws {
        let store = await loadedStore()
        var settings = store.privacy
        settings.visibility = .onlyMe
        settings.allowsFriendRequests = false

        try await store.save(settings)

        #expect(store.privacy.visibility == .onlyMe)
        #expect(!store.privacy.allowsFriendRequests)
    }

    @Test func passwordChangeNeedsTheRightCurrentPassword() async throws {
        let store = await loadedStore()

        do {
            try await store.changePassword(current: "wrong-password", new: "NewPassword9", confirmation: "NewPassword9")
            Issue.record("A wrong current password should be refused")
        } catch let error as PasswordChangeError {
            #expect(error == .wrongCurrentPassword)
        }

        try await store.changePassword(current: MockAccountSettingsService.samplePassword, new: "NewPassword9", confirmation: "NewPassword9")
        // The new password is now the current one.
        try await store.changePassword(current: "NewPassword9", new: "AnotherOne77", confirmation: "AnotherOne77")
    }

    @Test func weakOrMismatchedPasswordsNeverReachTheService() async {
        let store = await loadedStore()
        do {
            try await store.changePassword(current: MockAccountSettingsService.samplePassword, new: "abc", confirmation: "abc")
            Issue.record("A short password should be refused")
        } catch let error as PasswordChangeError {
            #expect(error == .tooShort)
        } catch {
            Issue.record("Unexpected error \(error)")
        }
    }

    @Test func deletingTheAccountCallsTheService() async throws {
        let service = MockAccountSettingsService()
        let store = await loadedStore(service: service)
        try await store.deleteAccount()
        #expect(service.isDeleted)
    }
}

@MainActor
struct NotificationStoreTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func loadedStore() async -> NotificationStore {
        let store = NotificationStore(service: MockNotificationService(now: now))
        await store.load()
        return store
    }

    @Test func loadsNewestFirstWithTheUnreadCount() async {
        let store = await loadedStore()
        #expect(store.notifications.count == 6)
        #expect(store.notifications.map(\.date) == store.notifications.map(\.date).sorted(by: >))
        #expect(store.unreadCount == 2)
    }

    @Test func readingOneLowersTheCountOnlyOnce() async throws {
        let store = await loadedStore()
        let first = try #require(store.notifications.first { !$0.isRead })

        try await store.markRead(first.id)
        try await store.markRead(first.id)

        #expect(store.unreadCount == 1)
    }

    @Test func markAllReadClearsTheBadge() async throws {
        let store = await loadedStore()
        try await store.markAllRead()
        #expect(store.unreadCount == 0)
    }

    @Test func deletingRemovesTheNotification() async throws {
        let store = await loadedStore()
        let first = try #require(store.notifications.first)
        try await store.delete(first.id)
        #expect(store.notifications.count == 5)
        #expect(!store.notifications.contains { $0.id == first.id })
    }

    @Test func notificationsFromOtherFeaturesGoToTheTopUnread() async {
        let store = await loadedStore()
        store.post(kind: .booking, title: "Session declined", message: "Lina couldn't take your session.", date: now.addingTimeInterval(60))
        #expect(store.notifications.first?.title == "Session declined")
        #expect(store.unreadCount == 3)
    }
}
