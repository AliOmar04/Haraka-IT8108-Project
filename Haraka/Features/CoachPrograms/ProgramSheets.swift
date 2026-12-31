import SwiftUI

// Sheets opened from Screen 13.2 Program Builder: pick an exercise, edit an exercise's sets and
// reps, and choose the clients to enrol.

/// The exercise library, searchable. Used for "+ Add exercise" and for "Swap".
struct ExercisePickerSheet: View {
    @Environment(CoachStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let title: LocalizedStringKey
    let pick: (Exercise) -> Void

    @State private var searchText = ""

    private var exercises: [Exercise] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return store.exerciseLibrary }
        return store.exerciseLibrary.filter {
            $0.name.localizedStandardContains(query) || $0.muscleGroup.localizedStandardContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            // One section per body part, so the long library stays easy to browse.
            List {
                ForEach(ExerciseLibrary.sections(of: exercises), id: \.bodyPart) { section in
                    Section {
                        ForEach(section.exercises) { exercise in
                            Button {
                                pick(exercise)
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: exercise.name)
                                        .font(.haraka.headline)
                                        .foregroundStyle(.textPrimary)
                                    Text(verbatim: exercise.muscleGroup)
                                        .font(.haraka.subheadline)
                                        .foregroundStyle(.textSecondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("exercisePicker.\(exercise.id)")
                        }
                    } header: {
                        Text(verbatim: "\(section.bodyPart) · \(section.exercises.count)")
                    }
                }
            }
            .overlay {
                if exercises.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                }
            }
            .searchable(text: $searchText, prompt: "Exercises or muscle groups")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

/// Sets, reps (or seconds), rest and a note for one exercise.
struct ExerciseEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    @State private var exercise: ProgramExercise
    let save: (ProgramExercise) -> Void

    init(exercise: ProgramExercise, save: @escaping (ProgramExercise) -> Void) {
        _exercise = State(initialValue: exercise)
        self.save = save
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $exercise.sets, in: 1...10) {
                        Text("Sets: \(exercise.sets)")
                    }
                    .accessibilityIdentifier("exerciseEditor.sets")

                    Toggle("Timed (hold for seconds)", isOn: $exercise.isTimed)
                        .tint(.success)

                    Stepper(value: $exercise.target, in: 1...300, step: exercise.isTimed ? 5 : 1) {
                        if exercise.isTimed {
                            Text("Seconds: \(exercise.target)")
                        } else {
                            Text("Reps: \(exercise.target)")
                        }
                    }
                    .accessibilityIdentifier("exerciseEditor.target")

                    Stepper(value: $exercise.restSeconds, in: 0...300, step: 15) {
                        if exercise.restSeconds == 0 {
                            Text("No rest")
                        } else {
                            Text("Rest: \(exercise.restSeconds) s")
                        }
                    }
                } footer: {
                    Text(verbatim: exercise.prescription)
                }

                Section("Note") {
                    TextField("For example, each side", text: $exercise.note)
                }
            }
            .navigationTitle(exercise.exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        exercise.note = exercise.note.trimmingCharacters(in: .whitespacesAndNewlines)
                        save(exercise)
                        dismiss()
                    }
                    .accessibilityIdentifier("exerciseEditor.done")
                }
            }
        }
    }
}

/// Choose which clients to enrol in the program. A client is in one program at a time.
struct AssignClientsSheet: View {
    @Environment(CoachStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let program: CoachProgram
    /// Called after the program is saved with its clients.
    let didAssign: (Int) -> Void

    @State private var selection: Set<Client.ID>
    @State private var isSaving = false
    @State private var didFail = false

    init(program: CoachProgram, didAssign: @escaping (Int) -> Void) {
        self.program = program
        self.didAssign = didAssign
        _selection = State(initialValue: Set(program.assignedClientIDs))
    }

    var body: some View {
        NavigationStack {
            List(store.clients) { client in
                Button {
                    if selection.contains(client.id) {
                        selection.remove(client.id)
                    } else {
                        selection.insert(client.id)
                    }
                } label: {
                    HStack(spacing: Spacing.cardGap) {
                        ClientAvatar()
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: client.name)
                                .font(.haraka.headline)
                                .foregroundStyle(.textPrimary)
                            currentProgram(of: client)
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(symbol: selection.contains(client.id) ? .done : .notDone)
                            .symbolVariant(selection.contains(client.id) ? .circle.fill : .none)
                            .font(.title3)
                            .foregroundStyle(selection.contains(client.id) ? Color.primaryAction : Color.textSecondary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection.contains(client.id) ? .isSelected : [])
                .accessibilityIdentifier("assign.\(client.id)")
            }
            .navigationTitle("Assign to Clients")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Assign") { assign() }
                        .disabled(isSaving)
                        .accessibilityIdentifier("assign.confirm")
                }
            }
            .alert("Couldn't assign the program", isPresented: $didFail) {
                Button("OK") {}
            } message: {
                Text("Please try again.")
            }
        }
    }

    /// "Goal: Build strength · In 4-Week Strength Builder", so the coach sees who would move.
    private func currentProgram(of client: Client) -> Text {
        if let current = store.program(for: client.id), current.id != program.id {
            Text("\(client.goal) · In \(current.name)")
        } else {
            Text(verbatim: client.goal)
        }
    }

    private func assign() {
        isSaving = true
        Task {
            do {
                try await store.assign(program, to: selection)
                dismiss()
                didAssign(selection.count)
            } catch {
                didFail = true
            }
            isSaving = false
        }
    }
}
