import Charts
import SwiftUI

/// One goal: its streaks and last eight weeks, with Edit, Pause and Delete. Opened from a habit's
/// row on Screen 6.1.
struct HabitDetailView: View {
    @Environment(HabitStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let habitID: Habit.ID

    @State private var isEditing = false
    @State private var isConfirmingDelete = false
    @State private var didFail = false

    private struct Week: Identifiable {
        let start: Date
        let done: Int
        let due: Int
        var id: Date { start }
    }

    var body: some View {
        ScrollView {
            if let habit = store.habit(id: habitID) {
                AdaptiveColumns {
                    header(habit)
                    stats(habit)
                } trailing: {
                    chartCard(habit)
                    actions(habit)
                }
                .screenMargins()
                .padding(.vertical, Spacing.small)
            }
        }
        .clearsFloatingTabBar()
        .background(.appBackground)
        .navigationTitle("Goal")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { isEditing = true }
                    .accessibilityIdentifier("habit.edit")
            }
        }
        .sheet(isPresented: $isEditing) {
            if let habit = store.habit(id: habitID) { NewGoalSheet(editing: habit) }
        }
        .alert("Couldn't save", isPresented: $didFail) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check your internet connection and try again.")
        }
    }

    private func header(_ habit: Habit) -> some View {
        HarakaCard {
            HStack(spacing: Spacing.cardGap) {
                HabitIcon(kind: habit.kind)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: HabitFormat.title(habit))
                        .font(.haraka.title)
                        .foregroundStyle(.textPrimary)
                        .accessibilityIdentifier("habit.title")
                    Text("\(HabitFormat.amount(habit.target, habit.kind)) · \(HabitFormat.days(habit.weekdays))")
                    if habit.isPaused {
                        Text("Paused").foregroundStyle(.igniteStrong)
                    }
                }
                .font(.haraka.subheadline)
                .foregroundStyle(.textSecondary)
            }
        }
    }

    private func stats(_ habit: Habit) -> some View {
        let streak = store.streak(of: habit)
        // Stacks at accessibility sizes so the tile labels aren't cut off.
        return AccessibleRow(spacing: Spacing.tileGap) {
            StatTile(symbol: .move, tint: .igniteStrong, label: "Streak", value: "\(streak.current)")
            StatTile(symbol: .record, tint: .reward, label: "Best", value: "\(streak.longest)")
            StatTile(symbol: .done, tint: .success, label: "Days done", value: "\(habit.doneDays.count)")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: History

    private func weeks(of habit: Habit) -> [Week] {
        let calendar = Calendar.current
        return (0..<8).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .weekOfYear, value: -offset, to: store.now) else { return nil }
            let days = HabitMath.week(of: date).filter { $0 <= store.now }
            guard let start = days.first else { return nil }
            let progress = days.map { HabitMath.progress(of: [habit], on: $0) }
            return Week(start: start, done: progress.reduce(0) { $0 + $1.done }, due: progress.reduce(0) { $0 + $1.total })
        }
    }

    private func chartCard(_ habit: Habit) -> some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                Text("Last 8 weeks")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Chart(weeks(of: habit)) { week in
                    BarMark(x: .value("Week", week.start, unit: .weekOfYear), y: .value("Days", week.done), width: .ratio(0.6))
                        .foregroundStyle(habit.kind.strong)
                        .cornerRadius(4)
                        .accessibilityLabel("Week of \(week.start.formatted(.dateTime.day().month()))")
                        .accessibilityValue("\(week.done) of \(week.due) days done")
                }
                .chartYScale(domain: 0...7)
                .chartYAxis { AxisMarks(values: [0, 3, 7]) }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .weekOfYear, count: 2)) { _ in
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    }
                }
                .frame(height: 160)
                .accessibilityIdentifier("habit.chart")
                Text("Days done each week")
                    .font(.haraka.caption)
                    .foregroundStyle(.textSecondary)
            }
        }
    }

    // MARK: Pause and delete

    private func actions(_ habit: Habit) -> some View {
        VStack(spacing: Spacing.small) {
            SecondaryButton(habit.isPaused ? "Start Again" : "Pause Goal", symbol: habit.isPaused ? .play : .pause) {
                change { habit.isPaused ? try await store.resume(habit) : try await store.pause(habit) }
            }
            .accessibilityIdentifier("habit.pause")
            Text("While it's paused, the goal and its reminder are off and your streak is safe.")
                .font(.haraka.caption)
                .foregroundStyle(.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button("Delete Goal", role: .destructive) { isConfirmingDelete = true }
                .foregroundStyle(.alert)
                .frame(maxWidth: .infinity, minHeight: Size.minTouchTarget)
                .accessibilityIdentifier("habit.delete")
                .confirmationDialog("Delete this goal?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) {
                        change {
                            try await store.delete(habit)
                            dismiss()
                        }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("The goal and its history leave your Habits. The XP it earned stays.")
                }
        }
    }

    private func change(_ action: @escaping () async throws -> Void) {
        Task {
            do { try await action() } catch { didFail = true }
        }
    }
}

#Preview {
    @Previewable @State var store = HabitStore()
    NavigationStack {
        if let habit = store.habits.first { HabitDetailView(habitID: habit.id) }
    }
    .environment(store)
    .task { await store.load() }
}
