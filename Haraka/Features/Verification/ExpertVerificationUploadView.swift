import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Verify Your Account · Feature F15 · Owner: Tariq.
/// A coach or advisor sends a photo ID and their certificates (photos or PDFs). The files go to
/// Cloudinary and an admin checks them on the Verify tab. Shown after signing in while nothing is
/// uploaded (or after a rejection), and from Profile and the locked actions.
struct ExpertVerificationUploadView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.expertVerification) private var verification

    @State private var identity: VerificationFile?
    @State private var certificates: [VerificationFile] = []
    @State private var identityItem: PhotosPickerItem?
    @State private var certificateItems: [PhotosPickerItem] = []
    @State private var isImportingPDF = false
    @State private var isSending = false
    @State private var didSend = false
    @State private var failed = false

    private static let maxCertificates = 4
    private static let maxPhotoSide: CGFloat = 2_000

    private var canSend: Bool { identity != nil && !certificates.isEmpty && !isSending && !didSend }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.cardGap) {
                    intro
                    identityCard
                    certificatesCard
                    PrimaryButton("Send for Verification", isLoading: isSending, isSuccess: didSend, successTitle: "Sent") {
                        send()
                    }
                    .disabled(!canSend && !didSend)
                    .accessibilityIdentifier("verification.send")
                    Text("Only Haraka admins see your documents. They are used to check who you are and your qualifications.")
                        .font(.haraka.caption)
                        .foregroundStyle(.textSecondary)
                }
                .screenMargins()
                .padding(.vertical, Spacing.small)
            }
            .background(.appBackground)
            .navigationTitle("Verify Your Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Later") { dismiss() }
                        .accessibilityIdentifier("verification.later")
                }
            }
            .onChange(of: identityItem) {
                guard let item = identityItem else { return }
                identityItem = nil
                Task {
                    if let data = await Self.photoData(item) {
                        identity = VerificationFile(data: data, isPDF: false, kind: .identity, title: String(localized: "Photo ID"))
                    }
                }
            }
            .onChange(of: certificateItems) {
                let items = certificateItems
                guard !items.isEmpty else { return }
                certificateItems = []
                Task {
                    for item in items where certificates.count < Self.maxCertificates {
                        if let data = await Self.photoData(item) {
                            certificates.append(VerificationFile(
                                data: data, isPDF: false, kind: .certificate,
                                title: String(localized: "Certificate \(certificates.count + 1)")
                            ))
                        }
                    }
                }
            }
            .fileImporter(isPresented: $isImportingPDF, allowedContentTypes: [.pdf], allowsMultipleSelection: false) { result in
                addPDF(result)
            }
            .alert("Couldn't send your documents", isPresented: $failed) {
                Button("OK") {}
            } message: {
                Text("Please check your connection and try again. Each file must be under 10 MB.")
            }
        }
    }

    // MARK: Sections

    @ViewBuilder
    private var intro: some View {
        Text("Send a photo ID and your certificates. An admin checks them, usually within two days. You can keep using Haraka while you wait.")
            .font(.haraka.body)
            .foregroundStyle(.textSecondary)
        if verification.state == .rejected {
            HarakaCard {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text("Your last application wasn't approved")
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    if !verification.note.isEmpty {
                        Text(verbatim: verification.note)
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("verification.rejectedNote")
        }
    }

    private var identityCard: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Photo ID")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                Text("Your CPR card, passport or driving licence, with your name readable.")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                if let identity {
                    fileRow(identity) { self.identity = nil }
                } else {
                    PhotosPicker(selection: $identityItem, matching: .images) {
                        Label("Choose Photo", symbol: .photo)
                            .frame(maxWidth: .infinity, minHeight: Size.minTouchTarget)
                    }
                    .buttonStyle(.bordered)
        .tint(.primaryAction)
                    .accessibilityIdentifier("verification.addID")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var certificatesCard: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Certificates")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                Text("Your coaching or nutrition qualifications, as photos or PDFs (up to \(Self.maxCertificates)).")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                ForEach(certificates) { file in
                    fileRow(file) { certificates.removeAll { $0.id == file.id } }
                }
                if certificates.count < Self.maxCertificates {
                    ViewThatFits {
                        HStack(spacing: Spacing.small) { addCertificateButtons }
                        VStack(spacing: Spacing.small) { addCertificateButtons }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var addCertificateButtons: some View {
        PhotosPicker(
            selection: $certificateItems, maxSelectionCount: Self.maxCertificates - certificates.count, matching: .images
        ) {
            Label("Add Photos", symbol: .photo)
                .frame(maxWidth: .infinity, minHeight: Size.minTouchTarget)
        }
        .buttonStyle(.bordered)
        .tint(.primaryAction)
        .accessibilityIdentifier("verification.addCertificatePhoto")
        Button { isImportingPDF = true } label: {
            Label("Add PDF", symbol: .review)
                .frame(maxWidth: .infinity, minHeight: Size.minTouchTarget)
        }
        .buttonStyle(.bordered)
        .tint(.primaryAction)
        .accessibilityIdentifier("verification.addCertificatePDF")
    }

    private func fileRow(_ file: VerificationFile, remove: @escaping () -> Void) -> some View {
        HStack(spacing: Spacing.cardGap) {
            Group {
                if !file.isPDF, let image = UIImage(data: file.data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(symbol: .review)
                        .font(.haraka.headline)
                        .foregroundStyle(.textSecondary)
                }
            }
            .frame(width: 52, height: 52)
            .background(.border)
            .clipShape(.rect(cornerRadius: Radius.small, style: .continuous))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: file.title)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textPrimary)
                Text(verbatim: file.detail)
                    .font(.haraka.caption)
                    .foregroundStyle(.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Remove", systemImage: AppSymbol.delete.rawValue, role: .destructive, action: remove)
                .labelStyle(.iconOnly)
                .frame(minWidth: Size.minTouchTarget, minHeight: Size.minTouchTarget)
                .disabled(isSending)
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: Actions

    private func addPDF(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), !data.isEmpty else { return }
        certificates.append(VerificationFile(
            data: data, isPDF: true, kind: .certificate,
            title: url.deletingPathExtension().lastPathComponent
        ))
    }

    private func send() {
        guard canSend, let identity else { return }
        isSending = true
        Task {
            do {
                try await ExpertVerificationUploads.submit([identity] + certificates)
                isSending = false
                didSend = true
                try? await Task.sleep(for: .seconds(1))
                dismiss()
            } catch {
                isSending = false
                failed = true
            }
        }
    }

    /// A picked photo, shrunk and saved again as JPEG (which also leaves out where it was taken).
    private static func photoData(_ item: PhotosPickerItem) async -> Data? {
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else { return nil }
        let scale = min(1, maxPhotoSide / max(image.size.width, image.size.height, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        guard let small = await image.byPreparingThumbnail(ofSize: size) else { return nil }
        return small.jpegData(compressionQuality: 0.8)
    }
}

/// Shown in place of an action only verified experts can take, with a way to verify.
struct VerificationRequiredNote: View {
    @Environment(\.expertVerification) private var verification
    @State private var isUploading = false
    let action: LocalizedStringKey

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Label("Verification needed", symbol: .verify)
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                message
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                if verification.needsUpload {
                    Button("Verify Your Account") { isUploading = true }
                        .font(.haraka.subheadline)
                        .frame(minHeight: Size.minTouchTarget)
                        .accessibilityIdentifier("verification.open")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("verification.required")
        .sheet(isPresented: $isUploading) { ExpertVerificationUploadView() }
    }

    private var message: Text {
        verification.state == .waiting
            ? Text("An admin is checking your documents. You can \(Text(action)) once you're verified.")
            : Text("Send your ID and certificates. You can \(Text(action)) once an admin verifies you.")
    }
}

#Preview("Verify") {
    ExpertVerificationUploadView()
        .environment(\.expertVerification, ExpertVerification(state: .rejected, note: "The certificate photo is blurry."))
}
