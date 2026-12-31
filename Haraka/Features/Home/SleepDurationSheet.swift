import SwiftUI

/// Asks how long the member slept, with a wheel from 0 to 24 hours in half-hour steps.
/// Opened by Quick Log's Sleep tile (Screen 3.3).
struct SleepDurationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var minutes: Int
    @State private var isConfirmed = false

    private let onLog: (Int) -> Void

    /// - Parameters:
    ///   - startingAt: The minutes the wheel opens on, moved to the closest half hour.
    ///   - onLog: Called with the chosen minutes once the sheet has closed. Cancel doesn't call it.
    init(startingAt minutes: Int, onLog: @escaping (Int) -> Void) {
        _minutes = State(initialValue: SleepDuration.closest(to: minutes))
        self.onLog = onLog
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.cardGap) {
                Text("How long did you sleep last night?")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .multilineTextAlignment(.center)

                // Not inside a ScrollView or Form, so nothing competes with the wheel for a swipe.
                Picker("Sleep duration", selection: $minutes) {
                    ForEach(SleepDuration.options, id: \.self) { option in
                        Text(verbatim: SleepDuration.label(option)).tag(option)
                    }
                }
                .pickerStyle(.wheel)
                .labelsHidden()
                .accessibilityIdentifier("sleep.wheel")
            }
            .screenMargins()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.appBackground)
            .navigationTitle("Log Sleep")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        isConfirmed = true
                        dismiss()
                    }
                    .accessibilityIdentifier("sleep.save")
                }
            }
        }
        // Full height at accessibility text sizes, where half a screen cuts the question off.
        .presentationDetents([dynamicTypeSize.isAccessibilitySize ? .large : .medium])
        // Logged after closing, so Quick Log's toast or error alert isn't hidden behind this sheet.
        .onDisappear {
            if isConfirmed { onLog(minutes) }
        }
    }
}

/// The durations on the sleep wheel, in minutes like `WellnessDay.sleepMinutes`.
enum SleepDuration {
    static let step = 30
    static let options = Array(stride(from: 0, through: 24 * 60, by: step))

    /// The option closest to a number of minutes: 400 (6 h 40 m) becomes 390.
    static func closest(to minutes: Int) -> Int {
        let rounded = Int((Double(minutes) / Double(step)).rounded()) * step
        return min(max(rounded, 0), 24 * 60)
    }

    /// "7.5 hours", "1 hour".
    static func label(_ minutes: Int) -> String {
        Measurement(value: Double(minutes) / 60, unit: UnitDuration.hours).formatted(
            .measurement(width: .wide, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0...1)))
        )
    }
}

#Preview {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            SleepDurationSheet(startingAt: 450) { _ in }
        }
}
