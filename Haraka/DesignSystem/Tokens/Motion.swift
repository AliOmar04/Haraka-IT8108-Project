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
