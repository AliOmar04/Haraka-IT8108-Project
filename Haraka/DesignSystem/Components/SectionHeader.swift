import SwiftUI

/// Section title with an optional trailing text link in Ignite Strong (e.g. "See all").
///
///     SectionHeader("Needs attention", linkTitle: "See all") { … }
struct SectionHeader: View {
    private let title: LocalizedStringKey
    private let linkTitle: LocalizedStringKey?
    private let linkAction: (() -> Void)?

    init(_ title: LocalizedStringKey, linkTitle: LocalizedStringKey? = nil, linkAction: (() -> Void)? = nil) {
        self.title = title
        self.linkTitle = linkTitle
        self.linkAction = linkAction
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
            Text(title)
                .font(.haraka.title)
                .foregroundStyle(.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let linkTitle, let linkAction {
                Button(linkTitle, action: linkAction)
                    .font(.haraka.body)
                    .foregroundStyle(.textLink)
                    .buttonStyle(.plain)
                    .frame(minHeight: Size.minTouchTarget)
                    .contentShape(.rect)
            }
        }
    }
}

#Preview("SectionHeader") {
    VStack(spacing: Spacing.cardGap) {
        SectionHeader("Needs attention", linkTitle: "See all") {}
        SectionHeader("Quick start")
    }
    .padding(Spacing.screenMargin)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(.appBackground)
}
