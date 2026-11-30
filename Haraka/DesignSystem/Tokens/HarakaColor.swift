import SwiftUI

// HARAKA colours.
//
// Colours come from two places, both exposed by Xcode's generated asset symbols:
// - Resources/Assets.xcassets/Colors: the Design Document palette, e.g. `.igniteStrong`, `.mintTint`.
// - Resources/Assets.xcassets/Semantic: colours that are defined by their job rather than their hue:
//   `.appBackground` (Cloud), `.surface` (white), `.border` (Mist), `.textPrimary` (Ink),
//   `.textSecondary` (Slate) and `.primaryAction` (Ignite Strong).
// The aliases below give the remaining palette colours a meaning.
// Prefer semantic names in feature code: Ignite = act, Mint = done, Coral = alert, Amber = reward.
// Never hard-code hex values or system colours for brand elements.
//
// Dark mode. Every colour that touches text or backgrounds has a Dark appearance in the asset
// catalog, generated in OKLCH with the same hue as its light colour (like the light palette):
// - Semantic neutrals become a dark, slightly indigo-tinted scheme.
// - Tints become deep (OKLCH L 0.29) and Strongs become light (L 0.80), so "Strong on Tint" and
//   "Strong on Surface" stay readable (≥ 7:1). Base colours do not change.
// - Because Strong gets lighter in dark mode, never put white text on a Strong fill. Filled
//   buttons use `.primaryAction`, which stays Ignite Strong in both modes (white text ≈ 4.9:1).
// `ColorContrastTests` checks these pairings in both modes.
//
// Declared on `ShapeStyle where Self == Color` so they work both as `Color.textLink`
// and as implicit members, e.g. `.foregroundStyle(.textLink)`.
extension ShapeStyle where Self == Color {

    // MARK: Actions

    /// Text links such as "See all". (Not named `link`: that clashes with SwiftUI's `.link` style.)
    static var textLink: Color { .igniteStrong }

    /// The selected tab's icon and label, drawn on an Ignite Tint highlight.
    /// (Not named `selection`: that clashes with SwiftUI's `.selection` style.)
    static var selectedItem: Color { .igniteStrong }

    // MARK: Text

    /// Text and icons placed on `.primaryAction` fills. White in both modes.
    static var textOnAction: Color { .white }

    // MARK: Status

    /// Success / done: completed sets, toggles, workout timer.
    static var success: Color { .mintStrong }

    /// Alerts: LIVE, heat warnings, delete, SOS, sign out.
    static var alert: Color { .coralStrong }

    /// Rewards: badges, XP, streaks, records, level bar (small areas only).
    static var reward: Color { .amberStrong }

    /// Haraka AI, chat and avatars.
    static var ai: Color { .indigoStrong }
}

// `@MainActor` because the generated asset colour symbols are main-actor isolated
// (project default isolation), while `LinearGradient` itself is not.
@MainActor
extension LinearGradient {

    /// Energy gradient (Amber → Ignite → Coral), matching the logo mark in light mode
    /// (#DA950B → #C34901 at 60% → #C64046). In dark mode the Strong stops are lighter.
    static var energy: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .amberBase, location: 0),
                .init(color: .igniteStrong, location: 0.6),
                .init(color: .coralStrong, location: 1),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// Calm gradient (Mint → Lagoon → Indigo) for recovery and AI moments.
    /// Shades are not specified in the Design Document — VERIFY against Figma.
    static var calm: LinearGradient {
        LinearGradient(
            colors: [.mintBase, .lagoonBase, .indigoBase],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
