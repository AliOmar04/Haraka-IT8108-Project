import Foundation
import Testing
@testable import Haraka

// Unit tests for Feature 1 · Onboarding & Health Profile: form checks, the in-memory accounts,
// and how `AppState` signs in, creates accounts and restores a session.

@MainActor
struct AccountValidationTests {

    @Test(arguments: ["naser@example.com", "a.b@uni.edu.bh", "x@y.co"])
    func acceptsEmails(_ email: String) {
        #expect(AccountValidation.isValidEmail(email))
    }

    @Test(arguments: ["", "naser", "naser@", "@example.com", "naser@example", "naser@example.c", "na ser@example.com", "a@b@c.com"])
    func rejectsEmails(_ email: String) {
        #expect(!AccountValidation.isValidEmail(email))
    }

    @Test func passwordStrengthGrowsWithLengthAndVariety() {
        #expect(AccountValidation.passwordStrength("short") == .tooShort)
        #expect(AccountValidation.passwordStrength("abcdefgh") == .weak)
        #expect(AccountValidation.passwordStrength("Abcdefg1") == .fair)
        #expect(AccountValidation.passwordStrength("Abcdefg1!") == .strong)
        #expect(AccountValidation.passwordStrength("Abcdefghijk1") == .strong)
    }

    @Test func draftNeedsANameAValidEmailAndAPassword() {
        var draft = AccountDraft(name: "  ", email: "naser@example.com", password: "Haraka123", gender: .male)
        #expect(!draft.isValid)

        draft.name = "Naser"
        #expect(draft.isValid)

        draft.password = "123"
        #expect(!draft.isValid)

        draft.password = "Haraka123"
        draft.role = .admin
        #expect(!draft.isValid, "Admins can't sign up from the app")
    }

    @Test func everyRoleMustChooseAGender() {
        for role in [UserRole.member, .coach, .advisor] {
            var draft = AccountDraft(name: "Naser", email: "naser@example.com", password: "Haraka123", role: role)
            #expect(!draft.isValid, "No gender chosen")
            draft.gender = .male
            #expect(draft.isValid)
        }
        #expect(Gender(field: "female") == .female)
        #expect(Gender(field: nil) == nil, "Older accounts have no gender")
        #expect(Gender(field: "other") == nil)
    }

    // Sprint 2 testing: "22.5" passed the check on Screen 1.3 but was saved as an empty age.
    @Test func ageAndHeightMustBeWholeNumbers() {
        #expect(HealthProfileView.check("22", 13...100, wholeNumber: true))
        #expect(!HealthProfileView.check("22.5", 13...100, wholeNumber: true))
        #expect(!HealthProfileView.check("175,5", 100...250, wholeNumber: true))
        #expect(HealthProfileView.check("", 13...100, wholeNumber: true), "Empty is allowed: the step is optional")
        #expect(!HealthProfileView.check("12", 13...100, wholeNumber: true))
        #expect(HealthProfileView.check("82.5", 30...300), "Weight may have decimals")
    }

    @Test func emailIsTrimmedAndLowerCased() {
        let draft = AccountDraft(name: "Naser", email: "  Naser@Example.COM ", password: "Haraka123")
        #expect(draft.trimmedEmail == "naser@example.com")
    }
}

@MainActor
struct MockSessionServiceTests {

    @Test func theSampleAccountCanSignIn() async throws {
        let session = MockSessionService()

        let user = try await session.signIn(email: " Naser@example.com", password: MockSessionService.samplePassword)

        #expect(user.name == "Naser")
        #expect(user.role == .member)
    }

    @Test func aWrongPasswordIsRejected() async {
        let session = MockSessionService()

        await #expect(throws: SessionError.wrongEmailOrPassword) {
            try await session.signIn(email: MockSessionService.sampleEmail, password: "nope12345")
        }
    }

    @Test func aNewAccountCanSignInAndItsEmailCannotBeReused() async throws {
        let session = MockSessionService()
        let draft = AccountDraft(name: "Fatima K.", email: "fatima@example.com", password: "Runner2026", role: .member, gender: .female)

        let created = try await session.createAccount(draft)
        let signedIn = try await session.signIn(email: "fatima@example.com", password: "Runner2026")

        #expect(signedIn == created)
        #expect(created.email == "fatima@example.com")
        await #expect(throws: SessionError.emailAlreadyInUse) {
            try await session.createAccount(draft)
        }
    }

    @Test func theHealthProfileIsSaved() async throws {
        let session = MockSessionService()
        let user = MockSessionService.sampleUser(for: .member)
        let profile = HealthProfile(goals: [.loseWeight, .sleepBetter], age: 22, heightCm: 175, weightKg: 82, ramadanMode: true)

        try await session.saveHealthProfile(profile, for: user)

        #expect(session.healthProfiles[user.id] == profile)
    }

    @Test func passwordResetNeedsAValidEmail() async throws {
        let session = MockSessionService()

        try await session.sendPasswordReset(to: "Naser@example.com")
        #expect(session.passwordResets == ["naser@example.com"])

        await #expect(throws: SessionError.invalidEmail) {
            try await session.sendPasswordReset(to: "naser")
        }
    }
}

