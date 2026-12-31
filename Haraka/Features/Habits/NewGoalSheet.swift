import SwiftUI

/// Screen 6.2 New Goal · Goals, Habits & Achievements · Owner: Mohammed.
///
/// A sheet with the goal type, a target stepper (no typing), which days it repeats, a reminder and
/// sharing with the accountability buddy. The same form edits a goal when `habit` is given.
struct NewGoalSheet: View {
    @Environment(HabitStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    private let habit: Habit?
    private let original: HabitDraft
    @State private var draft: HabitDraft
    @State private var repeats: Repeat
    @State private var errorMessage: String?
    @State private var isSaving = false
    @State private var isConfirmingDiscard = false

    private enum Repeat: CaseIterable, Identifiable {
        case everyDay, weekdays, custom
        var id: Self { self }

        var title: LocalizedStringKey {
            switch self {
            case .everyDay: "Every day"
            case .weekdays: "Weekdays"
            case .custom: "Custom"
            }
        }
    }

    init(editing habit: Habit? = nil) {
        let draft = habit.map { HabitDraft($0) } ?? HabitDraft()
        self.habit = habit
        original = draft
        _draft = State(initialValue: draft)
        let repeats: Repeat = switch draft.weekdays {
        case HabitMath.everyDay: .everyDay
        case HabitMath.workdays(): .weekdays
        default: .custom
        }
        _repeats = State(initialValue: repeats)
    }

    private var hasChanges: Bool { draft != original }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.cardGap) {
                    if habit == nil {
                        label("Goal type")
                        typeTiles
                    }
                    if draft.kind == .custom { nameField }
                    targetCard
                    label("Repeat")
                    repeatControl
                    reminderCard
                    buddyCard
                    if let errorMessage {
                        Text(verbatim: errorMessage)
                            .font(.haraka.subheadline)
                            .foregroundStyle(.alert)
                            .accessibilityIdentifier("newGoal.error")
                    }
                }
                .frame(maxWidth: Size.controlMaxWidth)
                .frame(maxWidth: .infinity)
                .screenMargins()
                .padding(.vertical, Spacing.small)
            }
            .background(.appBackground)
            .navigationTitle(habit == nil ? "New Goal" : "Edit Goal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if hasChanges { isConfirmingDiscard = true } else { dismiss() }
                    }
                    .accessibilityIdentifier("newGoal.cancel")
                    .confirmationDialog("Discard your changes?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                        Button("Discard", role: .destructive) { dismiss() }
                        Button("Keep Editing", role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(habit == nil ? "Add" : "Save") { save() }
                        .disabled(isSaving)
                        .accessibilityIdentifier("newGoal.save")
                }
            }
        }
        .interactiveDismissDisabled(hasChanges)
        .onChange(of: draft) { errorMessage = nil }
    }

    private func label(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.haraka.subheadline.weight(.semibold))
            .foregroundStyle(.textSecondary)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Goal type

    private var typeTiles: some View {
        LazyVGrid(
            // Two wider tiles per row at accessibility sizes, so names like "Custom" fit.
            columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.tileGap), count: typeSize.isAccessibilitySize ? 2 : 3),
            spacing: Spacing.tileGap
        ) {
            ForEach(HabitKind.allCases) { kind in
                let isSelected = draft.kind == kind
                Button {
                    guard !isSelected else { return }
                    draft.kind = kind
                    draft.target = kind.defaultTarget
                    // A bedtime reminder is no use in the morning.
                    draft.reminder = kind == .sleep ? HabitReminder(hour: 22, minute: 30) : HabitReminder(hour: 9, minute: 0)
                } label: {
                    VStack(spacing: Spacing.small) {
                        Image(symbol: kind.symbol)
                            .font(.title3)
                            .foregroundStyle(isSelected ? .igniteStrong : .textPrimary)
                        Text(kind.title)
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .padding(Spacing.small)
                    .frame(maxWidth: .infinity, minHeight: Size.statTileHeight)
                    .background(isSelected ? Color.igniteTint : .surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                            .strokeBorder(isSelected ? Color.igniteStrong : .border, lineWidth: isSelected ? 2 : 1)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(HarakaPressStyle())
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("newGoal.type.\(kind.rawValue)")
            }
        }
    }

    private var nameField: some View {
        HarakaCard {
            TextField("Name, e.g. Read 10 pages", text: $draft.name)
                .font(.haraka.body)
                .submitLabel(.done)
                .onChange(of: draft.name) { _, name in
                    if name.count > 40 { draft.name = String(name.prefix(40)) }
                }
                .accessibilityIdentifier("newGoal.name")
        }
    }

    // MARK: Target

    private var targetCard: some View {
        HarakaCard {
            // The title sits above the stepper at accessibility sizes, so neither is split mid-word.
            AccessibleRow(spacing: Spacing.small) {
                Text("Target")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: Spacing.small) {
                    stepButton("Less", .less, change: -draft.kind.targetStep)
                    Text(verbatim: HabitFormat.amount(draft.target, draft.kind))
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .harakaAnimation(Motion.quick, value: draft.target)
                        .frame(minWidth: 96)
                        .accessibilityIdentifier("newGoal.target")
                    stepButton("More", .add, change: draft.kind.targetStep)
                }
            }
        }
    }

    private func stepButton(_ title: LocalizedStringKey, _ symbol: AppSymbol, change: Int) -> some View {
        let target = draft.target + change
        return Button {
            draft.target = target
        } label: {
            Image(symbol: symbol)
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)
                .frame(width: Size.minTouchTarget, height: Size.minTouchTarget)
                .background(.border, in: .circle)
        }
        .buttonStyle(HarakaPressStyle())
        .buttonRepeatBehavior(.enabled)
        .disabled(!draft.kind.targetRange.contains(target))
        .opacity(draft.kind.targetRange.contains(target) ? 1 : 0.4)
        .accessibilityLabel(title)
        .accessibilityIdentifier(change < 0 ? "newGoal.less" : "newGoal.more")
    }

    // MARK: Repeat

    private var repeatControl: some View {
        VStack(spacing: Spacing.cardGap) {
            Picker("Repeat", selection: $repeats) {
                ForEach(Repeat.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("newGoal.repeat")
            .onChange(of: repeats) { _, repeats in
                switch repeats {
                case .everyDay: draft.weekdays = HabitMath.everyDay
                case .weekdays: draft.weekdays = HabitMath.workdays()
                case .custom: break
                }
            }

            if repeats == .custom {
                HStack(spacing: Spacing.xSmall) {
                    ForEach(HabitFormat.orderedWeekdays(), id: \.self) { weekday in
                        let isOn = draft.weekdays.contains(weekday)
                        Button {
                            if isOn { draft.weekdays.remove(weekday) } else { draft.weekdays.insert(weekday) }
                        } label: {
                            Text(verbatim: Calendar.current.veryShortWeekdaySymbols[weekday - 1])
                                .font(.haraka.pill)
                                .foregroundStyle(isOn ? .surface : .textPrimary)
                                .frame(maxWidth: .infinity, minHeight: Size.minTouchTarget)
                                .background(isOn ? Color.textPrimary : .border, in: .circle)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Calendar.current.weekdaySymbols[weekday - 1])
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                        .accessibilityIdentifier("newGoal.day.\(weekday)")
                    }
                }
            }
        }
    }

    // MARK: Reminder and buddy

    private var reminderCard: some View {
        HarakaCard {
            VStack(spacing: Spacing.cardGap) {
                Toggle(isOn: $draft.hasReminder) {
                    toggleLabel(
                        .notifications,
                        draft.kind == .sleep ? "Bedtime reminder" : "Reminder",
                        Text("A notification on the days it repeats")
                    )
                }
                .accessibilityIdentifier("newGoal.reminder")
                if draft.hasReminder {
                    DatePicker("Time", selection: reminderTime, displayedComponents: .hourAndMinute)
                        .font(.haraka.body)
                        .accessibilityIdentifier("newGoal.reminderTime")
                }
            }
            .tint(.success)
        }
    }

    /// The reminder's hour and minute as a date, which is what `DatePicker` edits.
    private var reminderTime: Binding<Date> {
        Binding {
            Calendar.current.date(
                bySettingHour: draft.reminder.hour, minute: draft.reminder.minute, second: 0, of: .now
            ) ?? .now
        } set: { date in
            let time = Calendar.current.dateComponents([.hour, .minute], from: date)
            draft.reminder = HabitReminder(hour: time.hour ?? 9, minute: time.minute ?? 0)
        }
    }

    private var buddyCard: some View {
        HarakaCard {
            Toggle(isOn: $draft.isShared) {
                toggleLabel(
                    .community, "Share with my buddy",
                    store.buddy.map { Text("\($0.name) will see your progress") } ?? Text("Choose a buddy in Habits first")
                )
            }
            .tint(.success)
            .disabled(store.buddy == nil)
            .accessibilityIdentifier("newGoal.share")
        }
    }

    private func toggleLabel(_ symbol: AppSymbol, _ title: LocalizedStringKey, _ subtitle: Text) -> some View {
        HStack(spacing: Spacing.cardGap) {
            Image(symbol: symbol)
                .foregroundStyle(.textPrimary)
                .frame(width: Size.iconCircle, height: Size.iconCircle)
                .background(.border, in: .rect(cornerRadius: Radius.small, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                subtitle
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            }
        }
    }

    private func save() {
        isSaving = true
        Task {
            do {
                if let habit {
                    try await store.update(habit, with: draft)
                } else {
                    try await store.add(draft)
                }
                dismiss()
            } catch let error as HabitError {
                errorMessage = error.localizedDescription
            } catch {
                errorMessage = String(localized: "Your goal couldn't be saved. Check your internet connection and try again.")
            }
            isSaving = false
        }
    }
}

#Preview {
    NewGoalSheet().habitPreviewStores()
}

#Preview("Dark") {
    NewGoalSheet().habitPreviewStores().preferredColorScheme(.dark)
}
