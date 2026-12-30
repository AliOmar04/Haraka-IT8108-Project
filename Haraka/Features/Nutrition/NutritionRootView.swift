import SwiftUI

/// Nutrition Diary (Screen 7.1): the day's calories and macros against the member's targets, and the
/// foods logged for each meal. Tap a food to change its servings or meal.
struct NutritionRootView: View {
    @Environment(NutritionStore.self) private var store
    @Environment(MemberAdvisorStore.self) private var advisorStore

    @State private var date = Date.now
    @State private var logging: LoggingRoute?
    @State private var slotToSave: NutritionMealSlot?
    @State private var mealName = ""
    @State private var confirmation: String?
    @State private var entryToEdit: NutritionEntry?
    @State private var editsTargets = false
    @State private var saveFailed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private enum LoggingRoute: Identifiable {
        case search(NutritionMealSlot), scan(NutritionMealSlot), custom(NutritionMealSlot)
        var id: String {
            switch self {
            case .search: "search"
            case .scan: "scan"
            case .custom: "custom"
            }
        }
    }

    private var suggestedSlot: NutritionMealSlot { .suggested(ramadan: store.ramadan) }
    private var entries: [NutritionEntry] { store.entries(on: date) }
    private var visibleSlots: [NutritionMealSlot] {
        let current = NutritionMealSlot.slots(ramadan: store.ramadan)
        return current + NutritionMealSlot.allCases.filter { slot in
            !current.contains(slot) && entries.contains { $0.slot == slot }
        }
    }

