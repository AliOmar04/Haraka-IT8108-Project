import SwiftUI

// Building blocks for the report queue and Review Report (Screen 15.2).

/// A small rounded label such as "AI risk: High" or "Reported by 5 users".
struct ReportPill: View {
    enum Style {
        /// White text on the darkest colour, for the highest risk.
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
        case .dark: .white
        case .caution: .amberStrong
        case .neutral: .textPrimary
        }
    }

    private var background: Color {
        switch style {
        case .dark: .ink
        case .caution: .amberTint
        case .neutral: .mist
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

/// The destructive action's button: a capsule outlined in the alert colour.
struct DestructiveOutlineStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.haraka.button)
            .foregroundStyle(.alert)
            .frame(maxWidth: .infinity, minHeight: Size.primaryButtonHeight)
            .padding(.horizontal, Spacing.cardPadding)
            .background(Color.coralTint.opacity(0.5), in: .capsule)
            .overlay {
                Capsule().strokeBorder(.alert, lineWidth: 1.5)
            }
            .opacity(configuration.isPressed ? 0.6 : 1)
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(.capsule)
    }
}
