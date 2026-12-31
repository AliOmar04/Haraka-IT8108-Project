import SwiftUI

/// Screen 15.3 Expert Verification · Feature F15 · Owner: Tariq.
///
/// Lets the admin verify a coach or nutrition advisor before they can accept clients: the applicant,
/// their submitted documents (each opens in a preview), a checklist that keeps reviews consistent, and a
/// note for the applicant. Approve needs every check; Reject needs a note that says what to fix.
struct ExpertVerificationView: View {
    @Environment(AdminStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.floatingTabBarHeight) private var tabBarHeight

    let applicationID: ExpertApplication.ID

    @State private var checks: Set<VerificationCheck> = []
    @State private var note = ""
    @State private var viewing: SubmittedDocument?
    /// The decision being saved right now (its button shows a spinner).
    @State private var deciding: Outcome?
    /// The decision that was saved. Its button turns into a green "Approved" or "Rejected" in place,
    /// then this screen closes.
    @State private var outcome: Outcome?
    @State private var didFail = false
    @FocusState private var isNoteFocused: Bool

    private enum Outcome { case approved, rejected }

    var body: some View {
        if let application = store.application(id: applicationID) {
            content(for: application)
        } else {
            ContentUnavailableView {
                Label("Application not found", symbol: .verify)
            } description: {
                Text("It may already have been decided.")
            }
        }
    }

    private func content(for application: ExpertApplication) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                applicant(application)
                documents(application)
                checklist
                noteField
            }
            .readableColumn()
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.appBackground)
        .navigationTitle("Application")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The note takes several lines, so Return adds a line. Done puts the keyboard away.
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { isNoteFocused = false }
                    .accessibilityIdentifier("verify.keyboardDone")
            }
        }
        .safeAreaBar(edge: .bottom) {
            decisionButtons(for: application)
                .frame(maxWidth: Size.controlMaxWidth)
                .screenMargins()
                .padding(.top, Spacing.small)
                // Sits above the floating tab bar, which this screen is pushed under.
                .padding(.bottom, tabBarHeight + Spacing.small)
        }
        .sheet(item: $viewing) { document in
            DocumentPreviewSheet(document: document, applicantName: application.name)
        }
        .alert("Couldn't save your decision", isPresented: $didFail) {
            Button("OK") {}
        } message: {
            Text("Please try again.")
        }
    }

    // MARK: Sections

    /// "Coach Reem A." with what they applied as and how long ago.
    private func applicant(_ application: ExpertApplication) -> some View {
        HStack(spacing: Spacing.cardGap) {
            ClientAvatar()
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Text(application.kind.nameTitle)) \(application.name)")
                    .font(.haraka.title)
                    .foregroundStyle(.textPrimary)
                Text("Applied as \(Text(application.kind.singularTitle)) · \(application.appliedAt, format: .relative(presentation: .numeric, unitsStyle: .wide))")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("verify.applicant")
    }

    private func documents(_ application: ExpertApplication) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            FieldLabel("Submitted documents")
            HarakaCard {
                VStack(spacing: Spacing.cardGap) {
                    // The applicant is asked for them each time they sign in until they send them.
                    if application.documents.isEmpty {
                        Text("No documents uploaded yet. The applicant is asked for their ID and certificates when they sign in.")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(Array(application.documents.enumerated()), id: \.element.id) { index, document in
                        if index > 0 { Divider() }
                        DocumentRow(document: document) { viewing = document }
                    }
                }
            }
        }
    }

    private var checklist: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            FieldLabel("Checklist")
            HarakaCard {
                VStack(spacing: Spacing.cardGap) {
                    ForEach(Array(VerificationCheck.allCases.enumerated()), id: \.element) { index, check in
                        if index > 0 { Divider() }
                        Toggle(isOn: binding(for: check)) {
                            Text(check.title)
                                .font(.haraka.headline)
                                .foregroundStyle(.textPrimary)
                        }
                        .tint(.success)
                        .accessibilityIdentifier("verify.check.\(check.rawValue)")
                    }
                }
            }
        }
    }

    private var noteField: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            FieldLabel("Note to applicant")
            TextField("For example, please upload a clearer profile photo", text: $note, axis: .vertical)
                .font(.haraka.body)
                .lineLimit(2...5)
                .focused($isNoteFocused)
                .padding(Spacing.cardPadding)
                .background(.surface, in: .rect(cornerRadius: Radius.small, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                        .strokeBorder(.border)
                }
                .accessibilityIdentifier("verify.note")
            Text("Needed to reject. The applicant sees it.")
                .font(.haraka.caption)
                .foregroundStyle(.textSecondary)
        }
    }

    private func decisionButtons(for application: ExpertApplication) -> some View {
        HStack(spacing: Spacing.cardGap) {
            Button { decide(.rejected, for: application) } label: {
                HStack(spacing: Spacing.small) {
                    if deciding == .rejected {
                        ProgressView()
                    } else if outcome == .rejected {
                        SuccessCheckmark(tint: .textPrimary, size: 22)
                    }
                    Text(outcome == .rejected ? "Rejected" : "Reject")
                }
                .contentTransition(.interpolate)
                .harakaAnimation(Motion.celebrate, value: outcome)
            }
            .buttonStyle(OutlineButtonStyle())
            .harakaSuccessPulse(trigger: outcome == .rejected)
            .sensoryFeedback(.success, trigger: outcome) { _, new in new == .rejected }
            .disabled(!VerificationRules.canReject(note: note))
            // The button that was not chosen fades, so the chosen one stands out.
            .opacity(outcome == .approved ? 0.35 : 1)
            .allowsHitTesting(deciding == nil && outcome == nil)
            .accessibilityIdentifier("verify.reject")

            PrimaryButton(
                "Approve",
                isLoading: deciding == .approved,
                isSuccess: outcome == .approved,
                successTitle: "Approved"
            ) { decide(.approved, for: application) }
                .disabled(!VerificationRules.canApprove(checks: checks, documents: application.documents))
                .opacity(outcome == .rejected ? 0.35 : 1)
                .allowsHitTesting(deciding == nil && outcome == nil)
                .accessibilityIdentifier("verify.approve")
        }
        // Once decided, the application is no longer pending, but the chosen button must not look disabled.
        .disabled(application.status != .pending && outcome == nil)
    }

    // MARK: Actions

    private func binding(for check: VerificationCheck) -> Binding<Bool> {
        Binding(
            get: { checks.contains(check) },
            set: { isOn in
                if isOn { checks.insert(check) } else { checks.remove(check) }
            }
        )
    }

    private func decide(_ decision: Outcome, for application: ExpertApplication) {
        guard deciding == nil, outcome == nil else { return }
        isNoteFocused = false
        deciding = decision
        Task {
            do {
                if decision == .approved {
                    try await store.approve(applicationID, checks: checks)
                } else {
                    try await store.reject(applicationID, note: note)
                }
                deciding = nil
                outcome = decision
                // Let the button show its green "done" state for a moment, then close the screen.
                try? await Task.sleep(for: .seconds(1.1))
                dismiss()
            } catch {
                deciding = nil
                didFail = true
            }
        }
    }
}

