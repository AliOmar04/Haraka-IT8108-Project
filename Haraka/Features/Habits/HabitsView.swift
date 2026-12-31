import SwiftUI

/// Screen 6.1 Habits & Goals · Goals, Habits & Achievements · Owner: Mohammed. Opened from Home.
///
/// Today's habits with one-tap logging, the week at a glance, the mood check-in and the
/// accountability buddy. Water, sleep, steps, mindful minutes and mood go into the same record as
/// Quick Log (`WellnessStore`), so logging in either place shows in both.
struct HabitsView: View {
    @Environment(HabitStore.self) private var store
    @Environment(WellnessStore.self) private var wellness
    @Environment(ChatStore.self) private var chat
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// What Undo reverses: the last wellness entry, or a count.
    private enum LoggedAction: Equatable {
        case wellness(QuickLogEntry.ID)
        case count(Habit.ID, amount: Int)
    }

    @State private var selectedDay = Date.now
    @State private var isAddingGoal = false
    @State private var isChoosingBuddy = false
    @State private var isAskingSleep = false
    @State private var isLogging = false
    @State private var isNudgeSent = false
    @State private var lastAction: LoggedAction?
    @State private var errorMessage: LocalizedStringResource?

    private var isToday: Bool { Calendar.current.isDate(selectedDay, inSameDayAs: store.now) }

