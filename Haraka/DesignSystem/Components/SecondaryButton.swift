import SwiftUI

/// Full-width neutral capsule button (Border fill, Text Primary label), the same size as
/// `PrimaryButton`. For the secondary action beside or below the one primary action,
/// e.g. "Pause" next to "Next Exercise", or "+ Add Set".
///
///     SecondaryButton("Pause", symbol: .pause) { … }
///
/// Like `PrimaryButton`, it can show what happened to its own action in the same place:
/// `isLoading` grows a spinner beside the label, and `isSuccess` turns it mint green with a
/// drawing tick and `successTitle` (for example "Warned"), a swell and a success tap.
struct SecondaryButton: View {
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
                        .transition(.scale.combined(with: .opacity))
                }
                if isSuccess {
                    Text(successTitle)
                } else if let symbol {
                    Label(title, symbol: symbol)
                } else {
                    Text(title)
                }
            }
            .contentTransition(.interpolate)
            .harakaAnimation(Motion.celebrate, value: isSuccess)
            .harakaAnimation(Motion.quick, value: isLoading)
        }
        .buttonStyle(SecondaryButtonStyle(isSuccess: isSuccess))
        .harakaSuccessPulse(trigger: isSuccess)
        .sensoryFeedback(.success, trigger: isSuccess) { _, success in success }
        .allowsHitTesting(!isLoading && !isSuccess)
    }
}

private struct SecondaryButtonStyle: ButtonStyle {
    let isSuccess: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.haraka.button)
            .foregroundStyle(isSuccess ? Color.mintStrong : Color.textPrimary)
            .frame(maxWidth: .infinity, minHeight: Size.primaryButtonHeight)
            .padding(.horizontal, Spacing.cardPadding)
            .background(isSuccess ? Color.mintTint : Color.border, in: .capsule)
            .overlay {
                if isSuccess { Capsule().strokeBorder(Color.mintStrong, lineWidth: 1.5) }
            }
            .opacity(configuration.isPressed ? 0.7 : 1)
            // A finished (success) button never looks disabled, even if its screen is locked.
            .opacity(isEnabled || isSuccess ? 1 : 0.4)
            .contentShape(.capsule)
            .harakaPressFeedback(isPressed: configuration.isPressed)
    }
}

#Preview("SecondaryButton") {
    VStack(spacing: Spacing.cardGap) {
        SecondaryButton("Add Set", symbol: .add) {}
        HStack(spacing: Spacing.cardGap) {
            SecondaryButton("Pause", symbol: .pause) {}
            PrimaryButton("Next Exercise") {}
        }
    }
    .padding(Spacing.screenMargin)
    .frame(maxHeight: .infinity)
    .background(.appBackground)
}
