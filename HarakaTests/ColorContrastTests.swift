import Testing
import UIKit
@testable import Haraka

/// Checks the colour pairings the design system relies on, in light and dark mode, using the
/// WCAG 2 contrast formula. If someone changes a colour in the asset catalog and makes text hard
/// to read in either mode, these tests fail.
@MainActor
struct ColorContrastTests {

    /// WCAG AA minimum for normal-size text.
    private static let textMinimum = 4.5
    /// WCAG AA minimum for icons, UI parts and large text.
    private static let nonTextMinimum = 3.0

    // MARK: - Text

    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func textIsReadable(_ style: UIUserInterfaceStyle) {
        let pairs: [(name: String, text: ColorResource, background: ColorResource)] = [
            ("Text Primary on Background", .textPrimary, .appBackground),
            ("Text Primary on Surface", .textPrimary, .surface),
            ("Text Secondary on Background", .textSecondary, .appBackground),
            ("Text Secondary on Surface", .textSecondary, .surface),
            ("Neutral pill: Text Primary on Border", .textPrimary, .border),
            ("Emphasized pill: Surface on Text Primary", .surface, .textPrimary),
        ]

        for pair in pairs {
            let ratio = contrast(pair.text, pair.background, style)
            #expect(ratio >= Self.textMinimum, "\(pair.name) is \(ratio):1 in \(style.name) mode")
        }
    }

    /// The moderation buttons on Review Report (`ReportActionStyle`): every label must stay
    /// readable as text on its fill.
    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func reportActionLabelsAreReadable(_ style: UIUserInterfaceStyle) {
        let pairs: [(name: String, text: ColorResource, background: ColorResource)] = [
            ("Remove: Text Primary on Coral Tint", .textPrimary, .coralTint),
            ("Dismiss and More: Text Primary on Border", .textPrimary, .border),
            ("Done: Text Primary on Mint Tint", .textPrimary, .mintTint),
        ]

        for pair in pairs {
            let ratio = contrast(pair.text, pair.background, style)
            #expect(ratio >= Self.textMinimum, "\(pair.name) is \(ratio):1 in \(style.name) mode")
        }
    }

    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func whiteTextIsReadableOnPrimaryAction(_ style: UIUserInterfaceStyle) {
        let ratio = contrast(UIColor.white, resolve(.primaryAction, style))
        #expect(ratio >= Self.textMinimum, "White on Primary Action is \(ratio):1 in \(style.name) mode")
    }

    // MARK: - Palette

    /// Icons, pillar rings and labels use a family's Strong colour on its Tint (e.g. the
    /// selected tab, pillar icon circles), so that pair must stay distinguishable.
    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func strongIsVisibleOnTint(_ style: UIUserInterfaceStyle) {
        let families: [(name: String, tint: ColorResource, strong: ColorResource)] = [
            ("Ignite", .igniteTint, .igniteStrong),
            ("Amber", .amberTint, .amberStrong),
            ("Coral", .coralTint, .coralStrong),
            ("Mint", .mintTint, .mintStrong),
            ("Lagoon", .lagoonTint, .lagoonStrong),
            ("Indigo", .indigoTint, .indigoStrong),
        ]

        for family in families {
            let ratio = contrast(family.strong, family.tint, style)
            #expect(ratio >= Self.nonTextMinimum, "\(family.name) Strong on Tint is \(ratio):1 in \(style.name) mode")
        }
    }

    // MARK: - Light mode matches the Design Document

    /// In light mode every semantic colour must be exactly the Design Document colour it stands for.
    @Test func lightModeMatchesDesignDocument() {
        let pairs: [(semantic: ColorResource, palette: ColorResource, name: String)] = [
            (.appBackground, .cloud, "Background = Cloud"),
            (.border, .mist, "Border = Mist"),
            (.textPrimary, .ink, "Text Primary = Ink"),
            (.textSecondary, .slate, "Text Secondary = Slate"),
            (.primaryAction, .igniteStrong, "Primary Action = Ignite Strong"),
        ]

        for pair in pairs {
            #expect(
                sameColor(resolve(pair.semantic, .light), resolve(pair.palette, .light)),
                "\(pair.name) in light mode"
            )
        }
        #expect(sameColor(resolve(.surface, .light), .white), "Surface = white in light mode")
    }

    // MARK: - Dark mode

    @Test func neutralsChangeInDarkMode() {
        let semantics: [(name: String, color: ColorResource)] = [
            ("Background", .appBackground), ("Surface", .surface), ("Border", .border),
            ("Text Primary", .textPrimary), ("Text Secondary", .textSecondary),
        ]

        for semantic in semantics {
            #expect(
                !sameColor(resolve(semantic.color, .light), resolve(semantic.color, .dark)),
                "\(semantic.name) has no dark appearance"
            )
        }
    }

    /// Filled buttons keep the same orange in both modes, so white text on them stays readable.
    @Test func primaryActionIsTheSameInBothModes() {
        #expect(sameColor(resolve(.primaryAction, .light), resolve(.primaryAction, .dark)))
    }

    // MARK: - Helpers

    private func resolve(_ resource: ColorResource, _ style: UIUserInterfaceStyle) -> UIColor {
        UIColor(resource: resource).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
    }

    private func contrast(_ a: ColorResource, _ b: ColorResource, _ style: UIUserInterfaceStyle) -> Double {
        contrast(resolve(a, style), resolve(b, style))
    }

    /// WCAG 2 contrast ratio: (lighter + 0.05) / (darker + 0.05), from 1:1 to 21:1.
    /// Rounded to two decimals so failure messages are easy to read.
    private func contrast(_ a: UIColor, _ b: UIColor) -> Double {
        let (lighter, darker) = (max(luminance(a), luminance(b)), min(luminance(a), luminance(b)))
        return ((lighter + 0.05) / (darker + 0.05) * 100).rounded() / 100
    }

    /// WCAG relative luminance of an sRGB colour.
    private func luminance(_ color: UIColor) -> Double {
        let (r, g, b) = components(color)
        func linear(_ c: Double) -> Double {
            c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    /// Two colours are the same if every channel matches to within one 8-bit step.
    private func sameColor(_ a: UIColor, _ b: UIColor) -> Bool {
        let (ar, ag, ab) = components(a)
        let (br, bg, bb) = components(b)
        let step = 1.0 / 255
        return abs(ar - br) < step && abs(ag - bg) < step && abs(ab - bb) < step
    }

    private func components(_ color: UIColor) -> (Double, Double, Double) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &alpha)
        return (Double(r), Double(g), Double(b))
    }
}

private extension UIUserInterfaceStyle {
    var name: String { self == .dark ? "dark" : "light" }
}
