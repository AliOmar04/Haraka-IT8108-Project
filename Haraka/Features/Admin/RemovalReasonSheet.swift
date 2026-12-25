import SwiftUI

/// The sheet that opens when the admin removes a post or message · Feature F15 · Owner: Tariq.
/// A standard iPhone grouped list (the look of the Settings app): the admin ticks the reason the
/// author is sent, then taps Remove in the navigation bar.
struct RemovalReasonSheet: View {
    @Environment(\.dismiss) private var dismiss

    let contentKind: ReportedContentKind
    /// Called with the chosen reason when the admin confirms.
    let onConfirm: (RemovalReason) -> Void

    @State private var reason: RemovalReason = .other

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(RemovalReason.allCases) { option in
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
                        .accessibilityIdentifier("report.reason.\(option.rawValue)")
                    }
                } header: {
                    Text("Reason sent to the author")
                } footer: {
                    Text(contentKind == .post
                         ? "The post is hidden for everyone."
                         : "The message is hidden for everyone.")
                }
            }
            .navigationTitle(contentKind == .post ? "Remove Post" : "Remove Message")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("report.reason.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Remove", role: .destructive) {
                        dismiss()
                        onConfirm(reason)
                    }
                    .accessibilityIdentifier("report.reason.confirm")
                }
            }
        }
        // Six short rows fit a medium sheet; no scrolling needed.
        .presentationDetents([.medium])
    }
}

#Preview("Removal reason") {
    RemovalReasonSheet(contentKind: .post) { _ in }
}
