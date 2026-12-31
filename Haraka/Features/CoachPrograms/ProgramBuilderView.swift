import SwiftUI

/// Screen 13.2 Program Builder · Feature F13 · Owner: Tariq.
///
/// Creates or edits a multi-week program from the exercise library. The program is organised by
/// week (chips) and day; each exercise row shows sets, reps and rest, and its "…" menu edits,
/// reorders, swaps or removes it. Save keeps it as a draft; Assign to Clients enrols clients.
/// Changes are made to a copy and only kept on Save or Assign.
struct ProgramBuilderView: View {
    @Environment(CoachStore.self) private var store
    @Environment(\.expertVerification) private var verification
    @Environment(\.dismiss) private var dismiss
    @Environment(\.floatingTabBarHeight) private var tabBarHeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The program being edited, or nil for a new program.
    let programID: CoachProgram.ID?

    @State private var draft = CoachProgram()
    /// The program as last saved, to tell whether there are unsaved changes.
    @State private var original = CoachProgram()
    @State private var hasLoadedDraft = false
    @State private var selectedWeek: Int
    @State private var pickerTarget: ExerciseTarget?
    @State private var editing: EditTarget?
    @State private var isAssigning = false
    /// True while the keyboard is open. The bottom button is hidden then, so it can't ride up
    /// over "Add exercise" and the fields.
    @State private var isKeyboardShown = false
    @State private var isConfirmingDiscard = false
    @State private var renamingDay: Int?
    @State private var dayName = ""
    @State private var errorMessage: LocalizedStringResource?
    /// True once the program is saved. The Save button turns into a green "Saved", then the builder closes.
    @State private var didSave = false
    /// True once the program is assigned. The Assign button turns green and says "Assigned", then the builder closes.
    @State private var didAssign = false
    /// The exercise just added, which glows green for a moment so it is easy to spot.
    @State private var highlightedExerciseID: ProgramExercise.ID?

    init(programID: CoachProgram.ID?, week: Int = 0) {
        self.programID = programID
        _selectedWeek = State(initialValue: week)
    }

    private var hasChanges: Bool { draft != original }
    private var weekIndex: Int { min(selectedWeek, draft.weeks.count - 1) }

