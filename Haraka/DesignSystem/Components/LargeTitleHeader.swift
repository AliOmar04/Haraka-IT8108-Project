import SwiftUI

/// Screen header: large title, optional Slate subtitle, and an optional trailing circular
/// icon button with a Mist fill (as on Train, Profile and Clients).
///
///     LargeTitleHeader("Clients", subtitle: "Fitness Coach · Coach Sara M.")
///     LargeTitleHeader("Train", trailingAction: .init(systemImage: "plus", label: "New workout") { … })
struct LargeTitleHeader: View {
    /// An icon-only button. `label` is required so VoiceOver can describe it.
    struct Action {
        let systemImage: String
        let label: LocalizedStringKey
        let action: () -> Void
    }

    private let title: LocalizedStringKey
    private let subtitle: LocalizedStringKey?
    private let trailingAction: Action?

    /// Grows with Dynamic Type so the icon never overflows its circle.
    @ScaledMetric(relativeTo: .headline) private var circleSize = Size.iconCircle

    init(_ title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil, trailingAction: Action? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.trailingAction = trailingAction
    }

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.small) {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text(title)
                    .font(.haraka.largeTitle)
                    .foregroundStyle(.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(.haraka.body)
                        .foregroundStyle(.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let trailingAction {
                Button(action: trailingAction.action) {
                    Image(systemName: trailingAction.systemImage)
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                        .frame(width: circleSize, height: circleSize)
                        .background(.border, in: .circle)
                        .frame(minWidth: Size.minTouchTarget, minHeight: Size.minTouchTarget)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(trailingAction.label)
            }
        }
    }
}

#Preview("LargeTitleHeader") {
    VStack(spacing: Spacing.cardGap * 2) {
        LargeTitleHeader("Clients", subtitle: "Fitness Coach · Coach Sara M.")
        LargeTitleHeader("Train", trailingAction: .init(systemImage: "plus", label: "New workout") {})
    }
    .padding(Spacing.screenMargin)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(.appBackground)
}

#Preview("LargeTitleHeader — RTL, AX3") {
    LargeTitleHeader(
        "Train",
        subtitle: "Fitness Coach · Coach Sara M.",
        trailingAction: .init(systemImage: "plus", label: "New workout") {}
    )
    .padding(Spacing.screenMargin)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(.appBackground)
    .environment(\.layoutDirection, .rightToLeft)
    .dynamicTypeSize(.accessibility3)
}
