import SwiftUI

/// Quick Log sheet — Screen 3.3 · Feature 3 · Owner: Naser.
/// Presented from every Member tab by the `+` button in `MemberTabView`.
///
/// The fastest way to log anything: six large, colour-coded tiles (each in its pillar's colour),
/// a typed or dictated sentence, and one-tap "Log again" for recent entries. Logging keeps the
/// sheet open and shows a toast with Undo, so mistakes are easy to fix.
struct QuickLogSheet: View {
    @Environment(WellnessStore.self) private var store
    @Environment(WorkoutStore.self) private var workoutStore
    @Environment(NutritionStore.self) private var nutritionStore
    @Environment(\.dismiss) private var dismiss

    @State private var typedEntry = ""
    /// Why the typed sentence couldn't be logged, shown under the field.
    @State private var typedProblem: QuickLogParser.Reading?
    @State private var isAskingMood = false
    @State private var isAskingSleep = false
    /// Meal Scan and food search (Screens 7.2 and 7.3), opened by the Meal tile.
    @State private var isLoggingMeal = false
    @State private var didFailToOpenDiary = false
    @State private var destination: QuickLogDestination?
    /// The workout started from the Workout tile (Feature 4's Active Workout flow).
    @State private var activeWorkout: WorkoutPlan?
    @State private var errorMessage: LocalizedStringResource?
    /// The tile that was just used. It shows a green tick for a moment, so Water, Mood and Sleep
    /// are acknowledged on the tile itself, not only in the toast.
    @State private var confirmedTile: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.cardGap) {
                    tiles
                    typedField
                    logAgain
                }
                .screenMargins()
                .padding(.vertical, Spacing.small)
            }
            .background(.appBackground)
            .safeAreaInset(edge: .bottom) {
                toast
            }
            // The toast springs up with a little bounce and a success tap you can feel.
            .animation(.spring(duration: 0.5, bounce: 0.35), value: store.lastLogged?.id)
            .sensoryFeedback(.success, trigger: store.lastLogged?.id) { _, new in new != nil }
            .navigationTitle("Quick Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .accessibilityIdentifier("quickLog.cancel")
                }
            }
            .navigationDestination(item: $destination) { destination in
                destination.screen
            }
        }
        .task {
            if !store.hasLoaded { await store.load() }
            if !workoutStore.hasLoaded { await workoutStore.load() }
            // Ready before the Meal tile is tapped.
            if !nutritionStore.isLoaded(.now) { await nutritionStore.load() }
        }
        .onAppear {
            // A toast from an earlier visit shouldn't come back.
            store.clearLastLogged()
        }
        .sensoryFeedback(.success, trigger: store.lastLogged?.id)
        .confirmationDialog("How do you feel?", isPresented: $isAskingMood, titleVisibility: .visible) {
            ForEach(Mood.allCases.reversed()) { mood in
                Button {
                    log(.mood(mood))
                } label: {
                    Text(mood.title)
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $isAskingSleep) {
            // Opens on last night's sleep if it's already logged, otherwise on the member's target.
            SleepDurationSheet(
                startingAt: store.today.sleepMinutes > 0 ? store.today.sleepMinutes : store.targets.sleepMinutes
            ) { minutes in
                log(.sleep(minutes: minutes))
            }
        }
        .sheet(isPresented: $isLoggingMeal) {
            NutritionLoggingView(
                store: nutritionStore, date: .now, slot: .suggested(ramadan: nutritionStore.ramadan),
                startsWithScan: true, onSave: { confirm(tile: "meal") }
            )
        }
        .alert("Couldn't open your diary", isPresented: $didFailToOpenDiary) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check your internet connection and try again.")
        }
        .fullScreenCover(item: $activeWorkout, onDismiss: { dismiss() }) { plan in
            ActiveWorkoutFlow(plan: plan)
        }
        .alert(
            Text("Couldn't save"),
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            if let errorMessage { Text(errorMessage) }
        }
    }

    // MARK: Tiles

    private var tiles: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.tileGap), count: 3),
            spacing: Spacing.tileGap
        ) {
            tile("water", .water, "Water", "+1 glass", tint: Pillar.mind) { log(.water(glasses: 1)) }
            tile("meal", .camera, "Meal", "Scan or search", tint: Pillar.eat) { openMealLogging() }
            tile("workout", .train, "Workout", "Start now", tint: Pillar.move) { startWorkout() }
            tile("mood", .mind, "Mood", "How do you feel?", tint: Pillar.mind) { isAskingMood = true }
            tile("sleep", .rest, "Sleep", "Last night", tint: Pillar.rest) { isAskingSleep = true }
            tile("askAI", .aiPlan, "Ask AI", "Haraka AI", tint: Pillar.rest) { destination = .aiCoach }
        }
    }

    private func tile(
        _ id: String,
        _ symbol: AppSymbol,
        _ title: LocalizedStringKey,
        _ subtitle: LocalizedStringKey,
        tint pillar: Pillar,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: Spacing.small) {
                ZStack {
                    if confirmedTile == id {
                        SuccessCheckmark(tint: .mintStrong, size: 26)
                            .transition(.scale(scale: 0.5).combined(with: .opacity))
                    } else {
                        Image(symbol: symbol)
                            .font(.title3)
                            .foregroundStyle(pillar.strong)
                            .transition(.scale(scale: 0.5).combined(with: .opacity))
                    }
                }
                .frame(width: Size.iconCircle + 8, height: Size.iconCircle + 8)
                .background(confirmedTile == id ? Color.mintTint : pillar.tint, in: .circle)
                .harakaSuccessPulse(trigger: confirmedTile == id)
                .accessibilityHidden(true)
                Text(title)
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                Text(subtitle)
                    .font(.haraka.caption)
                    .foregroundStyle(.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.vertical, Spacing.cardGap)
            .padding(.horizontal, Spacing.xSmall)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(.border)
            }
            .contentShape(.rect)
        }
        // The tile shrinks and springs back with a light tap, so every log feels acknowledged.
        .buttonStyle(HarakaPressStyle())
        .harakaAnimation(Motion.celebrate, value: confirmedTile)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("quickLog.tile.\(id)")
    }

    // MARK: Typed or dictated entry

    private var typedField: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            TextField("Or just say it: “I drank 2 glasses”", text: $typedEntry)
                .font(.haraka.body)
                .submitLabel(.done)
                .padding(.horizontal, Spacing.cardGap)
                .frame(minHeight: Size.minTouchTarget)
                .background(.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .strokeBorder(.border)
                }
                .onSubmit(logTypedEntry)
                .onChange(of: typedEntry) { typedProblem = nil }
                .accessibilityIdentifier("quickLog.say")

            if let typedProblem {
                hint(for: typedProblem)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.alert)
                    .accessibilityIdentifier("quickLog.say.hint")
            }
        }
    }

    private func hint(for problem: QuickLogParser.Reading) -> Text {
        switch problem {
        case .moreThanOne:
            Text("Please log one thing at a time, such as “ran 2 km”.")
        case .meal:
            Text("Use the Meal button above for food and drinks, so the calories are counted.")
        case .entry, .unknown:
            Text("Try “2 glasses of water”, “slept 7 hours”, “walked 20 minutes”, “ran 2 km” or “feeling great”.")
        }
    }

    private func logTypedEntry() {
        guard !typedEntry.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let reading = QuickLogParser.read(typedEntry)
        guard case .entry(let kind) = reading else {
            typedProblem = reading
            return
        }
        typedEntry = ""
        log(kind)
    }

    // MARK: Log again

    @ViewBuilder
    private var logAgain: some View {
        if !store.context.logAgain.isEmpty {
            Text("Log again")
                .font(.haraka.subheadline.weight(.semibold))
                .foregroundStyle(.textSecondary)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Spacing.xSmall)

            VStack(spacing: 0) {
                ForEach(Array(store.context.logAgain.enumerated()), id: \.element.id) { index, entry in
                    if index > 0 {
                        Divider().padding(.leading, Spacing.cardPadding + Size.iconCircle + Spacing.cardGap)
                    }
                    logAgainRow(entry, index: index)
                }
            }
            .background(.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(.border)
            }
        }
    }

    private func logAgainRow(_ entry: QuickLogEntry, index: Int) -> some View {
        HStack(spacing: Spacing.cardGap) {
            Image(symbol: entry.pillar.icon)
                .foregroundStyle(entry.pillar.strong)
                .frame(width: Size.iconCircle, height: Size.iconCircle)
                .background(entry.pillar.tint, in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                logAgainTitle(entry)
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                logAgainSubtitle(entry)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            // Turns into a green "Added" for a moment, so the tap is clearly acknowledged.
            ConfirmPillButton("+ Add", confirmedTitle: "Added") {
                // A fresh copy, so each log gets its own toast and Undo.
                log(entry.kind)
            }
            .accessibilityLabel(Text("Add \(logAgainTitle(entry))"))
            .accessibilityIdentifier("quickLog.logAgain.\(index)")
        }
        .padding(.horizontal, Spacing.cardPadding)
        .padding(.vertical, Spacing.small)
    }

    private func logAgainTitle(_ entry: QuickLogEntry) -> Text {
        switch entry.kind {
        case .food(let name, _, _), .walk(let name, _, _):
            Text(verbatim: name)
        case .water(let glasses):
            Text("Water · \(glasses) glasses")
        case .sleep(let minutes):
            Text("Sleep · \(HomeFormat.sleep(minutes))")
        case .mood(let mood):
            Text("Mood · \(Text(mood.title))")
        case .mindful(let minutes):
            Text("Mindful · \(minutes) min")
        case .steps(let steps):
            Text("\(HomeFormat.count(steps)) steps")
        }
    }

    private func logAgainSubtitle(_ entry: QuickLogEntry) -> Text {
        switch entry.kind {
        case .food(_, let calories, _):
            Text("Snack · \(calories) kcal")
        case .walk(_, _, let steps):
            Text("Move · \(HomeFormat.count(steps)) steps")
        default:
            Text(entry.pillar.title)
        }
    }

    // MARK: Toast

    @ViewBuilder
    private var toast: some View {
        if let entry = store.lastLogged {
            HStack(spacing: Spacing.small) {
                // The tick draws itself, so a log feels confirmed. `id` replays it for every new entry.
                SuccessCheckmark(tint: .mintBase)
                    .id(entry.id)
                HomeFormat.logged(entry, today: store.today, targets: store.targets)
                    .font(.haraka.subheadline.weight(.semibold))
                    .foregroundStyle(.surface)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("quickLog.toast")
                Button {
                    Task {
                        do { try await store.undoLastLog() } catch { errorMessage = "Your last entry couldn't be undone. Try again." }
                    }
                } label: {
                    Label("Undo", symbol: .undo)
                        .labelStyle(.titleOnly)
                        .font(.haraka.subheadline.weight(.bold))
                        .foregroundStyle(.surface)
                        .frame(minWidth: Size.minTouchTarget, minHeight: Size.minTouchTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("quickLog.undo")
            }
            .padding(.horizontal, Spacing.cardPadding)
            .padding(.vertical, Spacing.xSmall)
            .background(.textPrimary, in: .rect(cornerRadius: Radius.card, style: .continuous))
            .screenMargins()
            .padding(.bottom, Spacing.small)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            // Hides itself after a few seconds, unless a newer entry replaced it.
            .task(id: entry.id) {
                try? await Task.sleep(for: .seconds(4))
                if store.lastLogged?.id == entry.id {
                    store.clearLastLogged()
                }
            }
        }
    }

    // MARK: Actions

    private func log(_ kind: QuickLogEntry.Kind) {
        Task {
            do {
                try await store.log(QuickLogEntry(kind: kind))
                if let tile = tileID(for: kind) { confirm(tile: tile) }
            } catch {
                errorMessage = "Your entry couldn't be saved. Try again."
            }
        }
    }

    /// The tile that matches what was just logged, if there is one.
    private func tileID(for kind: QuickLogEntry.Kind) -> String? {
        switch kind {
        case .water: "water"
        case .mood: "mood"
        case .sleep: "sleep"
        default: nil
        }
    }

    /// Shows the green tick on a tile for a moment.
    private func confirm(tile id: String) {
        confirmedTile = id
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            if confirmedTile == id { confirmedTile = nil }
        }
    }

    /// Opens Meal Scan. A meal can only be saved once the diary has loaded, so this waits for it.
    private func openMealLogging() {
        Task {
            if !nutritionStore.isLoaded(.now) { await nutritionStore.load() }
            if nutritionStore.isLoaded(.now) {
                isLoggingMeal = true
            } else {
                didFailToOpenDiary = true
            }
        }
    }

    /// Starts the member's next program workout, or a strength workout if they have no program.
    private func startWorkout() {
        activeWorkout = workoutStore.program?.nextWorkout ?? workoutStore.quickStart(.strength)
    }
}

/// Screens pushed inside the Quick Log sheet.
enum QuickLogDestination: Hashable, Identifiable {
    /// Screen 2.1 AI Coach Chat (Feature 2).
    case aiCoach

    var id: Self { self }

    @ViewBuilder
    var screen: some View {
        switch self {
        case .aiCoach:
            HomeDestination.aiCoach.screen
        }
    }
}

#Preview {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            QuickLogSheet()
        }
        .environment(WellnessStore())
        .environment(HarakaAIStore())
        .environment(WorkoutStore())
        .environment(NutritionStore())
}
