#if DEBUG
import SwiftUI

// Preview-only reference sheet that shows every design token, for visual QA against the
// Design Document / Figma. Not used in the app.

private struct TokenSheet: View {
    private let families: [(name: String, tint: Color, base: Color, strong: Color)] = [
        ("Ignite", .igniteTint, .igniteBase, .igniteStrong),
        ("Amber", .amberTint, .amberBase, .amberStrong),
        ("Coral", .coralTint, .coralBase, .coralStrong),
        ("Mint", .mintTint, .mintBase, .mintStrong),
        ("Lagoon", .lagoonTint, .lagoonBase, .lagoonStrong),
        ("Indigo", .indigoTint, .indigoBase, .indigoStrong),
    ]

    private let neutrals: [(name: String, color: Color)] = [
        ("Ink", .ink), ("Slate", .slate), ("Mist", .mist), ("Cloud", .cloud), ("White", .white),
    ]

    /// Semantic colours: these are the ones that change in dark mode.
    private let semantics: [(name: String, color: Color)] = [
        ("Background", .appBackground), ("Surface", .surface), ("Border", .border),
        ("Text 1", .textPrimary), ("Text 2", .textSecondary), ("Action", .primaryAction),
    ]

    private let fonts: [(name: String, font: Font)] = [
        ("largeTitle", .haraka.largeTitle),
        ("title", .haraka.title),
        ("statValue", .haraka.statValue),
        ("headline", .haraka.headline),
        ("body", .haraka.body),
        ("subheadline", .haraka.subheadline),
        ("button", .haraka.button),
        ("pill", .haraka.pill),
        ("caption", .haraka.caption),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                section("Palette (Tint / Base / Strong)") {
                    ForEach(families, id: \.name) { family in
                        HStack(spacing: Spacing.small) {
                            Text(verbatim: family.name)
                                .font(.haraka.subheadline)
                                .frame(width: 64, alignment: .leading)
                            swatch(family.tint)
                            swatch(family.base)
                            swatch(family.strong)
                        }
                    }
                }

                section("Neutrals") {
                    HStack(spacing: Spacing.small) {
                        ForEach(neutrals, id: \.name) { neutral in
                            VStack(spacing: Spacing.xSmall) {
                                swatch(neutral.color)
                                Text(verbatim: neutral.name)
                                    .font(.haraka.caption)
                                    .foregroundStyle(.textSecondary)
                            }
                        }
                    }
                }

                section("Semantic (change in dark mode)") {
                    HStack(spacing: Spacing.small) {
                        ForEach(semantics, id: \.name) { semantic in
                            VStack(spacing: Spacing.xSmall) {
                                swatch(semantic.color)
                                Text(verbatim: semantic.name)
                                    .font(.haraka.caption)
                                    .foregroundStyle(.textSecondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                        }
                    }
                }

                section("Gradients") {
                    HStack(spacing: Spacing.small) {
                        RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                            .fill(LinearGradient.energy)
                        RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                            .fill(LinearGradient.calm)
                    }
                    .frame(height: Size.iconCircle)
                }

                section("Pillars") {
                    HStack(spacing: Spacing.tileGap) {
                        ForEach(Pillar.allCases) { pillar in
                            VStack(spacing: Spacing.xSmall) {
                                Image(symbol: pillar.icon)
                                    .foregroundStyle(pillar.strong)
                                    .frame(width: Size.iconCircle, height: Size.iconCircle)
                                    .background(pillar.tint, in: .circle)
                                Text(pillar.title)
                                    .font(.haraka.caption)
                                    .foregroundStyle(.textPrimary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }

                section("Typography") {
                    ForEach(fonts, id: \.name) { item in
                        Text(verbatim: "\(item.name) — Move together")
                            .font(item.font)
                            .foregroundStyle(.textPrimary)
                    }
                }
            }
            .padding(.horizontal, Spacing.screenMargin)
        }
        .background(.appBackground)
    }

    private func swatch(_ color: Color) -> some View {
        RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
            .fill(color)
            .frame(height: Size.iconCircle)
            .overlay {
                RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                    .strokeBorder(.border)
            }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text(verbatim: title)
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)
            content()
        }
        .padding(Spacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(.border)
        }
    }
}

#Preview("Design tokens") {
    TokenSheet()
}

#Preview("Design tokens — Dark") {
    TokenSheet()
        .preferredColorScheme(.dark)
}

#Preview("Design tokens — RTL") {
    TokenSheet()
        .environment(\.layoutDirection, .rightToLeft)
}
#endif
