import FirebaseAuth
@preconcurrency import FirebaseFirestore
import SwiftUI

/// Where a coach's or advisor's verification stands (Feature 15), read live from `users/{id}`:
/// `verification` ("pending", "approved" or "rejected"), `verificationSubmittedAt`,
/// `verificationDecidedAt` and `verificationNote`. The documents themselves are in
/// `verificationDocuments/{id}`, because every signed-in member can read `users`.
///
/// Until an admin approves them, a real coach can't create or assign programs or set their
/// availability, and a real advisor can't create or assign meal plans or set their availability.
/// Everything else works as before. Members, admins, accounts made before verification existed and
/// sample-data runs count as verified.
struct ExpertVerification: Equatable, Sendable {
    enum State: Equatable, Sendable {
        case verified
        /// Nothing uploaded yet.
        case needsDocuments
        /// Uploaded and waiting for an admin.
        case waiting
        /// Not approved. `note` says what to fix; uploading again sends it back to the admin.
        case rejected
    }

    var state: State
    var note = ""

    var isVerified: Bool { state == .verified }
    /// True when the person should be asked for their documents.
    var needsUpload: Bool { state == .needsDocuments || state == .rejected }

    static let verified = ExpertVerification(state: .verified)

    init(state: State, note: String = "") {
        self.state = state
        self.note = note
    }

    /// Reads the account document.
    init(_ data: [String: Any]?) {
        let role = data?["role"] as? String
        guard role == UserRole.coach.rawValue || role == UserRole.advisor.rawValue,
              let status = data?["verification"] as? String, status != "approved" else {
            self = .verified
            return
        }
        let submitted = (data?["verificationSubmittedAt"] as? Timestamp)?.dateValue()
        let decided = (data?["verificationDecidedAt"] as? Timestamp)?.dateValue() ?? .distantPast
        let note = data?["verificationNote"] as? String ?? ""
        if status == "rejected" {
            // Sent again after the decision: back with the admin.
            let resent = submitted.map { $0 > decided } ?? false
            self.init(state: resent ? .waiting : .rejected, note: note)
        } else {
            self.init(state: submitted == nil ? .needsDocuments : .waiting)
        }
    }
}

extension EnvironmentValues {
    /// The signed-in coach's or advisor's verification. Set by `AccountRestrictionGate`.
    @Entry var expertVerification: ExpertVerification = .verified
}

/// One file chosen on the verification screen.
struct VerificationFile: Identifiable, Equatable, Sendable {
    let id = UUID()
    var data: Data
    var isPDF: Bool
    var kind: SubmittedDocument.Kind
    var title: String

    /// "PDF · 1.2 MB" or "Photo · 640 KB".
    var detail: String {
        let size = ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)
        return isPDF ? String(localized: "PDF · \(size)") : String(localized: "Photo · \(size)")
    }
}

/// Sends a coach's or advisor's ID and certificates for verification.
@MainActor
enum ExpertVerificationUploads {
    /// Uploads every file to Cloudinary, then saves their addresses on the account and tells the
    /// admins. With sample data nothing leaves the phone.
    static func submit(_ files: [VerificationFile], media: (any MediaUploadService)? = nil) async throws {
        let media = media ?? MediaUploads.makeService()
        var stored: [[String: Any]] = []
        for (index, file) in files.enumerated() {
            let name = "verification-\(file.kind.rawValue)-\(index + 1).\(file.isPDF ? "pdf" : "jpg")"
            let uploaded = try await withDeadline(.seconds(60)) {
                try await media.upload(file.data, kind: .image, filename: name)
            }
            stored.append([
                "title": file.title,
                "kind": file.kind.rawValue,
                "detail": file.detail,
                "url": uploaded.url.absoluteString,
            ])
        }
        guard !FirebaseSetup.usesSampleData, let user = Auth.auth().currentUser else { return }
        // Both are saved, or neither. Only the expert and the admins can read the documents.
        let database = Firestore.firestore()
        let batch = database.batch()
        batch.setData(["documents": stored], forDocument: database.collection("verificationDocuments").document(user.uid))
        batch.updateData(["verificationSubmittedAt": Timestamp(date: .now)], forDocument: database.collection("users").document(user.uid))
        try await withDeadline(FirebaseSessionService.timeout) { try await batch.commit() }
        await FirestoreNotificationSender().send(AppNotification(
            kind: .moderation,
            title: String(localized: "Documents to verify"),
            message: String(localized: "\(user.displayName ?? String(localized: "An expert")) sent their ID and certificates. Open Verify to review them."),
            date: .now
        ), to: .admins)
    }
}
