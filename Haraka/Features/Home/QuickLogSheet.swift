import SwiftUI

/// Quick Log sheet — Screen 3.3 · Feature 3 · Owner: Naser.
/// Presented from every Member tab by the `+` button in `MemberTabView`.
/// Foundation placeholder: the feature owner replaces this view's content (keep Cancel).
struct QuickLogSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Text(verbatim: "Quick Log — Screen 3.3 · Feature 3 · Owner: Naser")
                .font(.haraka.body)
                .foregroundStyle(.textSecondary)
                .multilineTextAlignment(.center)
                .padding(Spacing.screenMargin)
                .accessibilityIdentifier("quickLog.body")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.appBackground)
                .navigationTitle("Quick Log")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") {
                            dismiss()
                        }
                        .accessibilityIdentifier("quickLog.cancel")
                    }
                }
        }
    }
}

#Preview {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            QuickLogSheet()
        }
}
