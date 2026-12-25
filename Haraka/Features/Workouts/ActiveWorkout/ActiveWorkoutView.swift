import SwiftUI

/// Screen 4.2 Active Workout · Feature F4 · Owner: Mohammed.
///
/// Built for quick glances and large touch targets: the elapsed time is the biggest element,
/// sets are logged in a simple table and ticked off, rest starts automatically, and the main
/// controls sit at the bottom within thumb reach.
struct ActiveWorkoutView: View {
    @Bindable var session: ActiveWorkoutViewModel
    let onEnd: () -> Void
    let onDiscard: () -> Void

    @State private var isConfirmingEnd = false
    @State private var isShowingFormGuide = false
    @FocusState private var focusedField: SetField?
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        ScrollView {
            Group {
                if sizeClass == .regular, let log = session.currentLog {
                    // iPad: timer, stats and rest timer on the left, the exercise and its sets
                    // on the right, so everything fits on one screen without scrolling.
                    AdaptiveColumns {
                        timerAndStats
                        restTimer
                    } trailing: {
                        exerciseSection(log)
                    }
                } else {
                    // iPhone: one column, as in the prototype.
                    VStack(spacing: Spacing.cardGap) {
                        timerAndStats
                        if let log = session.currentLog {
                            exerciseSection(log)
                            restTimer
                        } else {
                            Text("Timed session. Tap Finish when you're done.")
                                .font(.haraka.body)
                                .foregroundStyle(.textSecondary)
                                .multilineTextAlignment(.center)
                                .padding(.top, Spacing.cardGap)
                        }
                    }
                }
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.appBackground)
        .safeAreaBar(edge: .bottom) {
            controls
        }
        .navigationTitle(session.plan.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("End") { isConfirmingEnd = true }
                    .accessibilityIdentifier("workout.end")
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
            }
        }
        .confirmationDialog("End this workout?", isPresented: $isConfirmingEnd, titleVisibility: .visible) {
            Button("End and Review") { onEnd() }
                .accessibilityIdentifier("workout.end.confirm")
            Button("Discard Workout", role: .destructive) { onDiscard() }
            Button("Keep Going", role: .cancel) {}
        } message: {
            Text("Completed sets are kept when you end and review.")
        }
        .sheet(isPresented: $isShowingFormGuide) {
            if let log = session.currentLog {
                FormGuideSheet(exercise: log.exercise)
            }
        }
    }

    // MARK: Parts

    /// The big timer and the stat tiles. Redraws once a second; the view model computes the
    /// times for that moment.
    private var timerAndStats: some View {
        TimelineView(.periodic(from: session.startedAt, by: 1)) { context in
            VStack(spacing: Spacing.cardGap) {
                WorkoutTimer(elapsed: session.elapsed(at: context.date), isPaused: session.isPaused)
                stats(at: context.date)
            }
        }
    }

    private var restTimer: some View {
        TimelineView(.periodic(from: session.startedAt, by: 1)) { context in
            RestTimerBar(remaining: session.restRemaining(at: context.date)) {
                session.extendRest()
            }
        }
    }

    /// The current exercise, its set table and Add Set.
    @ViewBuilder
    private func exerciseSection(_ log: ExerciseLog) -> some View {
        exerciseHeader(log)

        SetTable(
            log: $session.logs[session.currentIndex],
            focusedField: $focusedField
        ) { index in
            focusedField = nil
            session.toggleSet(index)
        }

        SecondaryButton("Add Set", symbol: .add) {
            session.addSet()
        }
        .accessibilityIdentifier("workout.addSet")
    }

    private func stats(at date: Date) -> some View {
        HStack(spacing: Spacing.tileGap) {
            StatTile(symbol: .move, tint: .igniteStrong, label: "kcal", value: "\(session.calories(at: date))")
            // The prototype shows heart rate here, which needs an Apple Watch. These tiles only
            // show numbers the phone really has.
            if session.plan.isTimedSession {
                StatTile(symbol: .duration, tint: .textSecondary, label: "min planned",
                         value: "\(session.plan.estimatedMinutes)")
            } else {
                if session.usesWeights {
                    StatTile(symbol: .train, tint: .igniteStrong, label: "kg lifted",
                             value: session.volume.formatted(.number.precision(.fractionLength(0))))
                } else {
                    StatTile(symbol: .train, tint: .igniteStrong, label: "reps", value: "\(session.completedReps)")
                }
                StatTile(symbol: .done, tint: .success, label: "sets",
                         value: "\(session.completedSets)/\(session.totalSets)")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func exerciseHeader(_ log: ExerciseLog) -> some View {
        Button {
            isShowingFormGuide = true
        } label: {
            HStack(spacing: Spacing.cardGap) {
                Image(symbol: .play)
                    .symbolVariant(.fill)
                    .font(.title2)
                    .foregroundStyle(.ai)
                    .frame(width: 88, height: 64)
                    .background(.indigoTint, in: .rect(cornerRadius: Radius.small, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text(log.exercise.name)
                        .font(.haraka.title)
                        .foregroundStyle(.textPrimary)
                    Text("Exercise \(session.currentIndex + 1) of \(session.logs.count) · tap for form guide")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows the form guide")
        .accessibilityIdentifier("workout.exercise")
    }

    private var controls: some View {
        HStack(spacing: Spacing.cardGap) {
            SecondaryButton(
                session.isPaused ? "Resume" : "Pause",
                symbol: session.isPaused ? .play : .pause
            ) {
                session.togglePause()
            }
            .accessibilityIdentifier("workout.pause")

            if session.isLastExercise {
                PrimaryButton("Finish") { onEnd() }
                    .accessibilityIdentifier("workout.finish")
            } else {
                PrimaryButton("Next Exercise") { session.nextExercise() }
                    .accessibilityIdentifier("workout.next")
            }
        }
        .frame(maxWidth: Size.controlMaxWidth)
        .screenMargins()
        .padding(.vertical, Spacing.small)
    }
}

/// Which text field in the set table has the keyboard.
enum SetField: Hashable {
    case weight(Int)
    case reps(Int)
}

/// The big elapsed-time display, readable at arm's length.
private struct WorkoutTimer: View {
    let elapsed: TimeInterval
    let isPaused: Bool

    /// Large fixed size that still grows with Dynamic Type.
    @ScaledMetric(relativeTo: .largeTitle) private var fontSize = Size.workoutTimerFont

    var body: some View {
        VStack(spacing: Spacing.xSmall) {
            Text(WorkoutFormat.duration(elapsed))
                .font(.system(size: fontSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(isPaused ? .textSecondary : .success)
                .lineLimit(1)
                .minimumScaleFactor(0.5)

            if isPaused {
                Text("Paused")
                    .font(.haraka.headline)
                    .foregroundStyle(.textSecondary)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Workout time"))
        .accessibilityValue(spokenValue)
        .accessibilityIdentifier("workout.timer")
    }

    private var spokenValue: Text {
        let spoken = WorkoutFormat.spokenDuration(elapsed)
        return isPaused ? Text("\(spoken), paused") : Text(spoken)
    }
}

/// The set log for the current exercise: weight and reps for each set, and a tick to mark it done.
private struct SetTable: View {
    @Binding var log: ExerciseLog
    var focusedField: FocusState<SetField?>.Binding
    let onToggle: (Int) -> Void

    var body: some View {
        Grid(horizontalSpacing: Spacing.small, verticalSpacing: Spacing.small) {
            GridRow {
                Text("Set")
                Text("kg")
                Text("Reps")
                Color.clear
                    .gridCellUnsizedAxes([.horizontal, .vertical])
            }
            .font(.haraka.caption)
            .textCase(.uppercase)
            .foregroundStyle(.textSecondary)
            .accessibilityHidden(true)

            ForEach(log.sets.indices, id: \.self) { index in
                GridRow {
                    Text(verbatim: "\(index + 1)")
                        .foregroundStyle(.textPrimary)
                        .cell()
                        .frame(width: Size.minTouchTarget)
                        .accessibilityHidden(true)

                    TextField("kg", value: $log.sets[index].weight, format: .number.precision(.fractionLength(0...2)))
                        .keyboardType(.decimalPad)
                        .focused(focusedField, equals: .weight(index))
                        .cell()
                        .accessibilityLabel(Text("Set \(index + 1) weight, kilograms"))

                    TextField("Reps", value: $log.sets[index].reps, format: .number)
                        .keyboardType(.numberPad)
                        .focused(focusedField, equals: .reps(index))
                        .cell()
                        .accessibilityLabel(Text("Set \(index + 1) reps"))

                    SetCheckButton(number: index + 1, isDone: log.sets[index].isDone) {
                        onToggle(index)
                    }
                    .accessibilityIdentifier("workout.set.\(index).check")
                }
            }
        }
    }
}

/// Empty circle for a set to do; filled green tick once done.
private struct SetCheckButton: View {
    let number: Int
    let isDone: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if isDone {
                    // Surface (not white) on the Strong green, so the tick stays readable in dark mode.
                    Image(symbol: .done)
                        .font(.haraka.headline)
                        .foregroundStyle(.surface)
                        .frame(width: 36, height: 36)
                        .background(.success, in: .circle)
                } else {
                    Circle()
                        .strokeBorder(.success, lineWidth: 2)
                        .frame(width: 36, height: 36)
                }
            }
            .frame(width: Size.minTouchTarget, height: Size.minTouchTarget)
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.success, trigger: isDone) { _, done in done }
        .accessibilityLabel(Text(isDone ? "Set \(number) done" : "Mark set \(number) done"))
        .accessibilityAddTraits(isDone ? .isSelected : [])
    }
}

/// Counts down the rest after a completed set. "+15s" extends it.
private struct RestTimerBar: View {
    let remaining: TimeInterval?
    let extend: () -> Void

    var body: some View {
        HStack(spacing: Spacing.cardGap) {
            Image(symbol: .timer)
                .accessibilityHidden(true)
            Text("Rest timer")
                .font(.haraka.body)
                .frame(maxWidth: .infinity, alignment: .leading)

            Group {
                if let remaining {
                    Text(WorkoutFormat.duration(remaining))
                        .monospacedDigit()
                } else {
                    Text("Ready")
                }
            }
            .font(.haraka.headline)

            PillButton("+15s", action: extend)
                .disabled(remaining == nil)
                .accessibilityLabel(Text("Add 15 seconds of rest"))
                .accessibilityIdentifier("workout.rest.extend")
        }
        // Inverted colours (Ink bar in light mode, light bar in dark mode) so it stands out.
        .foregroundStyle(.surface)
        .padding(.leading, Spacing.cardPadding)
        .padding(.trailing, Spacing.xSmall)
        .padding(.vertical, Spacing.xSmall)
        .background(.textPrimary, in: .capsule)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("workout.restTimer")
    }
}

private extension View {
    /// A set-table cell: Surface background with a Border outline, at least 44 pt tall.
    func cell() -> some View {
        self
            .font(.haraka.body)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: Size.minTouchTarget)
            .background(.surface, in: .rect(cornerRadius: Radius.small, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                    .strokeBorder(.border)
            }
    }
}

#Preview("Active Workout") {
    NavigationStack {
        ActiveWorkoutView(
            session: ActiveWorkoutViewModel(plan: SampleWorkouts.upperBodyA, startedAt: .now.addingTimeInterval(-1453)),
            onEnd: {},
            onDiscard: {}
        )
    }
}

#Preview("Active Workout — Dark") {
    NavigationStack {
        ActiveWorkoutView(
            session: ActiveWorkoutViewModel(plan: SampleWorkouts.upperBodyA),
            onEnd: {},
            onDiscard: {}
        )
    }
    .preferredColorScheme(.dark)
}
