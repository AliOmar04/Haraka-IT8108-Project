import SwiftUI

// Building blocks for the report queue and Review Report (Screen 15.2).

/// A small rounded label such as "AI risk: High" or "Reported by 5 users".
struct ReportPill: View {
    enum Style {
        /// Reversed text on the strongest fill, for the highest risk.
        case dark
        /// A warm tint, for medium risk.
        case caution
        /// The neutral grey used for plain facts.
        case neutral
    }

    let text: Text
    var style: Style = .neutral

    var body: some View {
        text
            .font(.haraka.pill)
            .foregroundStyle(foreground)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(background, in: .capsule)
    }

    private var foreground: Color {
        switch style {
        // `.appBackground` is the reverse of `.textPrimary`, so the dark pill stays readable in both modes.
        case .dark: .appBackground
        case .caution: .amberStrong
        case .neutral: .textPrimary
        }
    }

    // Only adaptive colours here: `.ink` and `.mist` have no dark appearance, which made the
    // neutral pill (light grey with light text) unreadable in dark mode.
    private var background: Color {
        switch style {
        case .dark: .textPrimary
        case .caution: .amberTint
        case .neutral: .border
        }
    }
}

extension AIRiskLevel {
    /// "AI risk: High".
    var pillText: Text {
        switch self {
        case .low: Text("AI risk: Low")
        case .medium: Text("AI risk: Medium")
        case .high: Text("AI risk: High")
        }
    }

    var pillStyle: ReportPill.Style {
        switch self {
        case .low: .neutral
        case .medium: .caution
        case .high: .dark
        }
    }

    /// "High risk" for VoiceOver and filters.
    var spokenName: LocalizedStringKey {
        switch self {
        case .low: "low risk"
        case .medium: "medium risk"
        case .high: "high risk"
        }
    }
}

extension ModerationReport {
    var kindTitle: LocalizedStringKey {
        contentKind == .post ? "Post" : "Message"
    }

    var reportersText: Text {
        reporterCount == 1 ? Text("Reported by 1 user") : Text("Reported by \(reporterCount) users")
    }
}

/// The moderation actions on Review Report. They share one shape, height and type, and differ
/// only in colour, which shows how serious the action is. No outlines and no strong fills, so a
/// moderator who reviews many reports a day sees a calm row they can read at a glance.
///
/// - A regular action sits on the neutral fill used for secondary buttons.
/// - The main action for the report (`isProminent`) gets a soft tint of its hue instead, with a
///   primary-text label; put its icon in `hue(of:)`.
/// - A saved action turns mint, the app's "done" colour.
///
/// Every label/fill pair here passes WCAG AA for text in light and dark mode (`ColorContrastTests`).
/// Strong colours on their own Tint don't in light mode, so tinted buttons keep primary-text labels.
struct ReportActionStyle: ButtonStyle {
    enum Tone {
        /// Changes nothing for the author (Dismiss, More).
        case neutral
        /// Takes something away: the content or the account (Remove).
        case severe
    }

    let tone: Tone
    /// The main action for this report: a soft tint of its hue behind it.
    var isProminent = false
    /// The action was saved.
    var isSuccess = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.haraka.button)
            .foregroundStyle(.textPrimary)
            // Room above and below when large text makes the label taller than the button. Inside
            // the frame, so at normal sizes every button is exactly the standard height.
            .padding(.vertical, Spacing.small)
            .frame(maxWidth: .infinity, minHeight: Size.primaryButtonHeight)
            // Narrow, so the round More button still has room for its icon.
            .padding(.horizontal, Spacing.small)
            .background(fill, in: .capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
            // A finished button never looks disabled, even though the screen is locked by then.
            .opacity(isEnabled || isSuccess ? 1 : 0.4)
            .contentShape(.capsule)
            .harakaPressFeedback(isPressed: configuration.isPressed)
    }

    /// The hue that stands for the action's severity, for its icon.
    static func hue(of tone: Tone) -> Color {
        switch tone {
        case .neutral: .textPrimary
        case .severe: .coralStrong
        }
    }

    private var fill: Color {
        if isSuccess { return .mintTint }
        guard isProminent else { return .border }
        switch tone {
        case .neutral: return .border
        case .severe: return .coralTint
        }
    }
}
