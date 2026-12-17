import SwiftUI

/// Full-width filled capsule button in Ignite Strong with a white label and an optional
/// leading SF Symbol. Use at most one per screen.
///
///     PrimaryButton("Start Workout", symbol: .play) { … }
///
/// The button can show what happened to its own action, in the same place, without a pop-up:
/// - `isLoading`: a small spinner grows in beside the label and taps are ignored.
/// - `isSuccess`: the button turns mint green, a tick draws itself beside `successTitle`
///   (for example "Approved"), it swells once, and a success tap is felt. Taps are ignored.
struct PrimaryButton: View {
    private let title: LocalizedStringKey
    private let symbol: AppSymbol?
    private let isLoading: Bool
    private let isSuccess: Bool
    private let successTitle: LocalizedStringKey
    private let action: () -> Void

    init(
        _ title: LocalizedStringKey,
        symbol: AppSymbol? = nil,
        isLoading: Bool = false,
        isSuccess: Bool = false,
        successTitle: LocalizedStringKey = "Done",
        action: @escaping () -> Void
    ) {
        self.title = title
        self.symbol = symbol
        self.isLoading = isLoading
        self.isSuccess = isSuccess
        self.successTitle = successTitle
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.small) {
                if isSuccess {
                    SuccessCheckmark(tint: .mintStrong, size: 22)
                } else if isLoading {
                    ProgressView()
                        .tint(.textOnAction)
                        .transition(.scale.combined(with: .opacity))
                }
                if isSuccess {
                    Text(successTitle)
                } else {
                    label
                }
            }
            .contentTransition(.interpolate)
            .harakaAnimation(Motion.celebrate, value: isSuccess)
            .harakaAnimation(Motion.quick, value: isLoading)
        }
        .buttonStyle(PrimaryButtonStyle(isSuccess: isSuccess))
        .harakaSuccessPulse(trigger: isSuccess)
        .sensoryFeedback(.success, trigger: isSuccess) { _, success in success }
        // Ignore taps while working or once done, without the greyed-out look of `.disabled`.
        .allowsHitTesting(!isLoading && !isSuccess)
    }

    @ViewBuilder
    private var label: some View {
        if let symbol {
            Label(title, symbol: symbol)
        } else {
            Text(title)
        }
    }
}

private struct PrimaryButtonStyle: ButtonStyle {
    let isSuccess: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.haraka.button)
            .foregroundStyle(isSuccess ? Color.mintStrong : Color.textOnAction)
            .frame(maxWidth: .infinity, minHeight: Size.primaryButtonHeight)
            .padding(.horizontal, Spacing.cardPadding)
            // Mint tint with a mint label is the palette's tested "strong on tint" pair, so the
            // success state stays readable in light and dark mode.
            .background(isSuccess ? Color.mintTint : Color.primaryAction, in: .capsule)
            .overlay {
                if isSuccess { Capsule().strokeBorder(Color.mintStrong, lineWidth: 1.5) }
            }
            // Soft Ignite-tinted glow, as in the mockups.
            .shadow(color: .igniteStrong.opacity(isEnabled && !isSuccess ? 0.3 : 0), radius: 10, y: 4)
            .opacity(configuration.isPressed ? 0.85 : 1)
            // Disabled appearance is not specified in the Design Document — VERIFY in Figma.
            // A finished (success) button never looks disabled, even if its screen is locked.
            .opacity(isEnabled || isSuccess ? 1 : 0.4)
            .contentShape(.capsule)
            .harakaPressFeedback(isPressed: configuration.isPressed)
    }
}

#Preview("PrimaryButton") {
    VStack(spacing: Spacing.cardGap) {
        PrimaryButton("Start Workout", symbol: .play) {}
        PrimaryButton("Continue") {}
        PrimaryButton("Disabled") {}
            .disabled(true)
        PrimaryButton("Signing In…", isLoading: true) {}
        PrimaryButton("Approve", isSuccess: true, successTitle: "Approved") {}
    }
    .padding(Spacing.screenMargin)
    .frame(maxHeight: .infinity)
    .background(.appBackground)
}

#Preview("PrimaryButton — RTL, AX5") {
    // The loading and done states must still fit at the largest text size.
    VStack(spacing: Spacing.cardGap) {
        PrimaryButton("Start Workout", symbol: .play) {}
        PrimaryButton("Confirm Booking", isLoading: true) {}
        PrimaryButton("Confirm Booking", isSuccess: true, successTitle: "Booked") {}
        SecondaryButton("Warn User", isSuccess: true, successTitle: "Warned") {}
    }
    .padding(Spacing.screenMargin)
    .environment(\.layoutDirection, .rightToLeft)
    .dynamicTypeSize(.accessibility5)
}
