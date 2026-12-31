import Charts
import SwiftUI

/// Mood over the last 30 days and the weight log with its chart. Opened from Screen 6.1.
struct WellbeingHistoryView: View {
    @Environment(HabitStore.self) private var store

    @State private var didFail = false

    var body: some View {
        ScrollView {
            AdaptiveColumns {
                MoodHistoryCard()
            } trailing: {
                WeightHistoryCard()
                weightList
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .clearsFloatingTabBar()
        .background(.appBackground)
        .navigationTitle("Mood & Weight")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Couldn't save", isPresented: $didFail) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check your internet connection and try again.")
        }
    }

    @ViewBuilder
    private var weightList: some View {
        ForEach(store.weights.reversed()) { entry in
            HarakaCard(padding: Spacing.cardGap) {
                HStack {
                    Text(entry.date, format: .dateTime.day().month().year())
                        .foregroundStyle(.textSecondary)
                    Spacer()
                    Text(verbatim: HabitFormat.kilograms(entry.kilograms))
                        .fontWeight(.semibold)
                        .foregroundStyle(.textPrimary)
                    Button {
                        Task { do { try await store.delete(entry) } catch { didFail = true } }
                    } label: {
                        Image(symbol: .delete)
                            .foregroundStyle(.textSecondary)
                            .frame(minWidth: Size.minTouchTarget, minHeight: Size.minTouchTarget)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Delete the weight of \(entry.date.formatted(.dateTime.day().month()))")
                }
                .font(.haraka.subheadline)
            }
        }
    }
}

/// The mood check-ins of the last 30 days. Also on Habits on iPad.
struct MoodHistoryCard: View {
    @Environment(WellnessStore.self) private var wellness

    private var moods: [(date: Date, mood: Mood)] {
        wellness.days.compactMap { day in day.mood.map { (day.date, $0) } }
    }

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                Text("Mood, last 30 days")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if moods.isEmpty {
                    Text("Check in on Habits and your moods show up here.")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                } else {
                    Chart(moods, id: \.date) { entry in
                        PointMark(x: .value("Day", entry.date, unit: .day), y: .value("Mood", entry.mood.rawValue))
                            .foregroundStyle(Color.lagoonStrong)
                            .accessibilityLabel(entry.date.formatted(.dateTime.day().month()))
                            .accessibilityValue(Text(entry.mood.title))
                    }
                    .chartYScale(domain: 0.5...5.5)
                    .chartYAxis {
                        AxisMarks(values: Mood.allCases.map(\.rawValue)) { value in
                            AxisGridLine()
                            AxisValueLabel {
                                if let mood = value.as(Int.self).flatMap(Mood.init) { Text(mood.title) }
                            }
                        }
                    }
                    .chartXAxis { weekLabels }
                    .chartHeight(180)
                    .accessibilityIdentifier("wellbeing.moodChart")
                }
            }
        }
    }

    private var weekLabels: some AxisContent {
        AxisMarks(values: .stride(by: .day, count: 7)) { _ in
            AxisValueLabel(format: .dateTime.day().month(.abbreviated))
        }
    }
}

/// The weight chart with its Log weight button. Also on Habits on iPad.
struct WeightHistoryCard: View {
    @Environment(HabitStore.self) private var store
    @State private var isLoggingWeight = false

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                // Stacks at accessibility sizes so the Log weight button isn't cut off.
                AccessibleRow {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Weight")
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        if let first = store.weights.first, let last = store.weights.last, first != last {
                            Text("\(HabitFormat.kilograms(last.kilograms)) now · \(HabitFormat.kilograms(first.kilograms)) at the start")
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                                .accessibilityIdentifier("wellbeing.weightSummary")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    PillButton("Log weight", style: .emphasized) { isLoggingWeight = true }
                        .accessibilityIdentifier("wellbeing.logWeight")
                }
                if store.weights.isEmpty {
                    Text("Weigh yourself once a week, at the same time of day, to see how it changes.")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                } else {
                    Chart(store.weights) { entry in
                        LineMark(x: .value("Day", entry.date), y: .value("Weight", entry.kilograms))
                            .foregroundStyle(Color.igniteStrong)
                        PointMark(x: .value("Day", entry.date), y: .value("Weight", entry.kilograms))
                            .foregroundStyle(Color.igniteStrong)
                            .accessibilityLabel(entry.date.formatted(.dateTime.day().month()))
                            .accessibilityValue(HabitFormat.kilograms(entry.kilograms))
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartHeight(180)
                    .accessibilityIdentifier("wellbeing.weightChart")
                }
            }
        }
        .sheet(isPresented: $isLoggingWeight) {
            LogWeightSheet()
        }
    }
}

/// Today's weight, typed. Checked before it is saved.
private struct LogWeightSheet: View {
    @Environment(HabitStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var kilograms: Double?
    @State private var errorMessage: LocalizedStringKey?

    /// The last weight, as a hint in the empty field.
    private var hint: String {
        (store.weights.last?.kilograms ?? 70).formatted(.number.precision(.fractionLength(0...1)))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Kilograms") {
                        TextField("Kilograms", value: $kilograms, format: .number.precision(.fractionLength(0...1)), prompt: Text(verbatim: hint))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("weight.field")
                    }
                } footer: {
                    if let errorMessage {
                        Text(errorMessage)
                            .foregroundStyle(.alert)
                            .accessibilityIdentifier("weight.error")
                    } else {
                        Text("Saved for today. Logging again today replaces it.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(.appBackground)
            .navigationTitle("Log Weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).accessibilityIdentifier("weight.save")
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        guard let kilograms, WeightEntry.allowedRange.contains(kilograms) else {
            errorMessage = "Enter a weight between 25 and 350 kg."
            return
        }
        Task {
            do {
                try await store.logWeight(kilograms)
                dismiss()
            } catch {
                errorMessage = "Couldn't save. Check your internet connection and try again."
            }
        }
    }
}

#Preview {
    NavigationStack { WellbeingHistoryView() }.habitPreviewStores()
}
