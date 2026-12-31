import SwiftUI

/// Screen 15.4 Suspend or Ban User · Feature F15 · Owner: Tariq.
///
/// Opened from Review Report or from a person on the Users tab. The admin chooses a suspension (with a duration) or a ban, picks the
/// reason the user will be sent and can add a note. A ban asks for a second confirmation because
/// it lasts until an admin lifts it. The button spins, turns green and the sheet closes.
struct SanctionSheet: View {
    @Environment(AdminStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let userHandle: String
    var reportID: ModerationReport.ID?
    /// The account, when the admin chose it on the Users tab.
    var userID: String?

    @State private var kind: UserSanction.Kind = .suspension
    @State private var duration: SuspensionDuration = .sevenDays
    @State private var reason: SanctionReason?
    @State private var note = ""
    @State private var isConfirmingBan = false
    @State private var isSaving = false
    @State private var didSave = false
    @State private var failure: SanctionError?
    @State private var didFail = false

    private var canSave: Bool { reason != nil && !isSaving && !didSave }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Action", selection: $kind) {
                        Text("Suspend").tag(UserSanction.Kind.suspension)
                        Text("Ban").tag(UserSanction.Kind.ban)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("sanction.kind")

                    if kind == .suspension {
                        Picker("Duration", selection: $duration) {
                            ForEach(SuspensionDuration.allCases) { duration in
                                Text(duration.title).tag(duration)
                            }
                        }
                        .accessibilityIdentifier("sanction.duration")
                    }
                } footer: {
                    Text(kind == .suspension
                         ? "\(userHandle) will be locked out of Haraka and told the reason."
                         : "A ban has no end date. It lasts until an admin lifts it from the Users tab.")
                }

                Section("Reason") {
                    reasonList
                }

                Section("Note") {
                    TextField("Add a note (optional)", text: $note, axis: .vertical)
                        .lineLimit(2...5)
                        .accessibilityIdentifier("sanction.note")
                }
            }
            // Room for the button below, so the Note field can scroll clear of it.
            .contentMargins(.bottom, Size.primaryButtonHeight + Spacing.cardGap * 2, for: .scrollContent)
            .navigationTitle(kind == .suspension ? "Suspend User" : "Ban User")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("sanction.cancel")
                }
            }
            .safeAreaBar(edge: .bottom) {
                PrimaryButton(
                    kind == .suspension ? "Suspend User" : "Ban User",
                    isLoading: isSaving,
                    isSuccess: didSave,
                    successTitle: kind == .suspension ? "Suspended" : "Banned"
                ) {
                    if kind == .ban { isConfirmingBan = true } else { save() }
                }
                .disabled(!canSave && !didSave)
                .frame(maxWidth: Size.controlMaxWidth)
                .screenMargins()
                .padding(.vertical, Spacing.small)
                .accessibilityIdentifier("sanction.save")
            }
            .confirmationDialog("Ban \(userHandle)?", isPresented: $isConfirmingBan, titleVisibility: .visible) {
                Button("Ban User", role: .destructive) { save() }
                    .accessibilityIdentifier("sanction.confirmBan")
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("They cannot use Haraka until an admin lifts the ban.")
            }
            .alert("Couldn't save this decision", isPresented: $didFail) {
                Button("OK") {}
            } message: {
                Text(failure == .alreadySanctioned ? "This user is already suspended or banned." : "Please try again.")
            }
        }
    }

    /// One row per reason, with a tick on the chosen one. The admin has to choose one.
    private var reasonList: some View {
        ForEach(SanctionReason.allCases) { option in
            Button {
                reason = option
            } label: {
                HStack {
                    Text(option.title)
                        .foregroundStyle(.textPrimary)
                    Spacer()
                    if reason == option {
                        Image(systemName: "checkmark")
                            .fontWeight(.semibold)
                            .foregroundStyle(Color.primaryAction)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(.rect)
            }
            .accessibilityAddTraits(reason == option ? .isSelected : [])
            .accessibilityIdentifier("sanction.reason.\(option.rawValue)")
        }
    }

    private func save() {
        guard let reason, !isSaving, !didSave else { return }
        isSaving = true
        Task {
            do {
                if kind == .suspension {
                    try await store.suspend(userHandle, for: duration, reason: reason, note: note, reportID: reportID, userID: userID)
                } else {
                    try await store.ban(userHandle, reason: reason, note: note, reportID: reportID, userID: userID)
                }
                isSaving = false
                didSave = true
                // Let the button show its green state for a moment, then close the sheet.
                try? await Task.sleep(for: .seconds(1.1))
                dismiss()
            } catch {
                isSaving = false
                failure = error as? SanctionError
                didFail = true
            }
        }
    }
}

#Preview("Suspend or Ban") {
    SanctionSheet(userHandle: "user_fit99", reportID: 2041)
        .environment(AdminStore())
}
