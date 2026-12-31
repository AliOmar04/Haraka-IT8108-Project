import SwiftUI

/// A row of views side by side, which stacks them vertically at accessibility text sizes, where
/// side by side would cut words off ("Bad / ges", "AI ri…"). At other sizes it is a plain `HStack`.
///
///     AccessibleRow(spacing: Spacing.tileGap) {
///         StatTile(...)
///         StatTile(...)
///     }
struct AccessibleRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    var alignment: VerticalAlignment = .center
    var spacing: CGFloat?
    @ViewBuilder var content: Content

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        layout { content }
    }
}

#Preview("AccessibleRow — AX3") {
    AccessibleRow(spacing: Spacing.tileGap) {
        StatTile(symbol: .move, tint: .igniteStrong, label: "Day streak", value: "4")
        StatTile(symbol: .record, tint: .reward, label: "Badges", value: "2")
    }
    .padding()
    .environment(\.dynamicTypeSize, .accessibility3)
}