    var body: some View {
        ScrollView {
            // iPhone: one column, as in the prototype. iPad: name, level and weeks on the left,
            // the selected week's days on the right.
            AdaptiveColumns {
                details
            } trailing: {
                days
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .background(.appBackground)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom) {
            if !isKeyboardShown {
                PrimaryButton("Assign to Clients", isSuccess: didAssign, successTitle: "Assigned") {
                    isAssigning = true
                }
                .disabled(!draft.canSave || !verification.isVerified)
                .accessibilityIdentifier("builder.assign")
                .frame(maxWidth: Size.controlMaxWidth)
                .screenMargins()
                .padding(.top, Spacing.small)
                // Sits above the floating tab bar, which this screen is pushed under.
                .padding(.bottom, tabBarHeight + Spacing.small)
            }
        }
        .task {
            for await _ in NotificationCenter.default.notifications(named: UIResponder.keyboardWillShowNotification) {
                isKeyboardShown = true
            }
        }
        .task {
            for await _ in NotificationCenter.default.notifications(named: UIResponder.keyboardWillHideNotification) {
                isKeyboardShown = false
            }
        }
        .navigationTitle(programID == nil ? "New Program" : "Edit Program")
        .navigationBarTitleDisplayMode(.inline)
        // With unsaved changes, Back becomes Cancel so the changes aren't lost by accident.
        .navigationBarBackButtonHidden(hasChanges)
        .toolbar {
            if hasChanges {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { isConfirmingDiscard = true }
                        .accessibilityIdentifier("builder.cancel")
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button { save() } label: {
                    if didSave {
                        // The tick draws itself where "Save" was.
                        HStack(spacing: Spacing.xSmall) {
                            SuccessCheckmark(tint: .success, size: 18)
                            Text("Saved")
                        }
                        .foregroundStyle(.success)
                    } else {
                        Text("Save")
                    }
                }
                .harakaAnimation(Motion.celebrate, value: didSave)
                .sensoryFeedback(.success, trigger: didSave) { _, saved in saved }
                .allowsHitTesting(!didSave)
                .disabled(!draft.canSave || !verification.isVerified)
                .accessibilityIdentifier("builder.save")
            }
        }
        .task {
            if !store.hasLoaded { await store.load() }
            loadDraft()
        }
        .confirmationDialog("Discard your changes?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
            Button("Discard Changes", role: .destructive) { dismiss() }
            Button("Keep Editing", role: .cancel) {}
        }
        .sheet(item: $pickerTarget) { target in
            ExercisePickerSheet(title: target.swapping == nil ? "Add Exercise" : "Swap Exercise") { exercise in
                pick(exercise, for: target)
            }
        }
        .sheet(item: $editing) { target in
            ExerciseEditorSheet(exercise: target.exercise) { updated in
                draft.update(updated, week: target.week, day: target.day)
            }
        }
        .sheet(isPresented: $isAssigning) {
            AssignClientsSheet(program: draft) { _ in
                original = draft
                didAssign = true
                // Let the button show "Assigned" for a moment, then close the builder.
                Task {
                    try? await Task.sleep(for: .seconds(1.1))
                    dismiss()
                }
            }
        }
        .alert("Rename day", isPresented: Binding { renamingDay != nil } set: { if !$0 { renamingDay = nil } }) {
            TextField("For example, Full Body A", text: $dayName)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                if let day = renamingDay {
                    draft.weeks[weekIndex].days[day].name = dayName.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
        }
        .alert(
            "Couldn't save the program",
            isPresented: Binding { errorMessage != nil } set: { if !$0 { errorMessage = nil } }
        ) {
            Button("OK") {}
        } message: {
            Text("Please try again.")
        }
    }

    // MARK: Details

    @ViewBuilder
    private var details: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            FieldLabel("Program name")
            TextField("4-Week Beginner Strength", text: $draft.name)
                .font(.haraka.body)
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .padding(.horizontal, Spacing.cardPadding)
                .frame(minHeight: Size.minTouchTarget + Spacing.small)
                .background(.surface, in: .rect(cornerRadius: Radius.small, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                        .strokeBorder(.border)
                }
                .accessibilityIdentifier("builder.name")
        }

        VStack(alignment: .leading, spacing: Spacing.small) {
            FieldLabel("Level")
            Picker("Level", selection: $draft.level) {
                ForEach(ProgramLevel.allCases) { level in
                    Text(level.title).tag(level)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("builder.level")
        }

        if let programID, let saved = store.program(id: programID), !saved.isDraft {
            NavigationLink(value: CoachRoute.enrolledClients(programID)) {
                HStack {
                    // The wide people icon leaves too little room for the title at accessibility sizes.
                    Group {
                        if typeSize.isAccessibilitySize {
                            Text("Enrolled clients")
                        } else {
                            Label("Enrolled clients", symbol: .people)
                        }
                    }
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    Spacer()
                    Text(verbatim: "\(saved.assignedClientIDs.count)")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                    Image(symbol: .disclosure)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, Spacing.cardPadding)
                .frame(minHeight: Size.minTouchTarget + Spacing.small)
                .background(.surface, in: .rect(cornerRadius: Radius.small, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                        .strokeBorder(.border)
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("builder.enrolled")
        }

        weekChips
    }

    /// Week 1 … Week N, then "+" to add a week. Long-press a week to remove it.
    private var weekChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.small) {
                ForEach(draft.weeks.indices, id: \.self) { index in
                    SelectableChip(Text("Week \(index + 1)"), isSelected: index == weekIndex) {
                        selectedWeek = index
                    }
                    .contextMenu {
                        if draft.weeks.count > 1 {
                            Button("Remove Week", systemImage: AppSymbol.delete.rawValue, role: .destructive) {
                                draft.removeWeek(at: index)
                                selectedWeek = min(selectedWeek, draft.weeks.count - 1)
                            }
                        }
                    }
                    .accessibilityIdentifier("builder.week.\(index + 1)")
                }

                SelectableChip(Text(Image(symbol: .add)), isSelected: false) {
                    draft.addWeek()
                    selectedWeek = draft.weeks.count - 1
                }
                .accessibilityLabel("Add week")
                .accessibilityIdentifier("builder.addWeek")
            }
        }
        .scrollIndicators(.hidden)
    }

    // MARK: Days

    @ViewBuilder
    private var days: some View {
        ForEach(draft.weeks[weekIndex].days.indices, id: \.self) { day in
            daySection(day)
        }

        SecondaryButton("Add Day", symbol: .add) {
            draft.addDay(toWeek: weekIndex)
        }
        .accessibilityIdentifier("builder.addDay")
    }

    private func daySection(_ day: Int) -> some View {
        let programDay = draft.weeks[weekIndex].days[day]
        return VStack(alignment: .leading, spacing: Spacing.cardGap) {
            HStack {
                Group {
                    if programDay.name.isEmpty {
                        Text("Day \(day + 1)")
                    } else {
                        Text("Day \(day + 1) · \(programDay.name)")
                    }
                }
                .font(.haraka.title)
                .foregroundStyle(.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)

                Menu {
                    Button("Rename Day", systemImage: AppSymbol.edit.rawValue) {
                        dayName = programDay.name
                        renamingDay = day
                    }
                    if draft.weeks[weekIndex].days.count > 1 {
                        Button("Remove Day", systemImage: AppSymbol.delete.rawValue, role: .destructive) {
                            draft.weeks[weekIndex].days.remove(at: day)
                        }
                    }
                } label: {
                    Image(symbol: .more)
                        .font(.haraka.headline)
                        .foregroundStyle(.textSecondary)
                        .frame(minWidth: Size.minTouchTarget, minHeight: Size.minTouchTarget)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Options for day \(day + 1)")
            }

            if programDay.exercises.isEmpty {
                HarakaCard {
                    Text("No exercises yet. Add one from the library.")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
            } else {
                HarakaCard {
                    VStack(alignment: .leading, spacing: Spacing.cardGap) {
                        ForEach(programDay.exercises) { exercise in
                            exerciseRow(exercise, day: day, isFirst: exercise.id == programDay.exercises.first?.id,
                                        isLast: exercise.id == programDay.exercises.last?.id)
                                // A new exercise pops in; a removed one folds away.
                                .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
                        }
                    }
                }
            }

            Button {
                pickerTarget = ExerciseTarget(week: weekIndex, day: day)
            } label: {
                Label("Add exercise", symbol: .add)
            }
            .buttonStyle(OutlineButtonStyle())
            .accessibilityIdentifier("builder.addExercise.\(day + 1)")
        }
    }

    private func exerciseRow(_ exercise: ProgramExercise, day: Int, isFirst: Bool, isLast: Bool) -> some View {
        HStack(spacing: Spacing.cardGap) {
            ExerciseIcon(isTimed: exercise.isTimed)

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: exercise.exercise.name)
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                Text(verbatim: exercise.prescription)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Menu {
                Button("Edit Sets and Reps", systemImage: AppSymbol.edit.rawValue) {
                    editing = EditTarget(week: weekIndex, day: day, exercise: exercise)
                }
                Button("Move Up", systemImage: AppSymbol.moveUp.rawValue) {
                    animated { draft.move(exercise.id, by: -1, week: weekIndex, day: day) }
                }
                .disabled(isFirst)
                Button("Move Down", systemImage: AppSymbol.moveDown.rawValue) {
                    animated { draft.move(exercise.id, by: 1, week: weekIndex, day: day) }
                }
                .disabled(isLast)
                Button("Swap Exercise", systemImage: AppSymbol.swap.rawValue) {
                    pickerTarget = ExerciseTarget(week: weekIndex, day: day, swapping: exercise)
                }
                Divider()
                Button("Remove", systemImage: AppSymbol.delete.rawValue, role: .destructive) {
                    animated { draft.remove(exercise.id, week: weekIndex, day: day) }
                }
            } label: {
                Image(symbol: .more)
                    .font(.haraka.headline)
                    .foregroundStyle(.textSecondary)
                    .frame(minWidth: Size.minTouchTarget, minHeight: Size.minTouchTarget)
                    .contentShape(.rect)
            }
            .accessibilityLabel("Options for \(exercise.exercise.name)")
            .accessibilityIdentifier("builder.exerciseMenu.\(exercise.exercise.id)")
        }
        // A just-added exercise glows green for a moment.
        .background {
            RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                .fill(highlightedExerciseID == exercise.id ? Color.mintTint : Color.clear)
                .padding(-Spacing.xSmall)
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: Actions

    private func loadDraft() {
        guard !hasLoadedDraft else { return }
        hasLoadedDraft = true
        if let programID, let program = store.program(id: programID) {
            draft = program
            original = program
        }
        selectedWeek = min(selectedWeek, draft.weeks.count - 1)
    }

    private func pick(_ exercise: Exercise, for target: ExerciseTarget) {
        if var swapped = target.swapping {
            swapped.exercise = exercise
            draft.update(swapped, week: target.week, day: target.day)
        } else {
            animated { draft.add(.standard(exercise), week: target.week, day: target.day) }
            highlightNewestExercise(week: target.week, day: target.day)
        }
    }

    /// Runs a change with a short animation (none when Reduce Motion is on).
    private func animated(_ change: () -> Void) {
        withAnimation(reduceMotion ? nil : Motion.standard, change)
    }

    /// Makes the exercise just added to a day glow green for a moment, so it is easy to spot.
    private func highlightNewestExercise(week: Int, day: Int) {
        guard draft.weeks.indices.contains(week), draft.weeks[week].days.indices.contains(day),
              let newest = draft.weeks[week].days[day].exercises.last?.id else { return }
        withAnimation(reduceMotion ? nil : Motion.quick) { highlightedExerciseID = newest }
        Task {
            try? await Task.sleep(for: .seconds(1.3))
            withAnimation(reduceMotion ? nil : Motion.standard) {
                if highlightedExerciseID == newest { highlightedExerciseID = nil }
            }
        }
    }

    private func save() {
        Task {
            do {
                try await store.save(draft)
                original = draft
                didSave = true
                // Let the button show "Saved" for a moment, then close the builder.
                try? await Task.sleep(for: .seconds(0.9))
                dismiss()
            } catch {
                errorMessage = "Please try again."
            }
        }
    }
}

/// Where a picked exercise goes: added to a day, or replacing (`swapping`) one.
private struct ExerciseTarget: Identifiable {
    var week: Int
    var day: Int
    var swapping: ProgramExercise?
    var id: String { "\(week)-\(day)-\(swapping?.id.uuidString ?? "add")" }
}

/// The exercise whose sets and reps are being edited.
private struct EditTarget: Identifiable {
    var week: Int
    var day: Int
    var exercise: ProgramExercise
    var id: ProgramExercise.ID { exercise.id }
}

/// A dumbbell on Ignite Tint for weighted exercises, a clock on Mist for timed ones (as in the mockup).
private struct ExerciseIcon: View {
    let isTimed: Bool

    @ScaledMetric(relativeTo: .headline) private var size = Size.iconCircle

    var body: some View {
        Image(symbol: isTimed ? .duration : .train)
            .font(.haraka.headline)
            .foregroundStyle(isTimed ? Color.textPrimary : Color.igniteStrong)
            .frame(width: size, height: size)
            .background(isTimed ? Color.border : Color.igniteTint, in: .rect(cornerRadius: Radius.small, style: .continuous))
            .accessibilityHidden(true)
    }
}

#Preview("Program Builder — edit") {
    NavigationStack {
        ProgramBuilderView(programID: SampleCoaching.beginnerStrength.id)
    }
    .environment(previewCoachStore())
}

#Preview("Program Builder — new") {
    NavigationStack {
        ProgramBuilderView(programID: nil)
    }
    .environment(previewCoachStore())
}

#Preview("Program Builder — Dark") {
    NavigationStack {
        ProgramBuilderView(programID: SampleCoaching.beginnerStrength.id)
    }
    .environment(previewCoachStore())
    .preferredColorScheme(.dark)
}

/// A coach store with the sample data, for previews of pushed screens (they load it on appear).
@MainActor
func previewCoachStore() -> CoachStore {
    CoachStore()
}
