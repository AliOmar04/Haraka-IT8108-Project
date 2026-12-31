import FirebaseFirestore
import Foundation
import Testing
@testable import Haraka

// Unit tests for Feature 15 · Expert Verification: what an account document says about a coach or advisor.

@MainActor
struct ExpertVerificationTests {
    private let earlier = Timestamp(date: Date(timeIntervalSince1970: 1_800_000_000))
    private let later = Timestamp(date: Date(timeIntervalSince1970: 1_800_000_100))

    @Test(arguments: ["coach", "advisor"])
    func aNewExpertIsAskedForDocuments(_ role: String) {
        let verification = ExpertVerification(["role": role, "verification": "pending"])
        #expect(verification.state == .needsDocuments)
        #expect(verification.needsUpload)
        #expect(!verification.isVerified)
    }

    @Test func sentDocumentsWaitForAnAdmin() {
        let verification = ExpertVerification(["role": "coach", "verification": "pending", "verificationSubmittedAt": earlier])
        #expect(verification.state == .waiting)
        #expect(!verification.needsUpload)
        #expect(!verification.isVerified)
    }

    @Test func approvalUnlocksTheAccount() {
        let verification = ExpertVerification(["role": "coach", "verification": "approved", "verificationSubmittedAt": earlier])
        #expect(verification.isVerified)
    }

    @Test func aRejectionShowsTheNoteAndAsksAgain() {
        let verification = ExpertVerification([
            "role": "advisor", "verification": "rejected", "verificationNote": "The photo is blurry.",
            "verificationSubmittedAt": earlier, "verificationDecidedAt": later,
        ])
        #expect(verification.state == .rejected)
        #expect(verification.note == "The photo is blurry.")
        #expect(verification.needsUpload)
    }

    @Test func sendingAgainAfterARejectionWaitsForAnAdmin() {
        let verification = ExpertVerification([
            "role": "advisor", "verification": "rejected",
            "verificationSubmittedAt": later, "verificationDecidedAt": earlier,
        ])
        #expect(verification.state == .waiting)
        #expect(!verification.isVerified)
    }

    @Test func membersAndOlderExpertAccountsAreNotLocked() {
        #expect(ExpertVerification(["role": "member"]).isVerified)
        #expect(ExpertVerification(["role": "coach"]).isVerified)
        #expect(ExpertVerification(nil).isVerified)
    }
}
