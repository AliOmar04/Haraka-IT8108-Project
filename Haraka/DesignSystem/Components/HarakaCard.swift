import SwiftUI

/// Card on the Surface colour (white in light mode) with a 1 pt Border and continuous rounded corners.
/// Holds any content; fills the available width with content aligned to the leading edge.
///
///     HarakaCard {
///         Text("My programs")
///     }
struct HarakaCard<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    init(padding: CGFloat = Spacing.cardPadding, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(.border, lineWidth: 1)
            }
    }
}

#Preview("HarakaCard") {
    VStack(spacing: Spacing.cardGap) {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text(verbatim: "My programs")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                Text(verbatim: "4 programs · 31 clients enrolled")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            }
        }
        HarakaCard(padding: Spacing.small) {
            Text(verbatim: "Custom padding")
                .font(.haraka.body)
        }
    }
    .padding(Spacing.screenMargin)
    .frame(maxHeight: .infinity)
    .background(.appBackground)
}
