import CoreGraphics

// HARAKA corner radius tokens (points). Use with `RoundedRectangle(cornerRadius:style: .continuous)`.
// Pills and circles use `Capsule()` / `Circle()` instead of a radius.
// Values are estimates from the mockups — VERIFY against Figma and adjust here only.

enum Radius {
    /// Cards and grouped lists.
    static let card: CGFloat = 16

    /// Primary button.
    static let button: CGFloat = 14

    /// Smaller inner elements such as tiles inside a card.
    static let small: CGFloat = 10
}
