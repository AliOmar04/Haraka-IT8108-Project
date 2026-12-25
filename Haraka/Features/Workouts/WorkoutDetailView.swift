import SwiftUI

/// A saved workout, opened from History in the Train Hub · Feature F4 · Owner: Mohammed.
///
/// Shows everything that was logged. The member can change the effort and notes, or delete it.
struct WorkoutDetailView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let workoutID: CompletedWorkout.ID

    @State private var isEditing = false
    @State private var isConfirmingDelete = false
    @State private var isDeleting = false
    @State private var deleteFailed = false

    var body: some View {
        if let workout = store.workout(id: workoutID) {
            content(workout)
        } else {
            ContentUnavailableView("Workout not found", systemImage: AppSymbol.train.rawValue)
        }
    }

    private func content(_ workout: CompletedWorkout) -> some View {
        ScrollView {
            // iPhone: one column. iPad: the result on the left, the sets on the right.
            AdaptiveColumns {
                Text(verbatim: "\(WorkoutFormat.day(workout.startedAt)), \(workout.startedAt.formatted(date: .omitted, time: .shortened))")
                    .font(.haraka.body)
                    .foregroundStyle(.textSecondary)
                WorkoutStats(workout: workout)
                ForEach(workout.personalRecords, id: \.self) { PersonalRecordBanner(record: $0) }
                review(workout)
            } trailing: {
                ForEach(workout.exercises) { ExerciseLogCard(log: $0) }
                if workout.exercises.isEmpty {
                    Text("Timed session, so there are no sets.")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .background(.appBackground)
        .clearsFloatingTabBar()
        .navigationTitle(workout.name)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { isEditing = true } label: { Label("Edit", symbol: .edit) }
                    .accessibilityIdentifier("workoutDetail.edit")
                Button { isConfirmingDelete = true } label: { Label("Delete", symbol: .delete) }
                    .disabled(isDeleting)
                    .accessibilityIdentifier("workoutDetail.delete")
            }
        }
        .sheet(isPresented: $isEditing) {
            EditWorkoutSheet(workout: workout)
        }
        .alert("Delete this workout?", isPresented: $isConfirmingDelete) {
            Button("Delete", role: .destructive) { delete(workout) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It is removed from your history and can't be brought back.")
        }
        .alert("Couldn't delete the workout", isPresented: $deleteFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check your internet connection and try again.")
        }
    }

    private func review(_ workout: CompletedWorkout) -> some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                LabeledContent("Effort") {
                    Text(workout.effort.map { "\($0) of 5" } ?? "Not rated")
                        .foregroundStyle(.textPrimary)
                }
                .accessibilityIdentifier("workoutDetail.effort")
                Divider()
                Text("Notes")
                Text(workout.notes.isEmpty ? String(localized: "No notes") : workout.notes)
                    .foregroundStyle(workout.notes.isEmpty ? .textSecondary : .textPrimary)
                    .accessibilityIdentifier("workoutDetail.notes")
            }
            .font(.haraka.body)
            .foregroundStyle(.textSecondary)
        }
    }

    private func delete(_ workout: CompletedWorkout) {
        isDeleting = true
        Task {
            do {
                try await store.delete(workout)
                dismiss()
            } catch {
                deleteFailed = true
            }
            isDeleting = false
        }
    }
}

/// One exercise with the sets that were done.
private struct ExerciseLogCard: View {
    let log: ExerciseLog

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text(log.exercise.name)
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                ForEach(Array(log.sets.enumerated()), id: \.element.id) { index, set in
                    HStack {
                        Text("Set \(index + 1)")
                            .foregroundStyle(.textSecondary)
                        Spacer()
                        Group {
                            if set.weight > 0 {
                                Text("\(WorkoutFormat.weight(set.weight)) kg × \(set.reps)")
                            } else {
                                Text("\(set.reps) reps")
                            }
                        }
                        .monospacedDigit()
                        .foregroundStyle(.textPrimary)
                    }
                    .font(.haraka.body)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// Changes how hard a saved workout was and its notes.
private struct EditWorkoutSheet: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var workout: CompletedWorkout
    @State private var isSaving = false
    @State private var saveFailed = false

    init(workout: CompletedWorkout) {
        _workout = State(initialValue: workout)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.cardPadding) {
                    EffortPicker(effort: $workout.effort)
                    WorkoutNotesField(notes: $workout.notes)
                }
                .screenMargins()
                .padding(.vertical, Spacing.cardPadding)
            }
            .background(.appBackground)
            .navigationTitle("Edit Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(isSaving)
                        .accessibilityIdentifier("editWorkout.save")
                }
            }
            .alert("Couldn't save the workout", isPresented: $saveFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Check your internet connection and try again.")
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        isSaving = true
        Task {
            do {
                try await store.update(workout)
                dismiss()
            } catch {
                saveFailed = true
            }
            isSaving = false
        }
    }
}

#Preview("Workout Detail") {
    @Previewable @State var store = WorkoutStore()
    NavigationStack {
        if let workout = store.history.first {
            WorkoutDetailView(workoutID: workout.id)
        }
    }
    .environment(store)
    .task { await store.load() }
}

#Preview("Workout Detail — Dark") {
    @Previewable @State var store = WorkoutStore()
    NavigationStack {
        if let workout = store.history.first {
            WorkoutDetailView(workoutID: workout.id)
        }
    }
    .environment(store)
    .task { await store.load() }
    .preferredColorScheme(.dark)
}