    var body: some View {
        @Bindable var store = store
        ScrollView {
            content
                .screenMargins()
                .padding(.vertical, Spacing.small)
        }
        .clearsFloatingTabBar()
        .background(.appBackground)
        .navigationTitle("Habits")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    WellbeingHistoryView()
                } label: {
                    Label("Mood and weight history", symbol: .overview)
                }
                .accessibilityIdentifier("habits.history")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isAddingGoal = true
                } label: {
                    Label("New Goal", symbol: .add)
                }
                .accessibilityIdentifier("habits.add")
            }
        }
        .safeAreaInset(edge: .bottom) { undoBar }
        .sensoryFeedback(.success, trigger: lastAction) { _, new in new != nil }
        .task {
            if !store.hasLoaded { await store.load() } else { await store.refreshBuddy() }
            if !wellness.hasLoaded { await wellness.load() }
        }
        .sheet(isPresented: $isAddingGoal) { NewGoalSheet() }
        .sheet(isPresented: $isChoosingBuddy) { BuddyPicker() }
        .confirmationDialog("How long did you sleep last night?", isPresented: $isAskingSleep, titleVisibility: .visible) {
            ForEach(Array(stride(from: 300, through: 540, by: 30)), id: \.self) { minutes in
                Button(HomeFormat.sleep(minutes)) { log(.sleep(minutes: minutes)) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert(
            Text("Something went wrong"),
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            if let errorMessage { Text(errorMessage) }
        }
        .alert("Notifications are off", isPresented: $store.areNotificationsOff) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your goal is saved, but its reminder can't arrive. Turn on notifications for Haraka in the Settings app.")
        }
    }

    @ViewBuilder
    private var content: some View {
        if !store.hasLoaded {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.top, Spacing.cardGap * 3)
        } else if store.didFailToLoad {
            ContentUnavailableView {
                Label("Couldn't load your habits", symbol: .habits)
            } description: {
                Text("Check your internet connection and try again.")
            } actions: {
                Button("Try Again") { Task { await store.load() } }
            }
        } else {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                AdaptiveColumns {
                    pills
                    WeekStrip(
                        days: HabitMath.week(of: store.now), today: store.now,
                        selection: $selectedDay, progress: store.progress
                    )
                    habitList
                    notDueList
                    pausedList
                } trailing: {
                    moodCard
                    buddyCard
                    Text("Your streak grows on every day you complete at least one habit. Days off and paused goals don't break it.")
                        .font(.haraka.caption)
                        .foregroundStyle(.textSecondary)
                        .accessibilityIdentifier("habits.streakRule")
                }
                // iPad: the mood and weight charts from the history screen, where there is room.
                if sizeClass == .regular {
                    AdaptiveColumns {
                        MoodHistoryCard()
                    } trailing: {
                        WeightHistoryCard()
                    }
                }
            }
        }
    }

    // MARK: Streak and progress

    private var pills: some View {
        let progress = store.progress(on: store.now)
        // Stacks at accessibility sizes so the pills don't break words.
        return AccessibleRow(spacing: Spacing.small) {
            Label("\(store.streak.current)-day streak", symbol: .move)
                .foregroundStyle(.surface)
                .padding(.horizontal, Spacing.cardGap)
                .frame(minHeight: Size.pillHeight)
                .background(.textPrimary, in: .capsule)
                .accessibilityIdentifier("habits.streak")
            Text("\(progress.done) of \(progress.total) habits today")
                .foregroundStyle(.textPrimary)
                .padding(.horizontal, Spacing.cardGap)
                .frame(minHeight: Size.pillHeight)
                .background(.border, in: .capsule)
                .accessibilityIdentifier("habits.progress")
        }
        .font(.haraka.pill)
    }

    // MARK: Habits

    @ViewBuilder
    private var habitList: some View {
        let habits = store.due(on: selectedDay)
        let hasNoGoals = store.active.isEmpty && store.paused.isEmpty
        if habits.isEmpty {
            HarakaCard {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    Text(hasNoGoals ? "No goals yet" : "Nothing due on this day")
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    Text(hasNoGoals
                        ? "Add a goal such as 8 glasses of water a day, and tick it off here."
                        : "Enjoy your day off. It doesn't break your streak.")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                    if hasNoGoals {
                        PillButton("New Goal", style: .emphasized) { isAddingGoal = true }
                            .accessibilityIdentifier("habits.empty.add")
                    }
                }
            }
        } else {
            HarakaCard(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(habits) { habit in
                        if habit.id != habits.first?.id {
                            Divider().padding(.leading, Spacing.cardPadding + Size.iconCircle + Spacing.cardGap)
                        }
                        row(habit)
                    }
                }
            }
        }
    }

    private func value(of habit: Habit) -> Int {
        habit.kind.value(in: wellness.today) ?? habit.counts[store.todayKey] ?? 0
    }

    private func row(_ habit: Habit) -> some View {
        let title = HabitFormat.title(habit)
        let isDone = store.isDone(habit, on: selectedDay)
        return HStack(spacing: Spacing.small) {
            NavigationLink {
                HabitDetailView(habitID: habit.id)
            } label: {
                HStack(spacing: Spacing.cardGap) {
                    HabitIcon(kind: habit.kind)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: title)
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        Group {
                            if isToday {
                                Text(verbatim: HabitFormat.progress(value(of: habit), of: habit.target, habit.kind))
                            } else {
                                Text(isDone ? "Done" : "Not done")
                            }
                        }
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows its history, and edit, pause and delete")
            .accessibilityIdentifier("habits.row.\(habit.kind.rawValue)")

            if isDone {
                Image(symbol: .confirmed)
                    .font(.title2)
                    .foregroundStyle(.success)
                    .frame(minWidth: Size.minTouchTarget, minHeight: Size.minTouchTarget)
                    .accessibilityLabel("Done")
                    .accessibilityIdentifier("habits.done.\(habit.kind.rawValue)")
            } else if isToday {
                PillButton(quickActionTitle(habit), style: .emphasized) { quickLog(habit) }
                    .disabled(isLogging)
                    .accessibilityLabel("Log \(title)")
                    .accessibilityIdentifier("habits.log.\(habit.kind.rawValue)")
            }
        }
        .padding(.horizontal, Spacing.cardPadding)
        .padding(.vertical, Spacing.small)
    }

    private func quickActionTitle(_ habit: Habit) -> LocalizedStringKey {
        switch habit.kind {
        case .water, .eating: "+1"
        case .custom: habit.target == 1 ? "Done" : "+1"
        case .sleep: "Log"
        case .steps: "+1,000"
        case .mindful: "+5 min"
        }
    }

    /// Goals with a day off today stay in reach, so they can be opened, edited and deleted.
    @ViewBuilder
    private var notDueList: some View {
        if isToday, !store.notDueToday.isEmpty {
            otherGoals("Not due today", store.notDueToday, identifier: "habits.notDue") { habit in
                Text(verbatim: HabitFormat.days(habit.weekdays))
            }
        }
    }

    @ViewBuilder
    private var pausedList: some View {
        if isToday, !store.paused.isEmpty {
            otherGoals("Paused", store.paused, identifier: "habits.paused") { _ in
                Text("On hold. Open it to start again.")
            }
        }
    }

    /// A titled list of goals that can't be logged now. Each one opens its details.
    @ViewBuilder
    private func otherGoals(
        _ title: LocalizedStringKey, _ habits: [Habit], identifier: String, subtitle: @escaping (Habit) -> Text
    ) -> some View {
        Text(title)
            .font(.haraka.subheadline.weight(.semibold))
            .foregroundStyle(.textSecondary)
            .accessibilityAddTraits(.isHeader)
        ForEach(habits) { habit in
            NavigationLink {
                HabitDetailView(habitID: habit.id)
            } label: {
                IconRowCard(
                    symbol: habit.kind.symbol, tint: .textSecondary,
                    title: Text(verbatim: HabitFormat.title(habit)), subtitle: subtitle(habit)
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("\(identifier).\(habit.kind.rawValue)")
        }
    }

    // MARK: Mood

    private var moodCard: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                Text("How are you feeling today?")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 0) {
                    ForEach(Mood.allCases) { mood in
                        let isSelected = wellness.today.mood == mood
                        Button {
                            log(.mood(mood))
                        } label: {
                            VStack(spacing: Spacing.xSmall) {
                                MoodFace(mood: mood, isSelected: isSelected)
                                Text(mood.title)
                                    .font(.haraka.caption)
                                    .foregroundStyle(isSelected ? .textPrimary : .textSecondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(.rect)
                        }
                        .buttonStyle(HarakaPressStyle())
                        .disabled(isLogging)
                        .accessibilityLabel(Text(mood.title))
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                        .accessibilityIdentifier("habits.mood.\(mood.rawValue)")
                    }
                }
            }
        }
    }

    // MARK: Buddy

    private var buddyCard: some View {
        HarakaCard {
            HStack(spacing: Spacing.cardGap) {
                Button {
                    isChoosingBuddy = true
                } label: {
                    HStack(spacing: Spacing.cardGap) {
                        Image(symbol: .community)
                            .foregroundStyle(.igniteStrong)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            if let buddy = store.buddy {
                                Text("Accountability buddy: \(buddy.name)")
                                    .font(.haraka.headline)
                                    .foregroundStyle(.textPrimary)
                                buddyStatus
                            } else {
                                Text("Accountability buddy")
                                    .font(.haraka.headline)
                                    .foregroundStyle(.textPrimary)
                                Text("Choose someone to keep you going")
                            }
                        }
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Chooses or changes your buddy")
                .accessibilityIdentifier("habits.buddy")

                if let buddy = store.buddy {
                    ConfirmPillButton("Nudge", confirmedTitle: "Sent", isConfirmed: $isNudgeSent) { nudge(buddy) }
                        .accessibilityIdentifier("habits.nudge")
                } else {
                    DisclosureIndicator()
                }
            }
        }
    }

    private var buddyStatus: Text {
        if let progress = store.buddyProgress {
            Text("Completed \(progress.done) of \(progress.total) shared habits today")
        } else {
            Text("Hasn't shared any progress today")
        }
    }

    // MARK: Actions

    private func quickLog(_ habit: Habit) {
        switch habit.kind {
        case .water: log(.water(glasses: 1))
        case .steps: log(.steps(1_000))
        case .mindful: log(.mindful(minutes: 5))
        case .sleep: isAskingSleep = true
        case .eating, .custom:
            Task {
                do {
                    try await store.count(habit, by: 1)
                    lastAction = .count(habit.id, amount: 1)
                } catch { failedToSave() }
            }
        }
    }

    private func log(_ kind: QuickLogEntry.Kind) {
        isLogging = true
        Task {
            let entry = QuickLogEntry(kind: kind)
            do {
                try await wellness.log(entry)
                lastAction = .wellness(entry.id)
            } catch { failedToSave() }
            isLogging = false
        }
    }

    private func undo(_ action: LoggedAction) {
        Task {
            do {
                switch action {
                case .wellness: try await wellness.undoLastLog()
                case .count(let id, let amount):
                    if let habit = store.habit(id: id) { try await store.count(habit, by: -amount) }
                }
                lastAction = nil
            } catch { failedToSave() }
        }
    }

    /// Sends the buddy a message in their chat with the member.
    private func nudge(_ buddy: HabitBuddy) {
        Task {
            do {
                try await chat.send(
                    String(localized: "Time for today's habits! You can do it 💪"),
                    to: ChatPerson(id: buddy.id, name: buddy.name, role: nil)
                )
                isNudgeSent = true
            } catch {
                errorMessage = "Your nudge couldn't be sent. Check your internet connection and try again."
            }
        }
    }

    private func failedToSave() {
        errorMessage = "Your entry couldn't be saved. Check your internet connection and try again."
    }

    /// "Logged" with Undo, for a few seconds after a tap.
    @ViewBuilder
    private var undoBar: some View {
        if let action = lastAction {
            HStack {
                Text("Logged")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Undo") { undo(action) }
                    .fontWeight(.bold)
                    .frame(minWidth: Size.minTouchTarget, minHeight: Size.minTouchTarget)
                    .accessibilityIdentifier("habits.undo")
            }
            .font(.haraka.subheadline.weight(.semibold))
            .foregroundStyle(.surface)
            .buttonStyle(.plain)
            .padding(.horizontal, Spacing.cardPadding)
            .background(.textPrimary, in: .rect(cornerRadius: Radius.card, style: .continuous))
            // Beside the floating Quick Log button, not under it.
            .padding(.trailing, Size.quickLogButton + Spacing.small)
            .screenMargins()
            .padding(.bottom, Spacing.small)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: action) {
                try? await Task.sleep(for: .seconds(4))
                if !Task.isCancelled { lastAction = nil }
            }
        }
    }
}

