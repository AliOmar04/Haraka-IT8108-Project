import SwiftUI

struct NutritionRootView: View {
    let store: NutritionStore
    let memberID: String
    var onLoggingDismissed: () -> Void = {}
    @State private var advisorHub = AdvisorHubStore()
    @State private var date = Date.now
    @State private var logging: LoggingRoute?
    @State private var slotToSave: NutritionMealSlot?
    @State private var mealName = ""
    @State private var confirmation: String?

    private enum LoggingRoute: Identifiable {
        case search(NutritionMealSlot), scan(NutritionMealSlot)
        var id: String {
            switch self {
            case .search: "search"
            case .scan: "scan"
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
        .navigationTitle("Nutrition")
        .sheet(item: $logging, onDismiss: onLoggingDismissed) { route in
            switch route {
            case .search(let slot):
                NutritionLoggingView(store: store, date: date, slot: slot, startsWithScan: false, onSave: didSave)
            case .scan(let slot):
                NutritionLoggingView(store: store, date: date, slot: slot, startsWithScan: true, onSave: didSave)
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
                Label(confirmation, systemImage: "checkmark.circle.fill")
                    .font(.footnote.weight(.semibold))
                    .padding(10)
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
                        if feedback.isEmpty { Text("No feedback yet").foregroundStyle(.secondary) }
                        ForEach(feedback) { note in
                            VStack(alignment: .leading) {
                                Text(note.text)
                                Text(note.date, style: .date).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    ForEach(plans) { plan in
                        Section(plan.name) {
                            ForEach(plan.items.sorted { $0.day < $1.day }) { item in
                                VStack(alignment: .leading) {
                                    Text(item.serving.food.name)
                                    Text("Day \(item.day + 1) · \(Text(item.slot.title)) · \(item.serving.count, format: .number) × \(item.serving.food.portion)")
                                        .font(.caption)
                                }
                            }
                        }
                    }
                }
                .navigationTitle("Advisor Updates")
            } label: {
                Label("Advisor Updates", systemImage: "person.crop.rectangle")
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
            Circle().strokeBorder(.border, lineWidth: 7)
            Circle()
                .trim(from: 0, to: min(1, totals.calories / store.targets.calories))
                .stroke(.igniteStrong, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(4)
            VStack {
                Text(totals.calories, format: .number.precision(.fractionLength(0)))
                    .font(.headline.monospacedDigit())
                    .accessibilityIdentifier("nutrition.calories")
                Text("kcal").font(.caption)
            }
        }
        .frame(width: 88, height: 88)
    }

    private func macroBars(_ totals: NutritionValues) -> some View {
        VStack(alignment: .leading, spacing: 8) {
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
    }

    private func mealGroup(_ slot: NutritionMealSlot) -> some View {
        let mealEntries = entries.filter { $0.slot == slot }
        return HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                HStack {
                    Text(slot.title).font(.headline)
                    Spacer()
                    Button { logging = .search(slot) } label: {
                        Text("Add").frame(minWidth: 44, minHeight: 44)
                    }
                    .foregroundStyle(.textLink)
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
                                .font(.footnote)
                                .foregroundStyle(.textSecondary)
                        }
                        Spacer()
                        Button(role: .destructive) { store.remove(entry) } label: {
                            Image(systemName: "trash").frame(minWidth: 44, minHeight: 44)
                        }
                        .accessibilityLabel("Remove \(entry.serving.food.name)")
                    }
                }
                if !mealEntries.isEmpty {
                    Button("Save as Meal") {
                        mealName = String(localized: slot.title)
                        slotToSave = slot
                    }
                    .foregroundStyle(.textLink)
                }
            }
        }
    }

    private func didSave() {
        confirmation = String(localized: "Meal logged")
    }
}

#Preview {
    NavigationStack {
        NutritionRootView(store: NutritionStore(memberID: "preview", defaults: nil), memberID: "preview")
    }
}
