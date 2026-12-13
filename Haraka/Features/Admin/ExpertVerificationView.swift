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
    @State private var isSaving = false
    @State private var decision: Decision?
    @State private var didFail = false
    @FocusState private var isNoteFocused: Bool

    /// What the admin just decided, shown in the confirmation.
    private enum Decision: Identifiable {
        case approved
        case rejected
        var id: Self { self }
    }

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
        .alert(decisionTitle, isPresented: Binding(get: { decision != nil }, set: { if !$0 { decision = nil } })) {
            Button("OK") { dismiss() }
        } message: {
            decisionMessage(for: application)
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
            Button("Reject") { decide(approved: false) }
                .buttonStyle(OutlineButtonStyle())
                .disabled(!VerificationRules.canReject(note: note) || isSaving)
                .accessibilityIdentifier("verify.reject")

            PrimaryButton("Approve") { decide(approved: true) }
                .disabled(!VerificationRules.canApprove(checks: checks) || isSaving)
                .accessibilityIdentifier("verify.approve")
        }
        .disabled(application.status != .pending)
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

    private func decide(approved: Bool) {
        isNoteFocused = false
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                if approved {
                    try await store.approve(applicationID, checks: checks)
                    decision = .approved
                } else {
                    try await store.reject(applicationID, note: note)
                    decision = .rejected
                }
            } catch {
                didFail = true
            }
        }
    }

    private var decisionTitle: LocalizedStringKey {
        decision == .rejected ? "Application rejected" : "Application approved"
    }

    private func decisionMessage(for application: ExpertApplication) -> Text {
        decision == .rejected
            ? Text("Your note was sent to \(application.name).")
            : Text("\(application.name) now has the verified badge and can accept clients.")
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

/// An in-app preview of a submitted document. The sample documents have no real file behind them.
private struct DocumentPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss

    let document: SubmittedDocument
    let applicantName: String

    var body: some View {
        NavigationStack {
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
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("document.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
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
