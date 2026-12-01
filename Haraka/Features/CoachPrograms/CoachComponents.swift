import SwiftUI

// Small pieces shared by the coach's screens (13.2 Program Builder and 13.3 Client Workout Review).

/// A chip that can be selected, e.g. "Week 1" or a feedback cue such as "Knees out".
/// Selected: Ignite Tint fill, Ignite Strong border and text (as in the mockups). The tap area is
/// at least 44 pt tall.
struct SelectableChip: View {
    private let title: Text
    private let isSelected: Bool
    private let action: () -> Void

    init(_ title: Text, isSelected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.isSelected = isSelected
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            title
                .font(isSelected ? .haraka.pill : .haraka.subheadline)
                .foregroundStyle(isSelected ? Color.primaryAction : Color.textPrimary)
                .lineLimit(1)
                .padding(.horizontal, Spacing.cardPadding)
                .frame(minHeight: Size.pillHeight + Spacing.xSmall)
                .background(isSelected ? Color.igniteTint : Color.surface, in: .capsule)
                .overlay {
                    Capsule().strokeBorder(isSelected ? Color.primaryAction : Color.border, lineWidth: isSelected ? 1.5 : 1)
                }
                .frame(minHeight: Size.minTouchTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Full-width outlined capsule, for "+ Add exercise" (outlined in the mockup, so it reads as a
/// lighter action than the filled "Assign to Clients").
struct OutlineButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.haraka.button)
            .foregroundStyle(.textPrimary)
            .frame(maxWidth: .infinity, minHeight: Size.primaryButtonHeight)
            .padding(.horizontal, Spacing.cardPadding)
            .overlay {
                Capsule().strokeBorder(.textPrimary, lineWidth: 1.5)
            }
            .opacity(configuration.isPressed ? 0.6 : 1)
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(.capsule)
    }
}

/// A short label caption such as "Program name" above a field (Slate, subheadline).
struct FieldLabel: View {
    private let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.haraka.subheadline.weight(.semibold))
            .foregroundStyle(.textSecondary)
    }
}

extension ProgramExercise {
    /// "3 × 10 · rest 60 s", "3 × 10 each side" or "3 × 30 s", as on the Program Builder mockup.
    var prescription: String {
        var text = isTimed
            ? String(localized: "\(sets) × \(target) s", comment: "Sets × seconds per set, e.g. 3 × 30 s")
            : String(localized: "\(sets) × \(target)", comment: "Sets × reps, e.g. 3 × 10")
        if !note.isEmpty {
            text += " \(note)"
        }
        if restSeconds > 0 {
            text += String(localized: " · rest \(restSeconds) s", comment: "Rest between sets, appended to the sets × reps")
        }
        return text
    }
}

extension CoachProgram {
    /// "Beginner · 4 weeks · 2 days a week".
    var summary: Text {
        Text("\(level.title) · ^[\(weeks.count) weeks](inflect: true) · ^[\(daysPerWeek) days](inflect: true) a week")
    }
}
