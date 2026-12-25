import SwiftUI

struct NutritionRootView: View {
    @Environment(AppState.self) private var appState
    var service: (any HarakaSnapshotService)? = nil

    var body: some View {
        let memberID = appState.currentUser?.id ?? "preview"
        NutritionDiaryView(memberID: memberID, service: service)
            .id(memberID)
    }
}

private struct NutritionDiaryView: View {
    @State private var store: NutritionStore
    @State private var advisorHub: AdvisorHubStore
    private let memberID: String

    init(memberID: String, service: (any HarakaSnapshotService)? = nil) {
        self.memberID = memberID
        let storage = service ?? MockSnapshotService()
        _store = State(initialValue: NutritionStore(memberID: memberID, service: storage))
        _advisorHub = State(initialValue: AdvisorHubStore(service: storage))
    }

    @State private var date = Date.now
    @State private var logging: LoggingRoute?
    @State private var slotToSave: NutritionMealSlot?
    @State private var mealName = ""
    @State private var confirmation: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            AdaptiveColumns {
                controls
                summary
                PrimaryButton("Search Food") { logging = .search(suggestedSlot) }
                    .accessibilityIdentifier("nutrition.search")
                SecondaryButton("Scan Meal") { logging = .scan(suggestedSlot) }
                SecondaryButton("Add Your Own Food") { logging = .custom(suggestedSlot) }
                advisorUpdates
            } trailing: {
                ForEach(visibleSlots) { slot in
                    mealGroup(slot)
                }
            }
            .screenMargins()
            .padding(.vertical, Spacing.cardGap)
        }
        .background(.appBackground)
        .clearsFloatingTabBar()
        .navigationTitle("Nutrition")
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
            Button("Save") { store.saveMeal(named: mealName, entries: entries.filter { $0.slot == slot }) }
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

    @ViewBuilder
    private var advisorUpdates: some View {
        let feedback = advisorHub.feedback(for: memberID)
        let plans = advisorHub.plans(for: memberID)
        if !feedback.isEmpty || !plans.isEmpty {
            NavigationLink {
                List {
                    Section("Feedback") {
                        if feedback.isEmpty { Text("No feedback yet").foregroundStyle(.textSecondary) }
                        ForEach(feedback) { note in
                            VStack(alignment: .leading) {
                                Text(note.text)
                                Text(note.date, style: .date).font(.haraka.caption).foregroundStyle(.textSecondary)
                            }
                        }
                    }
                    ForEach(plans) { plan in
                        ForEach(plan.scheduledDays, id: \.self) { day in
                            Section("\(plan.name) · Day \(day + 1)") {
                                ForEach(AdvisorMealPlan.mealOrder) { meal in
                                    let items = plan.items(on: day, in: meal)
                                    if !items.isEmpty {
                                        VStack(alignment: .leading, spacing: Spacing.small) {
                                            Text(meal.title)
                                                .font(.headline)
                                            ForEach(items) { item in
                                                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                                                    Text(item.serving.food.name)
                                                    Text("\(item.serving.count, format: .number) × \(item.serving.food.portion)")
                                                        .font(.haraka.caption)
                                                        .foregroundStyle(.textSecondary)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .background(.appBackground)
                .navigationTitle("Advisor Updates")
            } label: {
                Label("Advisor Updates", symbol: .review)
            }
        }
    }

    private var controls: some View {
        HarakaCard {
            @Bindable var store = store
            VStack(alignment: .leading, spacing: Spacing.small) {
                DatePicker("Diary date", selection: $date, in: ...Date.now, displayedComponents: .date)
                Toggle("Ramadan Mode", isOn: $store.ramadan)
                    .tint(.primaryAction)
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
                        VStack(alignment: .leading) {
                            Text(entry.serving.food.name)
                            Text("\(entry.serving.values.calories, format: .number.precision(.fractionLength(0))) kcal")
                                .font(.haraka.caption)
                                .foregroundStyle(.textSecondary)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            // The row folds away and the list closes the gap.
                            withAnimation(reduceMotion ? nil : Motion.standard) { store.remove(entry) }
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
        }
    }

    private func didSave() {
        confirmation = String(localized: "Meal logged")
    }
}

#Preview("Nutrition Diary") {
    NavigationStack {
        NutritionDiaryView(memberID: "preview", service: MockSnapshotService())
    }
}

#Preview("Nutrition Diary — Dark") {
    NavigationStack {
        NutritionDiaryView(memberID: "preview", service: MockSnapshotService())
    }
    .preferredColorScheme(.dark)
}
