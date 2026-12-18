import SwiftUI

struct MealPlansRootView: View {
    let store: AdvisorHubStore

    var body: some View {
        List {
            Section {
                NavigationLink("New Meal Plan") { AdvisorMealPlanBuilder(store: store) }
            }
            Section("Saved Plans") {
                if store.plans.isEmpty { Text("No saved plans").foregroundStyle(.textSecondary) }
                ForEach(store.plans) { plan in
                    NavigationLink {
                        AdvisorMealPlanBuilder(store: store, plan: plan)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(plan.name)
                            Text(store.clients.first { $0.id == plan.clientID }?.name ?? String(localized: "Draft"))
                                .font(.haraka.caption)
                                .foregroundStyle(.textSecondary)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(.appBackground)
        .navigationTitle("Meal Plans")
    }
}

struct AdvisorMealPlanBuilder: View {
    @Environment(\.dismiss) private var dismiss
    let store: AdvisorHubStore

    @State private var plan: AdvisorMealPlan
    @State private var selectedClient: String
    @State private var day = 0
    @State private var slot: NutritionMealSlot = .breakfast
    @State private var foodID = NutritionFood.catalog[0].id
    @State private var servings = 1.0
    /// True once the plan is assigned. The button turns green and says "Assigned", then the builder closes.
    @State private var didAssign = false

    init(store: AdvisorHubStore, plan: AdvisorMealPlan = AdvisorMealPlan(), client: AdvisorClient? = nil) {
        self.store = store
        _plan = State(initialValue: plan)
        _selectedClient = State(initialValue: client?.id ?? plan.clientID ?? "")
    }

    private var dailyItems: [AdvisorPlanItem] { plan.items.filter { $0.day == day } }
    private var total: NutritionValues { dailyItems.reduce(NutritionValues()) { $0 + $1.serving.values } }
    private var valid: Bool {
        !plan.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !plan.items.isEmpty
    }

    var body: some View {
        Form {
            Section("Plan") {
                TextField("Plan name", text: $plan.name)
                Picker("Day", selection: $day) {
                    ForEach(0..<7) { Text("Day \($0 + 1)").tag($0) }
                }
            }
            Section("Meals") {
                ForEach(dailyItems) { item in
                    VStack(alignment: .leading) {
                        Text(item.serving.food.name)
                        Text("\(Text(item.slot.title)) · \(item.serving.count, format: .number) × \(item.serving.food.portion)")
                            .font(.haraka.caption)
                    }
                }
                .onDelete { offsets in
                    let ids = Set(offsets.map { dailyItems[$0].id })
                    plan.items.removeAll { ids.contains($0.id) }
                }
                LabeledContent("Daily calories", value: "\(total.calories.formatted(.number.precision(.fractionLength(0)))) kcal")
                Text("\(total.protein, format: .number) g protein · \(total.carbs, format: .number) g carbs · \(total.fat, format: .number) g fat")
                    .font(.haraka.caption)
            }
            Section("Add Food") {
                Picker("Meal", selection: $slot) {
                    ForEach(NutritionMealSlot.allCases) { Text($0.title).tag($0) }
                }
                Picker("Food", selection: $foodID) {
                    ForEach(NutritionFood.catalog) { Text($0.name).tag($0.id) }
                }
                Stepper("Servings: \(servings, format: .number)", value: $servings, in: 0.25...20, step: 0.25)
                Button("Add to Day") {
                    guard let food = NutritionFood.catalog.first(where: { $0.id == foodID }) else { return }
                    plan.items.append(AdvisorPlanItem(day: day, slot: slot, serving: NutritionServing(food: food, count: servings)))
                }
            }
            Section("Assignment") {
                Picker("Client", selection: $selectedClient) {
                    Text("Select Client").tag("")
                    ForEach(store.clients) { Text($0.name).tag($0.id) }
                }
                PrimaryButton("Assign Plan", isSuccess: didAssign, successTitle: "Assigned") { assign() }
                    .disabled(!valid || selectedClient.isEmpty)
            }
        }
        .tint(.primaryAction)
        .scrollContentBackground(.hidden)
        .background(.appBackground)
        .navigationTitle("Meal Plan Builder")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save(assigningTo: plan.clientID) }
                    .disabled(!valid)
            }
        }
    }

    private func save(assigningTo clientID: String?) {
        persist(assigningTo: clientID)
        dismiss()
    }

    /// Saves the plan for the chosen client, shows "Assigned" in the button for a moment, then closes.
    private func assign() {
        guard !didAssign else { return }
        persist(assigningTo: selectedClient)
        didAssign = true
        Task {
            try? await Task.sleep(for: .seconds(1.1))
            dismiss()
        }
    }

    private func persist(assigningTo clientID: String?) {
        plan.name = plan.name.trimmingCharacters(in: .whitespacesAndNewlines)
        plan.clientID = clientID
        store.save(plan)
    }
}

#Preview("Meal Plans") {
    NavigationStack {
        MealPlansRootView(store: AdvisorHubStore(service: MockSnapshotService()))
    }
}

#Preview("Meal Plan Builder — Dark") {
    NavigationStack {
        AdvisorMealPlanBuilder(store: AdvisorHubStore(service: MockSnapshotService()))
    }
    .preferredColorScheme(.dark)
}