    var body: some View {
        ScrollView {
            diary
            .screenMargins()
            .padding(.vertical, Spacing.cardGap)
        }
        .background(.appBackground)
        .clearsFloatingTabBar()
        .navigationTitle("Nutrition")
        .task(id: date) {
            if !store.isLoaded(date) { await store.load(showing: date) }
        }
        // Each time the tab opens, because the advisor can send something at any moment.
        .task { await advisorStore.load() }
        .refreshable {
            await store.load(showing: date)
            await advisorStore.load()
        }
        .sheet(item: $entryToEdit) { EditNutritionEntryView(entry: $0) }
        .sheet(isPresented: $editsTargets) { NutritionTargetsView() }
        .saveFailedAlert(isPresented: $saveFailed)
        .sheet(item: $logging) { route in
            switch route {
            case .search(let slot):
                NutritionLoggingView(store: store, date: date, slot: slot, startsWithScan: false, onSave: didSave)
            case .scan(let slot):
                NutritionLoggingView(store: store, date: date, slot: slot, startsWithScan: true, onSave: didSave)
            case .custom(let slot):
                NutritionLoggingView(store: store, date: date, slot: slot, startsWithCustomFood: true, onSave: didSave)
            }
        }
        .alert("Save Meal for Later", isPresented: Binding(
            get: { slotToSave != nil },
            set: { if !$0 { slotToSave = nil } }
        ), presenting: slotToSave) { slot in
            TextField("Meal name", text: $mealName)
            Button("Save") {
                let meal = entries.filter { $0.slot == slot }
                save { try await store.saveMeal(named: mealName, entries: meal) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let confirmation {
                Label { Text(confirmation) } icon: { SuccessCheckmark(size: 20) }
                    .font(.haraka.caption)
                    .padding(Spacing.small)
                    .background(.surface, in: .capsule)
                    .accessibilityIdentifier("nutrition.confirmation")
            }
        }
        .task(id: confirmation) {
            guard confirmation != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { confirmation = nil }
        }
    }

    private var diary: some View {
        AdaptiveColumns {
            controls
            if store.isLoaded(date) {
                summary
                PrimaryButton("Search Food") { logging = .search(suggestedSlot) }
                    .accessibilityIdentifier("nutrition.search")
                SecondaryButton("Scan Meal") { logging = .scan(suggestedSlot) }
                SecondaryButton("Add Your Own Food") { logging = .custom(suggestedSlot) }
            } else if store.didFailToLoad {
                ContentUnavailableView {
                    Label("Couldn't load your diary", symbol: .food)
                } actions: {
                    Button("Try Again") {
                        Task { await store.load(showing: date) }
                    }
                }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.top, Spacing.cardGap * 3)
            }
            advisorLink
        } trailing: {
            if store.isLoaded(date) {
                ForEach(visibleSlots) { slot in
                    mealGroup(slot)
                }
            }
        }
    }

    /// The member's advisor and what they sent, or a way to choose one.
    @ViewBuilder
    private var advisorLink: some View {
        if let advisor = advisorStore.advisor {
            NavigationLink {
                AdvisorUpdatesView()
            } label: {
                linkCard("Advisor Updates", detail: Text(advisor.name), symbol: .review)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("nutrition.advisorUpdates")
        } else if advisorStore.hasLoaded, !advisorStore.didFailToLoad {
            NavigationLink {
                ChooseAdvisorView()
            } label: {
                linkCard("Choose an Advisor", detail: Text("Share your diary and get meal plans"), symbol: .addUser)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("nutrition.chooseAdvisor")
        } else if advisorStore.didFailToLoad {
            HarakaCard {
                HStack {
                    Text("Couldn't load your advisor").foregroundStyle(.textSecondary)
                    Spacer()
                    PillButton("Try Again") { Task { await advisorStore.load() } }
                }
            }
        }
    }

    private func linkCard(_ title: LocalizedStringKey, detail: Text, symbol: AppSymbol) -> some View {
        HarakaCard {
            HStack(spacing: Spacing.small) {
                Image(symbol: symbol).foregroundStyle(.textLink).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text(title).font(.haraka.headline).foregroundStyle(.textPrimary)
                    detail.font(.haraka.caption).foregroundStyle(.textSecondary)
                }
                Spacer()
                Image(symbol: .disclosure).foregroundStyle(.textSecondary).accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
    }

    private var controls: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                // At accessibility text sizes the label goes above the date, or the date squeezes it to one letter wide.
                if typeSize.isAccessibilitySize {
                    Text("Diary date")
                    DatePicker("Diary date", selection: $date, in: ...Date.now, displayedComponents: .date)
                        .labelsHidden()
                } else {
                    DatePicker("Diary date", selection: $date, in: ...Date.now, displayedComponents: .date)
                }
                Toggle("Ramadan Mode", isOn: Binding(
                    get: { store.ramadan },
                    set: { isOn in save { try await store.setRamadan(isOn) } }
                ))
                .tint(.primaryAction)
                .disabled(!store.isLoaded(date))
            }
        }
    }

    private var summary: some View {
        let totals = store.totals(on: date)
        let remaining = store.targets.calories - totals.calories

        return HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.cardPadding) {
                        calorieRing(totals)
                        macroBars(totals)
                    }
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        calorieRing(totals)
                        macroBars(totals)
                    }
                }
                if remaining >= 0 {
                    Text("\(remaining, format: .number.precision(.fractionLength(0))) kcal remaining")
                } else {
                    Text("\(-remaining, format: .number.precision(.fractionLength(0))) kcal over target")
                }
                PillButton("Edit Targets") { editsTargets = true }
                    .accessibilityIdentifier("nutrition.editTargets")
            }
        }
    }

    private func calorieRing(_ totals: NutritionValues) -> some View {
        ZStack {
            Circle().strokeBorder(.border, lineWidth: Size.calorieRingStroke)
            Circle()
                .trim(from: 0, to: min(1, totals.calories / store.targets.calories))
                .stroke(.igniteStrong, style: StrokeStyle(lineWidth: Size.calorieRingStroke, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(Spacing.xSmall)
            VStack {
                Text(totals.calories, format: .number.precision(.fractionLength(0)))
                    .font(.haraka.headline.monospacedDigit())
                    // Odometer: the calories roll to the new total.
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("nutrition.calories")
                Text("kcal").font(.haraka.caption)
            }
        }
        .frame(width: Size.calorieRing, height: Size.calorieRing)
        // The ring fills smoothly and the number rolls when a meal is added or removed.
        .harakaAnimation(Motion.standard, value: totals.calories)
    }

    private func macroBars(_ totals: NutritionValues) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            macro("Protein", totals.protein, store.targets.protein)
            macro("Carbs", totals.carbs, store.targets.carbs)
            macro("Fat", totals.fat, store.targets.fat)
        }
    }

    private func macro(_ label: LocalizedStringKey, _ amount: Double, _ target: Double) -> some View {
        ProgressView(value: min(amount, target), total: target) {
            Text(label)
        } currentValueLabel: {
            Text("\(amount, format: .number.precision(.fractionLength(0...1))) / \(target, format: .number) g")
        }
        .tint(.igniteStrong)
        .harakaAnimation(Motion.standard, value: amount)
    }

    private func mealGroup(_ slot: NutritionMealSlot) -> some View {
        let mealEntries = entries.filter { $0.slot == slot }
        return HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                HStack {
                    Text(slot.title).font(.haraka.headline)
                    Spacer()
                    PillButton("Add") { logging = .search(slot) }
                    .accessibilityLabel("Add food to \(Text(slot.title))")
                    .accessibilityIdentifier("nutrition.meal.add.\(slot.rawValue)")
                }
                if mealEntries.isEmpty {
                    Text("No foods logged").foregroundStyle(.textSecondary)
                }
                ForEach(mealEntries) { entry in
                    HStack {
                        Button { entryToEdit = entry } label: {
                            VStack(alignment: .leading) {
                                Text(entry.serving.food.name).foregroundStyle(.textPrimary)
                                Text("\(entry.serving.count, format: .number) × \(entry.serving.food.portion) · \(entry.serving.values.calories, format: .number.precision(.fractionLength(0))) kcal")
                                    .font(.haraka.caption)
                                    .foregroundStyle(.textSecondary)
                            }
                            .frame(maxWidth: .infinity, minHeight: Size.minTouchTarget, alignment: .leading)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Changes the servings or the meal")
                        .accessibilityIdentifier("nutrition.entry.\(entry.serving.food.id)")
                        Button(role: .destructive) {
                            // The row folds away and the list closes the gap.
                            save { try await store.remove(entry) }
                        } label: {
                            Image(symbol: .delete).frame(minWidth: Size.minTouchTarget, minHeight: Size.minTouchTarget)
                        }
                        .accessibilityLabel("Remove \(entry.serving.food.name)")
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
                }
                if !mealEntries.isEmpty {
                    PillButton("Save as Meal") {
                        mealName = String(localized: slot.title)
                        slotToSave = slot
                    }
                }
            }
            .animation(reduceMotion ? nil : Motion.standard, value: mealEntries.map(\.id))
        }
    }

    /// Runs a change and says so if it couldn't be saved.
    private func save(_ change: @escaping () async throws -> Void) {
        Task {
            do { try await change() } catch { saveFailed = true }
        }
    }

    private func didSave() {
        confirmation = String(localized: "Meal logged")
    }
}

#Preview("Nutrition Diary") {
    NavigationStack { NutritionRootView() }
        .environment(NutritionStore())
        .environment(MemberAdvisorStore())
        .environment(AccountSettingsStore())
}

#Preview("Nutrition Diary — Dark") {
    NavigationStack { NutritionRootView() }
        .environment(NutritionStore())
        .environment(MemberAdvisorStore())
        .environment(AccountSettingsStore())
        .preferredColorScheme(.dark)
}
