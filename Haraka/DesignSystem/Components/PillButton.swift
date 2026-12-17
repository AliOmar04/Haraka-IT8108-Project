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
        /// Green tint with a green label: "this worked". Used by `ConfirmPillButton` once tapped.
        case success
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
        case .success: .mintStrong
        }
    }

    private var background: Color {
        switch style {
        case .neutral: .border
        case .emphasized: .textPrimary
        case .success: .mintTint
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

/// A pill that confirms its own action. Tap it and it turns into a green "✓ Added" for a moment
/// (with a success tap you can feel), then goes back. Use it where one tap adds something and the
/// row stays on screen, like "+ Add" in Quick Log's Log again list.
///
///     ConfirmPillButton("+ Add", confirmedTitle: "Added") { log() }
struct ConfirmPillButton: View {
    private let title: LocalizedStringKey
    private let confirmedTitle: LocalizedStringKey
    private let action: () -> Void

    @State private var isConfirmed = false

    init(_ title: LocalizedStringKey, confirmedTitle: LocalizedStringKey, action: @escaping () -> Void) {
        self.title = title
        self.confirmedTitle = confirmedTitle
        self.action = action
    }

    var body: some View {
        Button {
            action()
            isConfirmed = true
        } label: {
            HStack(spacing: Spacing.xSmall) {
                if isConfirmed {
                    SuccessCheckmark(tint: .mintStrong, size: 16)
                }
                Text(isConfirmed ? confirmedTitle : title)
            }
            .contentTransition(.interpolate)
        }
        .buttonStyle(PillButtonStyle(style: isConfirmed ? .success : .emphasized))
        .harakaAnimation(Motion.celebrate, value: isConfirmed)
        .sensoryFeedback(.success, trigger: isConfirmed) { _, confirmed in confirmed }
        // VoiceOver says "Added" after the tap, because the pill's text changes.
        .accessibilityValue(isConfirmed ? Text(confirmedTitle) : Text(verbatim: ""))
        // Goes back to its normal look after a moment, so it can be used again.
        .task(id: isConfirmed) {
            guard isConfirmed else { return }
            try? await Task.sleep(for: .seconds(1.6))
            isConfirmed = false
        }
    }
}

#Preview("ConfirmPillButton") {
    VStack(spacing: Spacing.cardGap) {
        ConfirmPillButton("+ Add", confirmedTitle: "Added") {}
    }
    .padding(Spacing.screenMargin)
    .background(.appBackground)
}