/// Chooses the accountability buddy from the app's members, found by name like in New Chat.
private struct BuddyPicker: View {
    @Environment(HabitStore.self) private var store
    @Environment(ChatStore.self) private var chat
    @Environment(\.dismiss) private var dismiss

    @State private var search = ""
    @State private var people: [ChatPerson] = []
    @State private var didFail = false

    var body: some View {
        NavigationStack {
            List {
                if let buddy = store.buddy {
                    Section {
                        LabeledContent("Your buddy", value: buddy.name)
                        Button("Remove \(buddy.name)", role: .destructive) { choose(nil) }
                            .accessibilityIdentifier("buddy.remove")
                    } footer: {
                        Text("\(buddy.name) will stop seeing your shared goals.")
                    }
                }
                Section {
                    ForEach(people) { person in
                        Button {
                            choose(HabitBuddy(id: person.id, name: person.name))
                        } label: {
                            Text(verbatim: person.name).foregroundStyle(.textPrimary)
                        }
                        .accessibilityIdentifier("buddy.person.\(person.name)")
                    }
                } footer: {
                    Text("Search for a member by the start of their name. Your buddy only sees how many of the goals you share are done today.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(.appBackground)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search by name")
            .navigationTitle("Accountability Buddy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            // Waits a moment after the last key press, and is cancelled by the next one.
            .task(id: search) {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                do {
                    let found = try await chat.searchPeople(search)
                    if !Task.isCancelled { people = found.filter { $0.id != store.buddy?.id } }
                } catch { didFail = true }
            }
            .alert("Something went wrong", isPresented: $didFail) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Check your internet connection and try again.")
            }
        }
    }

    private func choose(_ buddy: HabitBuddy?) {
        Task {
            do {
                try await store.chooseBuddy(buddy)
                dismiss()
            } catch { didFail = true }
        }
    }
}

#Preview {
    NavigationStack { HabitsView() }
        .habitPreviewStores()
}

#Preview("Dark") {
    NavigationStack { HabitsView() }
        .habitPreviewStores()
        .preferredColorScheme(.dark)
}

extension View {
    /// The stores the habit and achievement screens read, for previews.
    func habitPreviewStores() -> some View {
        environment(HabitStore())
            .environment(WellnessStore())
            .environment(ChatStore())
            .environment(CommunityStore())
            .environment(WorkoutStore())
            .environment(AchievementStore())
    }
}
