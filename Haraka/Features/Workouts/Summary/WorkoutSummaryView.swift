import SwiftUI

/// Screen 4.3 Workout Summary · Feature F4 · Owner: Mohammed.
///
/// The success screen after a workout: it celebrates the result, shows the key numbers and any
/// personal record, and lets the member rate the effort, add notes and choose to share, then save.
struct WorkoutSummaryView: View {
    /// Saves the workout. Throws if saving fails, so the screen can show an error and stay open.
    let onSave: (CompletedWorkout) async throws -> Void
    /// Leaves the screen when saving fails, so no internet never traps the member here.
    let onClose: () -> Void

    @State private var workout: CompletedWorkout
    @State private var isSaving = false
    @State private var saveFailed = false
    @State private var hasAppeared = false

    init(
        workout: CompletedWorkout,
        onSave: @escaping (CompletedWorkout) async throws -> Void,
        onClose: @escaping () -> Void
    ) {
        _workout = State(initialValue: workout)
        self.onSave = onSave
        self.onClose = onClose
    }

    var body: some View {
        ScrollView {
            // iPhone: one column, as in the prototype. iPad: the result on the left, and
            // rating, notes and sharing on the right.
            AdaptiveColumns {
                header
                WorkoutStats(workout: workout)

                ForEach(workout.personalRecords, id: \.self) { record in
                    PersonalRecordBanner(record: record)
                }
            } trailing: {
                EffortPicker(effort: $workout.effort)

                WorkoutNotesField(notes: $workout.notes)

                ShareToggle(isOn: $workout.isSharedToCommunity)
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.appBackground)
        .safeAreaBar(edge: .bottom) {
            PrimaryButton("Save Workout", isLoading: isSaving) { save() }
                .frame(maxWidth: Size.controlMaxWidth)
                .screenMargins()
                .padding(.vertical, Spacing.small)
                .accessibilityIdentifier("summary.save")
        }
        // No "Done" button in the bar (unlike the prototype): it sat exactly where "End" was on
        // the previous screen, so tapping End twice saved the workout before it could be rated.
        // "Save Workout" at the bottom is the one primary action.
        .navigationTitle("Summary")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .alert("Couldn't save the workout", isPresented: $saveFailed) {
            Button("Try Again") { save(after: .milliseconds(600)) }
            Button("Close Anyway", role: .destructive, action: onClose)
        } message: {
            Text("Check your internet connection and try again. If you close this screen, the workout may not be saved.")
        }
        .onAppear { hasAppeared = true }
    }

    // MARK: Parts

    private var header: some View {
        VStack(spacing: Spacing.small) {
            // Surface (not white) on the Strong green, so the tick stays readable in dark mode.
            Image(symbol: .done)
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(.surface)
                .frame(width: 80, height: 80)
                .background(.success, in: .circle)
                .shadow(color: .mintBase.opacity(0.35), radius: 16, y: 6)
                .symbolEffect(.bounce, value: hasAppeared)
                .sensoryFeedback(.success, trigger: hasAppeared)
                .accessibilityHidden(true)

            Text("Workout complete!")
                .font(.haraka.largeTitle)
                .foregroundStyle(.textPrimary)
                .accessibilityAddTraits(.isHeader)

            Text(verbatim: "\(workout.name) · \(WorkoutFormat.day(workout.startedAt))")
                .font(.haraka.body)
                .foregroundStyle(.textSecondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.small)
    }

    /// - Parameter delay: lets the "Couldn't save" alert finish closing before trying again. If the
    ///   new try failed while it was still closing, its own alert would never show.
    private func save(after delay: Duration = .zero) {
        guard !isSaving else { return }
        isSaving = true
        Task {
            try? await Task.sleep(for: delay)
            do {
                try await onSave(workout)
            } catch {
                saveFailed = true
            }
            isSaving = false
        }
    }
}

/// Duration, calories and, when there is one, the distance or the volume lifted.
struct WorkoutStats: View {
    let workout: CompletedWorkout

    var body: some View {
        HStack(spacing: Spacing.tileGap) {
            StatTile(symbol: .duration, tint: .textSecondary, label: "Duration",
                     value: WorkoutFormat.duration(workout.duration))
            StatTile(symbol: .move, tint: .igniteStrong, label: "kcal", value: "\(workout.calories)")
            if let distance = workout.distanceKm {
                StatTile(symbol: .outdoorRun, tint: .igniteStrong, label: "Distance",
                         value: WorkoutFormat.distance(distance))
            }
            if workout.volume > 0 {
                StatTile(symbol: .train, tint: .igniteStrong, label: "Volume",
                         value: WorkoutFormat.volume(workout.volume))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The member's own notes about a workout.
struct WorkoutNotesField: View {
    @Binding var notes: String

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("Notes")
                .font(.haraka.subheadline)
                .foregroundStyle(.textSecondary)

            TextField("Notes", text: $notes, prompt: Text("Felt strong, shoulder OK…"), axis: .vertical)
                .font(.haraka.body)
                .lineLimit(2...5)
                .padding(Spacing.cardGap)
                .background(.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .strokeBorder(.border)
                }
                .accessibilityIdentifier("summary.notes")
        }
    }
}

/// "New personal record: Dumbbell Bench Press 40 kg × 8" in the Amber reward colours.
struct PersonalRecordBanner: View {
    let record: PersonalRecord

    var body: some View {
        HStack(spacing: Spacing.cardGap) {
            Image(symbol: .record)
                .font(.title3)
                .foregroundStyle(.reward)
                .accessibilityHidden(true)
            Text("New personal record: \(record.exerciseName) \(WorkoutFormat.weight(record.weight)) kg × \(record.reps)")
                .font(.haraka.body)
                .foregroundStyle(.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Spacing.cardGap)
        .background(.amberTint, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(.amberBase.opacity(0.4))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("summary.personalRecord")
    }
}

/// "How hard was it?": rate of perceived exertion from 1 (easy) to 5 (max).
/// Tapping the selected value again clears it.
struct EffortPicker: View {
    @Binding var effort: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("How hard was it?")
                .font(.haraka.subheadline)
                .foregroundStyle(.textSecondary)

            HStack(spacing: Spacing.small) {
                ForEach(1...5, id: \.self) { value in
                    chip(value)
                }
            }
        }
    }

    private func chip(_ value: Int) -> some View {
        let isSelected = effort == value
        return Button {
            effort = isSelected ? nil : value
        } label: {
            Text(title(for: value))
                .font(.haraka.pill)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isSelected ? Color.selectedItem : Color.textPrimary)
                .frame(maxWidth: .infinity, minHeight: Size.minTouchTarget)
                .background(isSelected ? Color.igniteTint : Color.surface, in: .capsule)
                .overlay {
                    Capsule().strokeBorder(isSelected ? Color.selectedItem : Color.border, lineWidth: isSelected ? 2 : 1)
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Effort \(value) of 5"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("summary.effort.\(value)")
    }

    private func title(for value: Int) -> LocalizedStringKey {
        switch value {
        case 1: "1 Easy"
        case 5: "5 Max"
        default: "\(value)"
        }
    }
}

/// "Share to Community feed" switch. The community feed itself is Feature 11.
private struct ShareToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        HarakaCard {
            Toggle(isOn: $isOn) {
                HStack(spacing: Spacing.cardGap) {
                    Image(symbol: .share)
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                        .frame(width: Size.iconCircle, height: Size.iconCircle)
                        .background(.border, in: .rect(cornerRadius: Radius.small, style: .continuous))
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Share to Community feed")
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        Text("Friends can cheer you on")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                }
            }
            .tint(.success)
            .accessibilityIdentifier("summary.share")
        }
    }
}

#Preview("Workout Summary") {
    NavigationStack {
        WorkoutSummaryView(
            workout: CompletedWorkout(
                name: "Upper Body A", kind: .strength, startedAt: .now, duration: 2530, calories: 312,
                exercises: [
                    ExerciseLog(exercise: SampleWorkouts.dumbbellBenchPress, sets: [
                        LoggedSet(weight: 35, reps: 10, isDone: true),
                        LoggedSet(weight: 40, reps: 8, isDone: true),
                    ]),
                ],
                personalRecords: [PersonalRecord(exerciseName: "Dumbbell Bench Press", weight: 40, reps: 8)]
            ),
            onSave: { _ in },
            onClose: {}
        )
    }
}

#Preview("Workout Summary — Dark") {
    NavigationStack {
        WorkoutSummaryView(
            workout: CompletedWorkout(
                name: "Outdoor Run", kind: .outdoorRun, startedAt: .now, duration: 1800, calories: 343,
                exercises: []
            ),
            onSave: { _ in },
            onClose: {}
        )
    }
    .preferredColorScheme(.dark)
}
