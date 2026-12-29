import SwiftUI

/// Small card with an icon, a label and a big value, used in rows of three
/// (e.g. "kcal 186", "bpm 128", "sets 7/15" on Active Workout, "Steps 6,240" on Home).
/// Tiles grow to fill the height they are offered, so in a row they all match the tallest
/// one when the row is given `.fixedSize(horizontal: false, vertical: true)`.
///
///     HStack {
///         StatTile(symbol: .move, tint: .igniteStrong, label: "kcal", value: "186")
///         …
///     }
///     .fixedSize(horizontal: false, vertical: true)
struct StatTile: View {
    private let symbol: AppSymbol
    private let tint: Color
    private let label: LocalizedStringKey
    private let value: String
    @Environment(\.dynamicTypeSize) private var typeSize

    init(symbol: AppSymbol, tint: Color, label: LocalizedStringKey, value: String) {
        self.symbol = symbol
        self.tint = tint
        self.label = label
        self.value = value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            Label {
                Text(label)
                    .foregroundStyle(.textSecondary)
            } icon: {
                Image(symbol: symbol)
                    .foregroundStyle(tint)
            }
            .font(.haraka.subheadline)
            .lineLimit(2)
            // From XXX Large the icon sits above the label, so a word like "Clients" gets the whole
            // tile width instead of splitting mid-word next to a wide icon.
            .labelStyle(StatTileLabelStyle(stacksIcon: typeSize >= .xxxLarge))

            // Keeps the values of a row on one line even when one label wraps to two lines
            // (narrow phones, larger text sizes). Takes no space when the labels match.
            Spacer(minLength: 0)

            Text(value)
                .font(.haraka.statValue)
                .foregroundStyle(.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                // Odometer: the digits roll into place instead of swapping.
                .contentTransition(.numericText())
                .harakaAnimation(Motion.quick, value: value)
        }
        .padding(Spacing.cardGap)
        .frame(maxWidth: .infinity, minHeight: Size.statTileHeight, maxHeight: .infinity, alignment: .topLeading)
        .background(.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(.border)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Icon beside the label, or above it at large text sizes.
private struct StatTileLabelStyle: LabelStyle {
    let stacksIcon: Bool

    func makeBody(configuration: Configuration) -> some View {
        if stacksIcon {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                configuration.icon
                configuration.title
            }
        } else {
            Label(configuration)
        }
    }
}

#Preview("StatTile") {
    HStack(spacing: Spacing.tileGap) {
        StatTile(symbol: .move, tint: .igniteStrong, label: "kcal", value: "186")
        StatTile(symbol: .heartRate, tint: .coralStrong, label: "bpm", value: "128")
        StatTile(symbol: .done, tint: .success, label: "sets", value: "7/15")
    }
    .fixedSize(horizontal: false, vertical: true)
    .padding(Spacing.screenMargin)
    .frame(maxHeight: .infinity)
    .background(.appBackground)
}
