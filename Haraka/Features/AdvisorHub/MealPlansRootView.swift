import SwiftUI

/// The advisor's saved meal plans. Swipe a plan to duplicate it.
struct MealPlansRootView: View {
    @Environment(\.expertVerification) private var verification
    @Environment(AdvisorHubStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var saveFailed = false

    var body: some View {
        List {
            Section {
                // Only a verified advisor creates and assigns meal plans (Feature 15).
                if !verification.isVerified {
                    VerificationRequiredNote(action: "create and assign meal plans")
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                NavigationLink("New Meal Plan") { AdvisorMealPlanBuilder() }
                    .disabled(!verification.isVerified)
            }
            Section("Saved Plans") {
                if !store.hasLoaded {
                    ProgressView().frame(maxWidth: .infinity)
                } else if store.didFailToLoad {
                    Text("Couldn't load your meal plans").foregroundStyle(.textSecondary)
                    Button("Try Again") { Task { await store.load() } }
                } else if store.plans.isEmpty {
                    if sizeClass == .regular {
                        // One small line looks lost on an iPad.
                        ContentUnavailableView {
                            Label("No saved plans", symbol: .food)
                        } description: {
                            Text("Build a week of meals, then assign it to a client.")
                        }
                        .frame(maxWidth: .infinity, minHeight: 640)
                    } else {
                        Text("No saved plans").foregroundStyle(.textSecondary)
                    }
                }
                ForEach(store.plans) { plan in
                    NavigationLink {
                        AdvisorMealPlanBuilder(plan: plan)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(plan.name)
                            Text(store.client(of: plan)?.name ?? String(localized: "Draft"))
                                .font(.haraka.caption)
                                .foregroundStyle(.textSecondary)
                            Text("^[\(plan.weeks) weeks](inflect: true)")
                                .font(.haraka.caption)
                                .foregroundStyle(.textSecondary)
                        }
                    }
                    .swipeActions {
                        Button("Duplicate") { duplicate(plan) }.tint(.primaryAction)
                            .disabled(!verification.isVerified)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(.appBackground)
        .navigationTitle("Meal Plans")
        .clearsFloatingTabBar()
        .task { if !store.hasLoaded { await store.load() } }
        .refreshable { await store.load() }
        .saveFailedAlert(isPresented: $saveFailed)
    }

    private func duplicate(_ plan: AdvisorMealPlan) {
        Task {
            do { try await store.save(plan.duplicate()) } catch { saveFailed = true }
        }
    }
}

struct AdvisorMealPlanBuilder: View {
    @Environment(\.expertVerification) private var verification
    @Environment(\.dismiss) private var dismiss
    @Environment(AdvisorHubStore.self) private var store

    @State private var plan: AdvisorMealPlan
    @State private var selectedClient: String
    @State private var day = 0
    @State private var slot: NutritionMealSlot = .breakfast
    @State private var foodID = NutritionFood.catalog[0].id
    @State private var servings = 1.0
    /// True once the plan is assigned. The button turns green and says "Assigned", then the builder closes.
    @State private var didAssign = false
    @State private var confirmsDeletion = false
    @State private var isSaving = false
    @State private var saveFailed = false

    init(plan: AdvisorMealPlan = AdvisorMealPlan(), client: AdvisorClient? = nil) {
        _plan = State(initialValue: plan)
        _selectedClient = State(initialValue: client?.id ?? plan.clientID ?? "")
    }

    private var dailyItems: [AdvisorPlanItem] { plan.items.filter { $0.day == day } }
    /// `nil` for a draft, and when the client has left this advisor.
    private var selectedClientID: String? { store.clients.contains { $0.id == selectedClient } ? selectedClient : nil }
    private var isSaved: Bool { store.plans.contains { $0.id == plan.id } }
    private var total: NutritionValues { dailyItems.reduce(NutritionValues()) { $0 + $1.serving.values } }
    private var hasName: Bool { !plan.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var valid: Bool {
        hasName && !plan.items.isEmpty
    }

    var body: some View {
        Form {
            Section {
                TextField("Plan name", text: $plan.name)
                    .accessibilityIdentifier("advisor.plan.name")
                Stepper(value: $plan.weeks, in: AdvisorMealPlan.weekRange) {
                    LabeledContent("Duration") { Text("^[\(plan.weeks) weeks](inflect: true)") }
                }
                .accessibilityIdentifier("advisor.plan.weeks")
                DatePicker("Starts", selection: $plan.startDate, displayedComponents: .date)
                LabeledContent("Ends") { Text(plan.endDate, format: .dateTime.day().month().year()) }
            } header: {
                Text("Plan")
            } footer: {
                Text("The seven days repeat every week.")
            }
            Section {
                Picker("Day", selection: $day) {
                    ForEach(0..<7) { Text("Day \($0 + 1)").tag($0) }
                }
            }
            ForEach(AdvisorMealPlan.mealOrder) { meal in
                let items = plan.items(on: day, in: meal)
                if !items.isEmpty {
                    Section {
                        ForEach(items) { item in
                            Stepper(value: servingCount(for: item), in: NutritionServing.countRange, step: NutritionServing.countStep) {
                                VStack(alignment: .leading) {
                                    Text(item.serving.food.name)
                                    Text("\(item.serving.count, format: .number) × \(item.serving.food.portion)")
                                        .font(.haraka.caption)
                                }
                            }
                        }
                        .onDelete { offsets in
                            let ids = Set(offsets.map { items[$0].id })
                            plan.items.removeAll { ids.contains($0.id) }
                        }
                    } header: {
                        Text(meal.title)
                    }
                }
            }
            Section("Daily totals") {
                LabeledContent("Daily calories", value: "\(total.calories.formatted(.number.precision(.fractionLength(0)))) kcal")
                Text("\(total.protein, format: .number) g protein · \(total.carbs, format: .number) g carbs · \(total.fat, format: .number) g fat")
                    .font(.haraka.caption)
            }
            Section("Add Food") {
                Picker("Meal", selection: $slot) {
                    ForEach(AdvisorMealPlan.mealOrder) { Text($0.title).tag($0) }
                }
                Picker("Food", selection: $foodID) {
                    ForEach(NutritionFood.catalog) { Text($0.name).tag($0.id) }
                }
                Stepper("Servings: \(servings, format: .number)", value: $servings, in: NutritionServing.countRange, step: NutritionServing.countStep)
                Button("Add to Day") {
                    guard let food = NutritionFood.catalog.first(where: { $0.id == foodID }) else { return }
                    plan.items.append(AdvisorPlanItem(day: day, slot: slot, serving: NutritionServing(food: food, count: servings)))
                }
            }
            Section("Assignment") {
                Picker("Client", selection: Binding(
                    get: { selectedClientID ?? "" },
                    set: { selectedClient = $0 }
                )) {
                    Text("No client").tag("")
                    ForEach(store.clients) { Text($0.name).tag($0.id) }
                }
                .accessibilityIdentifier("advisor.plan.client")
                PrimaryButton("Assign Plan", isLoading: isSaving, isSuccess: didAssign, successTitle: "Assigned") { assign() }
                    .disabled(!valid || selectedClientID == nil || didAssign || !verification.isVerified)
                if plan.clientID != nil {
                    Button("Unassign Plan") {
                        save(assigningTo: nil)
                    }
                    // Only a name is needed here, so a plan emptied of foods can still be taken off the client.
                    .disabled(!hasName || didAssign || isSaving)
                }
            }
            if isSaved {
                Section {
                    Button("Duplicate Plan") { duplicate() }
                        .disabled(!valid || isSaving || !verification.isVerified)
                    Button("Delete Plan", role: .destructive) { confirmsDeletion = true }
                        .disabled(isSaving)
                        .confirmationDialog("Delete this meal plan?", isPresented: $confirmsDeletion, titleVisibility: .visible) {
                            Button("Delete Plan", role: .destructive) {
                                run { try await store.deletePlan(id: plan.id) }
                            }
                            .accessibilityIdentifier("advisor.plan.confirmDelete")
                        } message: {
                            Text("This also removes the plan from the assigned member’s Advisor Updates.")
                        }
                }
            }
        }
        .tint(.primaryAction)
        .scrollContentBackground(.hidden)
        .background(.appBackground)
        .navigationTitle("Meal Plan Builder")
        .hidesFloatingTabBar()
        .saveFailedAlert(isPresented: $saveFailed)
        .task { if !store.hasLoaded { await store.load() } }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save(assigningTo: selectedClientID) }
                    .disabled(!valid || didAssign || isSaving || !verification.isVerified)
            }
        }
    }

    private func servingCount(for item: AdvisorPlanItem) -> Binding<Double> {
        Binding(
            get: { plan.items.first { $0.id == item.id }?.serving.count ?? item.serving.count },
            set: { count in
                guard let index = plan.items.firstIndex(where: { $0.id == item.id }) else { return }
                plan.items[index].serving.count = count
            }
        )
    }

    private func save(assigningTo clientID: String?) {
        run { try await persist(assigningTo: clientID) }
    }

    /// Saves the plan for the chosen client, shows "Assigned" in the button for a moment, then closes.
    private func assign() {
        run {
            try await persist(assigningTo: selectedClientID)
            didAssign = true
            try? await Task.sleep(for: .seconds(1.1))
        }
    }

    /// Saves what is on screen as a new draft and leaves this plan as it was.
    private func duplicate() {
        let copy = plan.duplicate()
        run { try await store.save(copy) }
    }

    private func persist(assigningTo clientID: String?) async throws {
        var changed = plan
        changed.name = plan.name.trimmingCharacters(in: .whitespacesAndNewlines)
        changed.clientID = clientID
        try await store.save(changed)
    }

    /// Runs a change, then closes the builder. If it fails, the builder stays open with nothing lost.
    private func run(_ change: @escaping () async throws -> Void) {
        guard !isSaving, !didAssign else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await change()
                dismiss()
            } catch {
                saveFailed = true
            }
        }
    }
}

#Preview("Meal Plans") {
    NavigationStack { MealPlansRootView() }
        .environment(AdvisorHubStore())
}

#Preview("Meal Plan Builder — Dark") {
    NavigationStack { AdvisorMealPlanBuilder() }
        .environment(AdvisorHubStore())
        .preferredColorScheme(.dark)
}
