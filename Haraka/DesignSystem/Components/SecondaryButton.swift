import SwiftUI

/// Full-width neutral capsule button (Border fill, Text Primary label), the same size as
/// `PrimaryButton`. For the secondary action beside or below the one primary action,
/// e.g. "Pause" next to "Next Exercise", or "+ Add Set".
///
///     SecondaryButton("Pause", symbol: .pause) { … }
struct SecondaryButton: View {
    private let title: LocalizedStringKey
    private let symbol: AppSymbol?
    private let action: () -> Void

    init(_ title: LocalizedStringKey, symbol: AppSymbol? = nil, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            if let symbol {
                Label(title, symbol: symbol)
            } else {
                Text(title)
            }
        }
        .buttonStyle(SecondaryButtonStyle())
    }
}

private struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.haraka.button)
            .foregroundStyle(.textPrimary)
            .frame(maxWidth: .infinity, minHeight: Size.primaryButtonHeight)
            .padding(.horizontal, Spacing.cardPadding)
            .background(.border, in: .capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .opacity(isEnabled ? 1 : 0.4)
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
