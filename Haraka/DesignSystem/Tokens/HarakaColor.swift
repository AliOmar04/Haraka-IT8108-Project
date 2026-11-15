import SwiftUI

// Semantic colour aliases for HARAKA.
//
// Raw palette colours live in Resources/Assets.xcassets/Colors and are exposed by
// Xcode's generated asset symbols (e.g. `Color.igniteStrong`, `Color.mintTint`).
// Prefer these semantic names in feature code so a colour's meaning stays consistent:
// Ignite = act, Mint = done, Coral = alert, Amber = reward.
// Never hard-code hex values or system colours for brand elements.
//
// Declared on `ShapeStyle where Self == Color` so they work both as `Color.textPrimary`
// and as implicit members, e.g. `.foregroundStyle(.textPrimary)`.
extension ShapeStyle where Self == Color {

    // MARK: Actions

    /// Filled primary buttons, the Quick Log `+`, selected tab.
    /// Ignite Strong keeps white text at ≈ 4.9:1 contrast (WCAG AA).
    static var primaryAction: Color { .igniteStrong }

    /// Text links such as "See all". (Not named `link`: that clashes with SwiftUI's `.link` style.)
    static var textLink: Color { .igniteStrong }

    // MARK: Text

    /// Primary text and dark (emphasised) pill buttons.
    static var textPrimary: Color { .ink }

    /// Secondary text, subtitles and unselected tab items.
    static var textSecondary: Color { .slate }

    /// Text and icons placed on filled brand colours.
    static var textOnAction: Color { .white }

    // MARK: Surfaces

    /// Screen background behind cards.
    static var appBackground: Color { .cloud }

    /// Card surfaces.
    // TODO: Move to a colour set when dark mode is added.
    static var surface: Color { .white }

    /// Card borders, dividers, neutral pill fill and progress-bar tracks.
    static var border: Color { .mist }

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

    /// Energy gradient (Amber → Ignite → Coral), matching the logo mark
    /// (#DA950B → #C34901 at 60% → #C64046).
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