extension VerificationCheck {
    var title: LocalizedStringKey {
        switch self {
        case .certificateValid: "Certificate is valid & readable"
        case .nameMatchesID: "Name matches ID"
        case .profileAppropriate: "Profile photo & bio appropriate"
        }
    }
}

/// One submitted file with a View button.
private struct DocumentRow: View {
    let document: SubmittedDocument
    let view: () -> Void

    var body: some View {
        HStack(spacing: Spacing.cardGap) {
            AdminIconTile(symbol: document.kind == .identity ? .profile : .review, tint: .textSecondary, background: .border)

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: document.title)
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                Text(verbatim: document.detail)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            PillButton("View", action: view)
                .accessibilityLabel("View \(document.title)")
        }
    }
}

/// An in-app preview of a submitted document: the uploaded photo, with a link to the original,
/// or the first page of a PDF. The sample documents have no real file behind them.
private struct DocumentPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss

    let document: SubmittedDocument
    let applicantName: String

    var body: some View {
        NavigationStack {
            if let url = document.url {
                uploaded(url)
            } else {
                sample
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// Cloudinary turns a PDF's first page into a picture when asked for `.jpg`.
    private func previewURL(for url: URL) -> URL {
        url.pathExtension.lowercased() == "pdf" ? url.deletingPathExtension().appendingPathExtension("jpg") : url
    }

    private func uploaded(_ url: URL) -> some View {
        ScrollView {
            VStack(spacing: Spacing.cardGap) {
                AsyncImage(url: previewURL(for: url)) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFit()
                            .clipShape(.rect(cornerRadius: Radius.small, style: .continuous))
                            .accessibilityLabel(Text(verbatim: document.title))
                    case .failure:
                        Label("Couldn't load the preview", symbol: .warning)
                            .foregroundStyle(.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 200)
                    default:
                        ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                    }
                }
                Text("\(document.detail) · Submitted by \(applicantName)")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                    .multilineTextAlignment(.center)
                // Cloudinary doesn't hand out PDF files on the free plan, only pictures of their pages.
                if url.pathExtension.lowercased() != "pdf" {
                    Link("Open Original", destination: url)
                        .font(.haraka.headline)
                        .frame(minHeight: Size.minTouchTarget)
                        .accessibilityIdentifier("document.open")
                }
            }
            .padding(Spacing.cardPadding)
        }
        .background(.appBackground)
        .navigationTitle(Text(verbatim: document.title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { doneButton }
    }

    private var doneButton: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button("Done") { dismiss() }
                .accessibilityIdentifier("document.done")
        }
    }

    private var sample: some View {
            VStack(spacing: Spacing.cardGap) {
                Image(symbol: document.kind == .identity ? .profile : .review)
                    .font(.system(size: 56))
                    .foregroundStyle(.textSecondary)
                    .accessibilityHidden(true)
                Text(verbatim: document.title)
                    .font(.haraka.title)
                    .foregroundStyle(.textPrimary)
                    .multilineTextAlignment(.center)
                Text(verbatim: document.detail)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                Text("Submitted by \(applicantName). This is a sample document, so there is no file to show yet.")
                    .font(.haraka.body)
                    .foregroundStyle(.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, Spacing.small)
            }
            .padding(Spacing.cardPadding * 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.appBackground)
            .navigationTitle("Document")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { doneButton }
    }
}

#Preview("Expert Verification") {
    NavigationStack {
        ExpertVerificationView(applicationID: "application-reem")
    }
    .environment(previewAdminStore())
}

#Preview("Expert Verification — Dark") {
    NavigationStack {
        ExpertVerificationView(applicationID: "application-reem")
    }
    .environment(previewAdminStore())
    .preferredColorScheme(.dark)
}

/// A store with the sample data already loaded, for previews.
@MainActor
private func previewAdminStore() -> AdminStore {
    let store = AdminStore()
    Task { await store.load() }
    return store
}