@MainActor
struct OnboardingAppStateTests {

    @Test func signingInWithEmailShowsTheRolesTabs() async throws {
        let appState = AppState(session: MockSessionService())

        try await appState.signIn(email: MockSessionService.sampleEmail, password: MockSessionService.samplePassword)

        #expect(appState.phase == .signedIn(.member))
        #expect(appState.currentUser?.name == "Naser")
    }

    @Test func aFailedEmailSignInStaysSignedOut() async {
        let appState = AppState(session: MockSessionService())

        await #expect(throws: SessionError.wrongEmailOrPassword) {
            try await appState.signIn(email: MockSessionService.sampleEmail, password: "wrong-password")
        }
        #expect(appState.phase == .signedOut)
    }

    @Test func creatingAnAccountWaitsForOnboardingToFinish() async throws {
        let appState = AppState(session: MockSessionService())
        let draft = AccountDraft(name: "Ali S.", email: "ali@example.com", password: "Haraka2026", gender: .male)

        let user = try await appState.createAccount(draft)
        #expect(appState.phase == .signedOut, "Goals and the Quick Tour come first")

        appState.completeSignIn(as: user)
        #expect(appState.phase == .signedIn(.member))
        #expect(appState.currentUser == user)
    }

    @Test func aMemberWhoLeftDuringOnboardingGoesBackToIt() async throws {
        let session = MockSessionService()
        let appState = AppState(session: session)
        let draft = AccountDraft(name: "Huda K.", email: "huda@example.com", password: "Haraka2026", gender: .female)
        let user = try await appState.createAccount(draft)
        #expect(user.needsOnboarding)

        // The app closed before the Quick Tour; signing in again resumes onboarding.
        try await appState.signIn(email: "huda@example.com", password: "Haraka2026")
        #expect(appState.phase == .signedOut)
        #expect(appState.onboardingUser?.id == user.id)

        await appState.finishOnboarding(for: user)
        #expect(appState.phase == .signedIn(.member))
        #expect(appState.onboardingUser == nil)
        #expect(appState.currentUser?.needsOnboarding == false)

        // Finished for good: the next sign-in goes straight in.
        try await appState.signOut()
        try await appState.signIn(email: "huda@example.com", password: "Haraka2026")
        #expect(appState.phase == .signedIn(.member))
    }

    @Test func theChosenGenderBelongsToTheNewAccount() async throws {
        let session = MockSessionService()
        let advisor = try await session.createAccount(AccountDraft(
            name: "Dr. Huda", email: "huda.advisor@example.com", password: "Haraka2026", role: .advisor, gender: .female))
        #expect(advisor.gender == .female)
        await #expect(throws: SessionError.self) {
            try await session.createAccount(AccountDraft(name: "No Gender", email: "none@example.com", password: "Haraka2026"))
        }
    }

    @Test func coachesSkipMemberOnboarding() async throws {
        let appState = AppState(session: MockSessionService())
        let draft = AccountDraft(name: "Reem A.", email: "reem@example.com", password: "Haraka2026", role: .coach, gender: .female)

        let user = try await appState.createAccount(draft)

        #expect(!user.needsOnboarding)
    }

    @Test func aRememberedUserIsSignedInAtLaunch() async {
        let remembered = User(id: "uid-1", name: "Sara M.", role: .coach, email: "sara@example.com")
        let appState = AppState(session: RememberingSessionService(user: remembered))

        await appState.restoreSession()

        #expect(appState.phase == .signedIn(.coach))
        #expect(appState.currentUser == remembered)
        #expect(!appState.isRestoringSession)
    }

    @Test func nobodyRememberedStaysSignedOut() async {
        let appState = AppState(session: MockSessionService())

        await appState.restoreSession()

        #expect(appState.phase == .signedOut)
        #expect(!appState.isRestoringSession)
    }
}

/// A session service that is still signed in from "last time".
private struct RememberingSessionService: SessionService {
    let user: User

    func signIn(as role: UserRole) async throws -> User { user }
    func restoredUser() async -> User? { user }
    func signOut() async throws {}
}
