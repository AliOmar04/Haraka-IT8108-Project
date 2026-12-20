import SwiftUI

/// The sheet that opens when the admin removes a post or message · Feature F15 · Owner: Tariq.
/// The admin picks the reason the author is sent from one compact list, then confirms. It replaces
/// a long stack of buttons, so the choice and the consequence are on one small screen.
struct RemovalReasonSheet: View {
    @Environment(\.dismiss) private var dismiss

    let contentKind: ReportedContentKind
    /// Called with the chosen reason when the admin confirms.
    let onConfirm: (RemovalReason) -> Void

    @State private var reason: RemovalReason = .other

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                Text(contentKind == .post
                     ? "The post is hidden for everyone. The author is sent the reason you choose."
                     : "The message is hidden for everyone. The author is sent the reason you choose.")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)

                HarakaCard {
                    VStack(spacing: 0) {
                        ForEach(Array(RemovalReason.allCases.enumerated()), id: \.element) { index, option in
                            if index > 0 { Divider() }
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
                                .frame(minHeight: Size.minTouchTarget)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(reason == option ? .isSelected : [])
                            .accessibilityIdentifier("report.reason.\(option.rawValue)")
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: Size.controlMaxWidth, alignment: .leading)
            .screenMargins()
            .padding(.top, Spacing.small)
            .background(.appBackground)
            .navigationTitle(contentKind == .post ? "Remove Post" : "Remove Message")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("report.reason.cancel")
                }
            }
            .safeAreaBar(edge: .bottom) {
                Button {
                    dismiss()
                    onConfirm(reason)
                } label: {
                    Text(contentKind == .post ? "Remove Post and Send Reason" : "Remove Message and Send Reason")
                }
                .buttonStyle(DestructiveOutlineStyle())
                .frame(maxWidth: Size.controlMaxWidth)
                .screenMargins()
                .padding(.vertical, Spacing.small)
                .accessibilityIdentifier("report.reason.confirm")
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview("Removal reason") {
    RemovalReasonSheet(contentKind: .post) { _ in }
}
