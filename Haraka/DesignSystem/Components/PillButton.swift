import SwiftUI

/// Small capsule button for row and card actions ("Review", "Join", "Nudge").
/// The visual capsule is compact, but the tappable area is at least 44 × 44 pt.
///
///     PillButton("Review") { … }
///     PillButton("Nudge", style: .emphasized) { … }
struct PillButton: View {
    enum Style {
        /// Border (Mist) fill, Text Primary label. The default for secondary actions.
        case neutral
        /// Text Primary fill with a Surface label: Ink and white in light mode, inverted in
        /// dark mode so it still stands out. For the one action to draw attention to.
        case emphasized
    }

    private let title: LocalizedStringKey
    private let style: Style
    private let action: () -> Void

    init(_ title: LocalizedStringKey, style: Style = .neutral, action: @escaping () -> Void) {
        self.title = title
        self.style = style
        self.action = action
    }

    var body: some View {
        Button(title, action: action)
            .buttonStyle(PillButtonStyle(style: style))
    }
}

/// The pill look on its own, for a `NavigationLink` that should look like a `PillButton`
/// (e.g. a "Review" pill that opens a screen): `.buttonStyle(PillButtonStyle(style: .neutral))`.
struct PillButtonStyle: ButtonStyle {
    let style: PillButton.Style

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.haraka.pill)
            .foregroundStyle(foreground)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minHeight: Size.pillHeight)
            .background(background, in: .capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
            // Expand the hit area to the minimum touch target without changing the visual.
            .frame(minWidth: Size.minTouchTarget, minHeight: Size.minTouchTarget)
            .contentShape(.rect)
            .harakaPressFeedback(isPressed: configuration.isPressed)
    }

    private var foreground: Color {
        switch style {
        case .neutral: .textPrimary
        case .emphasized: .surface
        }
    }

    private var background: Color {
        switch style {
        case .neutral: .border
        case .emphasized: .textPrimary
        }
    }
}

#Preview("PillButton") {
    VStack(spacing: Spacing.cardGap) {
        HStack {
            PillButton("Review") {}
            PillButton("Join") {}
            PillButton("Nudge", style: .emphasized) {}
        }
        HStack {
            PillButton("Review") {}
            PillButton("Nudge", style: .emphasized) {}
        }
        .dynamicTypeSize(.accessibility3)
    }
    .padding(Spacing.screenMargin)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.appBackground)
}
