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
///
/// When the action can fail or takes time (a nudge that is sent to a server), pass `isConfirmed`
/// yourself and set it to true only once the action worked. The pill then just shows that state
/// and stays confirmed until you reset it.
struct ConfirmPillButton: View {
    private let title: LocalizedStringKey
    private let confirmedTitle: LocalizedStringKey
    private let style: PillButton.Style
    private let external: Binding<Bool>?
    private let action: () -> Void

    @State private var ownConfirmed = false

    /// Confirms itself right after the tap, then resets after a moment.
    init(
        _ title: LocalizedStringKey,
        confirmedTitle: LocalizedStringKey,
        style: PillButton.Style = .emphasized,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.confirmedTitle = confirmedTitle
        self.style = style
        self.external = nil
        self.action = action
    }

    /// Shows the confirmed state only while `isConfirmed` is true (the caller decides when).
    init(
        _ title: LocalizedStringKey,
        confirmedTitle: LocalizedStringKey,
        style: PillButton.Style = .emphasized,
        isConfirmed: Binding<Bool>,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.confirmedTitle = confirmedTitle
        self.style = style
        self.external = isConfirmed
        self.action = action
    }

    private var isConfirmed: Bool { external?.wrappedValue ?? ownConfirmed }

    var body: some View {
        Button {
            action()
            if external == nil { ownConfirmed = true }
        } label: {
            HStack(spacing: Spacing.xSmall) {
                if isConfirmed {
                    SuccessCheckmark(tint: .mintStrong, size: 16)
                }
                Text(isConfirmed ? confirmedTitle : title)
            }
            .contentTransition(.interpolate)
        }
        .buttonStyle(PillButtonStyle(style: isConfirmed ? .success : style))
        .harakaAnimation(Motion.celebrate, value: isConfirmed)
        .sensoryFeedback(.success, trigger: isConfirmed) { _, confirmed in confirmed }
        // VoiceOver says "Added" after the tap, because the pill's text changes.
        .accessibilityValue(isConfirmed ? Text(confirmedTitle) : Text(verbatim: ""))
        // A pill that confirms itself goes back to normal after a moment, so it can be used again.
        .task(id: ownConfirmed) {
            guard ownConfirmed else { return }
            try? await Task.sleep(for: .seconds(1.6))
            ownConfirmed = false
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
