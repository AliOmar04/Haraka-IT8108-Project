import Charts
import SwiftUI

/// One goal: its streaks and last eight weeks, with Edit, Pause and Delete. Opened from a habit's
/// row on Screen 6.1.
struct HabitDetailView: View {
    @Environment(HabitStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass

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
                VStack(alignment: .leading, spacing: Spacing.cardGap) {
                    if sizeClass == .regular {
                        // The buttons under the numbers, so the left column is as tall as the chart.
                        AdaptiveColumns {
                            header(habit)
                            stats(habit)
                            actions(habit)
                        } trailing: {
                            chartCard(habit)
                        }
                        recentDays(habit)
                    } else {
                        header(habit)
                        stats(habit)
                        chartCard(habit)
                        actions(habit)
                    }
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
                .chartHeight(160)
                .accessibilityIdentifier("habit.chart")
                Text("Days done each week")
                    .font(.haraka.caption)
                    .foregroundStyle(.textSecondary)
            }
        }
    }

    /// iPad: every day of the last five weeks, one week per row.
    private func recentDays(_ habit: Habit) -> some View {
        let calendar = Calendar.current
        let days = (0..<5).reversed().flatMap { offset in
            calendar.date(byAdding: .weekOfYear, value: -offset, to: store.now).map { HabitMath.week(of: $0) } ?? []
        }
        return HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                Text("Last 5 weeks")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: Spacing.cardPadding) {
                    // By weekday, not by date: the first week below has the same dates.
                    ForEach(Array(days.prefix(7).enumerated()), id: \.offset) { _, day in
                        Text(day, format: .dateTime.weekday(.abbreviated))
                            .font(.haraka.caption)
                            .foregroundStyle(.textSecondary)
                            .accessibilityHidden(true)
                    }
                    ForEach(days, id: \.self) { day in
                        dayCell(day, habit: habit)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("habit.days")
    }

    private func dayCell(_ day: Date, habit: Habit) -> some View {
        let progress = day > store.now ? (done: 0, total: 0) : HabitMath.progress(of: [habit], on: day)
        let status: LocalizedStringKey = progress.done > 0 ? "Done" : progress.total > 0 ? "Not done" : "Not due"
        return VStack(spacing: Spacing.xSmall) {
            Text(day, format: .dateTime.day())
                .font(.haraka.subheadline)
                .foregroundStyle(progress.total > 0 ? .textPrimary : .textSecondary)
                .monospacedDigit()
            Image(systemName: progress.done > 0 ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(progress.done > 0 ? .success : .textSecondary)
                .opacity(progress.total > 0 ? 1 : 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month()))
        .accessibilityValue(Text(status))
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
