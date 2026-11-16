import SwiftUI

/// Full-width filled capsule button in Ignite Strong with a white label and an optional
/// leading SF Symbol. Use at most one per screen.
///
///     PrimaryButton("Start Workout", symbol: .play) { … }
struct PrimaryButton: View {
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
            label
        }
        .buttonStyle(PrimaryButtonStyle())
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
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.haraka.button)
            .foregroundStyle(.textOnAction)
            .frame(maxWidth: .infinity, minHeight: Size.primaryButtonHeight)
            .padding(.horizontal, Spacing.cardPadding)
            .background(.primaryAction, in: .capsule)
            // Soft Ignite-tinted glow, as in the mockups.
            .shadow(color: .igniteStrong.opacity(isEnabled ? 0.3 : 0), radius: 10, y: 4)
            .opacity(configuration.isPressed ? 0.85 : 1)
            // Disabled appearance is not specified in the Design Document — VERIFY in Figma.
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(.capsule)
    }
}

#Preview("PrimaryButton") {
    VStack(spacing: Spacing.cardGap) {
        PrimaryButton("Start Workout", symbol: .play) {}
        PrimaryButton("Continue") {}
        PrimaryButton("Disabled") {}
            .disabled(true)
    }
    .padding(Spacing.screenMargin)
    .frame(maxHeight: .infinity)
    .background(.appBackground)
}

#Preview("PrimaryButton — RTL, AX5") {
    PrimaryButton("Start Workout", symbol: .play) {}
        .padding(Spacing.screenMargin)
        .environment(\.layoutDirection, .rightToLeft)
        .dynamicTypeSize(.accessibility5)
}
