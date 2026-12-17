import SwiftUI

// HARAKA motion tokens. Every animation added in the design refresh uses these, so the whole
// app moves in one consistent way. Motion is short and soft on purpose: the more often a
// control is used, the less it should animate (a like is quick, a first-time success is slower).
// Every animation goes through `harakaAnimation`, which switches itself off when the person has
// turned on Reduce Motion in iOS Settings.

enum Motion {
    /// Small, frequent changes: a toggle, a like, a number.
    static let quick: Animation = .snappy(duration: 0.25)
    /// Normal changes: a row appearing or leaving, a card expanding.
    static let standard: Animation = .smooth(duration: 0.35)
    /// Rare, happy moments: a success tick, a new record.
    static let celebrate: Animation = .spring(duration: 0.5, bounce: 0.3)
}

private struct HarakaAnimation<Value: Equatable>: ViewModifier {
    let animation: Animation
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

extension View {
    /// Like `.animation(_:value:)`, but does nothing when Reduce Motion is on.
    func harakaAnimation<Value: Equatable>(_ animation: Animation = Motion.standard, value: Value) -> some View {
        modifier(HarakaAnimation(animation: animation, value: value))
    }
}

// MARK: Press feedback

/// Makes a pressed control shrink a little and spring back, with a light tap you can feel
/// (a haptic). The shrink is skipped when Reduce Motion is on; the haptic follows the iOS
/// "System Haptics" setting by itself.
private struct HarakaPressFeedback: ViewModifier {
    let isPressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPressed && !reduceMotion ? 0.94 : 1)
            .animation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.45), value: isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: isPressed) { _, pressed in pressed }
    }
}

extension View {
    /// Shrink-and-spring plus a light tap while `isPressed` is true. Use inside a `ButtonStyle`.
    func harakaPressFeedback(isPressed: Bool) -> some View {
        modifier(HarakaPressFeedback(isPressed: isPressed))
    }
}

/// A plain button look (no extra styling) that still gives press feedback, for tiles and cards
/// that are buttons.
struct HarakaPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.harakaPressFeedback(isPressed: configuration.isPressed)
    }
}

// MARK: Success pulse

/// A quick, springy swell that plays once when `trigger` becomes true (a button saying "Done").
/// Skipped when Reduce Motion is on.
private struct SuccessPulse: ViewModifier {
    let trigger: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.keyframeAnimator(initialValue: 1.0, trigger: trigger) { view, scale in
                view.scaleEffect(scale)
            } keyframes: { _ in
                SpringKeyframe(trigger ? 1.05 : 1.0, duration: 0.18, spring: .snappy)
                SpringKeyframe(1.0, duration: 0.35, spring: .bouncy)
            }
        }
    }
}

extension View {
    /// Swells once, with a spring, when `trigger` changes. Use on a button that just succeeded.
    func harakaSuccessPulse(trigger: Bool) -> some View {
        modifier(SuccessPulse(trigger: trigger))
    }
}
