import CoreGraphics

// HARAKA spacing and size tokens (points).
//
// Only `screenMargin` and `minTouchTarget` are confirmed by the Design Document;
// the rest are estimates from the mockups — VERIFY against Figma and adjust here only.

enum Spacing {
    /// Leading/trailing margin for all screen content. Confirmed.
    static let screenMargin: CGFloat = 16

    /// Vertical gap between cards and sections.
    static let cardGap: CGFloat = 12

    /// Gap between tiles in a row.
    static let tileGap: CGFloat = 12

    /// Padding inside cards.
    static let cardPadding: CGFloat = 16

    /// Small gaps, e.g. between an icon and its label or a title and its subtitle.
    static let xSmall: CGFloat = 4
    static let small: CGFloat = 8
}

enum Size {
    /// Minimum hit area for any tappable element. Confirmed (44 × 44).
    static let minTouchTarget: CGFloat = 44

    /// Minimum height of the full-width primary button. The mockups measure ≈ 37 pt;
    /// raised to stay comfortably above the 44 pt touch target — VERIFY in Figma.
    static let primaryButtonHeight: CGFloat = 48

    /// Visual height of a pill button (hit area is expanded to `minTouchTarget`).
    static let pillHeight: CGFloat = 32

    /// Avatar and icon circles.
    static let iconCircle: CGFloat = 40

    /// Minimum height of a stat tile.
    static let statTileHeight: CGFloat = 80

    /// Height of the floating tab bar pill. Same as the iOS 26 system tab bar.
    static let tabBarHeight: CGFloat = 62

    /// Gap between the bottom of the tab bar and the bottom of the screen on devices with a
    /// home indicator. Same as the iOS 26 system tab bar, which sits partly inside the
    /// home-indicator area instead of above it.
    static let tabBarBottomGap: CGFloat = 21

    /// Widest the bottom bar (tab bar + `+`) may grow, so on iPad it stays phone-sized and
    /// centred. Not specified in the Design Document (the mockups are iPhone only).
    static let tabBarMaxWidth: CGFloat = 560

    /// Widest a screen's content column may grow, so lines stay readable on iPad.
    /// Not specified in the Design Document (the mockups are iPhone only).
    static let readableContentWidth: CGFloat = 720

    /// Font size of the big Active Workout timer (Screen 4.2), scaled with Dynamic Type.
    static let workoutTimerFont: CGFloat = 64

    /// Diameter of the Member Quick Log `+` button beside the tab bar. The same as the bar's
    /// height, so the two line up like the system tab bar and its separate search button.
    static let quickLogButton: CGFloat = tabBarHeight
}
