import SwiftUI

// HARAKA typography tokens.
//
// All styles are built on system text styles so they scale with Dynamic Type.
// Sizes/weights are provisional estimates from the mockups — VERIFY against Figma and
// adjust here only. Use 2–3 styles per screen.
//
// Usage: `.font(.haraka.headline)`
extension Font {
    static let haraka = HarakaFont()
}

struct HarakaFont: Sendable {
    /// Screen titles ("Clients", "Train"). 34 pt bold.
    let largeTitle: Font = .largeTitle.bold()

    /// Section headers ("Needs attention", "Quick start"). 22 pt bold.
    let title: Font = .title2.bold()

    /// Big numbers in stat tiles. 28 pt bold.
    let statValue: Font = .title.bold()

    /// Card and row titles. 17 pt semibold.
    let headline: Font = .headline

    /// Body text and subtitles under large titles. 17 pt regular.
    let body: Font = .body

    /// Row subtitles and stat labels. 15 pt regular.
    let subheadline: Font = .subheadline

    /// Primary button labels. 17 pt semibold.
    let button: Font = .headline

    /// Pill button labels. 15 pt semibold.
    let pill: Font = .subheadline.weight(.semibold)

    /// Small labels and metadata. 12 pt medium.
    let caption: Font = .caption.weight(.medium)

    /// Tab bar labels, the same size as the iOS 26 system tab bar. 11 pt semibold.
    let tabLabel: Font = .caption2.weight(.semibold)
}
