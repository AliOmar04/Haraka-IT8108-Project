import SwiftUI

/// Screen 15.4 Suspend or Ban User · Feature F15 · Owner: Tariq.
///
/// Opened from Review Report. The admin chooses a suspension (with a duration) or a ban, picks the
/// reason the user will be sent and can add a note. A ban asks for a second confirmation because
/// it lasts until an admin lifts it. The button spins, turns green and the sheet closes.
struct SanctionSheet: View {
    @Environment(AdminStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let userHandle: String
    var reportID: ModerationReport.ID?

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
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.cardGap) {
                    Text("\(userHandle) will be locked out of Haraka and told the reason.")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)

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
                    } else {
                        Text("A ban has no end date. It lasts until an admin lifts it from the Users tab.")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }

                    reasonList

                    TextField("Add a note (optional)", text: $note, axis: .vertical)
                        .lineLimit(2...5)
                        .font(.haraka.body)
                        .padding(Spacing.cardPadding)
                        .background(.surface, in: .rect(cornerRadius: Radius.small, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                                .strokeBorder(.border)
                        }
                        .accessibilityIdentifier("sanction.note")
                }
                .screenMargins()
                .padding(.vertical, Spacing.small)
            }
            .background(.appBackground)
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
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("Reason")
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)
            ForEach(SanctionReason.allCases) { option in
                Button {
                    reason = option
                } label: {
                    HStack {
                        Text(option.title)
                            .font(.haraka.body)
                            .foregroundStyle(.textPrimary)
                        Spacer()
                        Image(symbol: reason == option ? .done : .notDone)
                            .symbolVariant(reason == option ? .circle.fill : .none)
                            .foregroundStyle(reason == option ? Color.primaryAction : Color.textSecondary)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, Spacing.cardPadding)
                    .frame(minHeight: Size.minTouchTarget + Spacing.small)
                    .background(.surface, in: .rect(cornerRadius: Radius.small, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                            .strokeBorder(reason == option ? Color.primaryAction : Color.border)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(reason == option ? .isSelected : [])
                .accessibilityIdentifier("sanction.reason.\(option.rawValue)")
            }
        }
    }

    private func save() {
        guard let reason, !isSaving, !didSave else { return }
        isSaving = true
        Task {
            do {
                if kind == .suspension {
                    try await store.suspend(userHandle, for: duration, reason: reason, note: note, reportID: reportID)
                } else {
                    try await store.ban(userHandle, reason: reason, note: note, reportID: reportID)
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
