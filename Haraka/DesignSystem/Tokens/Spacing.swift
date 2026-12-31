import CoreGraphics

// HARAKA spacing and size tokens (points).
//
// Only `screenMargin` and `minTouchTarget` are confirmed by the Design Document;
// the rest are estimates from the mockups — VERIFY against Figma and adjust here only.

enum Spacing {
    /// Leading/trailing margin for all screen content. Confirmed.
    static let screenMargin: CGFloat = 16

    /// Screen margin in regular width (iPad), where the large title sits 20 pt from the edge.
    /// Not in the Design Document (the mockups are iPhone only).
    static let screenMarginRegular: CGFloat = 20

    /// Gap between the two columns of `AdaptiveColumns` on iPad.
    static let columnGap: CGFloat = 24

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
    static let calorieRing: CGFloat = 88
    static let calorieRingStroke: CGFloat = 7

    /// Height of the weekly calorie chart in the Advisor Hub.
    static let advisorChartHeight: CGFloat = 150

    /// Height of the daily active users chart on the Admin Overview (Feature 15).
    static let adminChartHeight: CGFloat = 150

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

    /// Widest a full-width control may grow (a segmented control, or bottom buttons such as
    /// Pause + Next Exercise and Save Workout), so it stays a comfortable size on iPad
    /// instead of stretching across the screen.
    static let controlMaxWidth: CGFloat = 560

    /// Widest a single column of cards or a form may grow on iPad, so a row's label and its value
    /// stay close together. Used by `readableColumn()`.
    static let readableMaxWidth: CGFloat = 640

    /// How much taller charts are on iPad than on iPhone. Used by `chartHeight(_:)`.
    static let chartScaleRegular: CGFloat = 1.75

    /// Font size of the big Active Workout timer (Screen 4.2), scaled with Dynamic Type.
    static let workoutTimerFont: CGFloat = 64

    /// Diameter of the Member Quick Log `+` button beside the tab bar. The same as the bar's
    /// height, so the two line up like the system tab bar and its separate search button.
    static let quickLogButton: CGFloat = tabBarHeight
}
