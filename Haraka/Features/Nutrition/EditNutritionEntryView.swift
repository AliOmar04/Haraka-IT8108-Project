import SwiftUI

/// Changes a food that is already logged: how many servings, and which meal it belongs to.
struct EditNutritionEntryView: View {
    @Environment(NutritionStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var draft: NutritionEntry
    @State private var isSaving = false
    @State private var saveFailed = false
    private let original: NutritionEntry

    init(entry: NutritionEntry) {
        original = entry
        _draft = State(initialValue: entry)
    }

    private var slots: [NutritionMealSlot] {
        let current = NutritionMealSlot.slots(ramadan: store.ramadan)
        return current.contains(original.slot) ? current : current + [original.slot]
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(original.serving.food.name) {
                    Stepper(value: $draft.serving.count, in: NutritionServing.countRange, step: NutritionServing.countStep) {
                        Text("\(draft.serving.count, format: .number) × \(draft.serving.food.portion)")
                    }
                    .accessibilityIdentifier("nutrition.edit.servings")
                    Picker("Meal", selection: $draft.slot) {
                        ForEach(slots) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier("nutrition.edit.meal")
                }
                Section("Nutrition") {
                    let values = draft.serving.values
                    LabeledContent("Calories") {
                        Text("\(values.calories, format: .number.precision(.fractionLength(0))) kcal")
                    }
                    LabeledContent("Protein") { grams(values.protein) }
                    LabeledContent("Carbs") { grams(values.carbs) }
                    LabeledContent("Fat") { grams(values.fat) }
                }
            }
            .tint(.primaryAction)
            .scrollContentBackground(.hidden)
            .background(.appBackground)
            .navigationTitle("Edit Food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(draft == original || isSaving)
                        .accessibilityIdentifier("nutrition.edit.save")
                }
            }
            .interactiveDismissDisabled(isSaving)
            .saveFailedAlert(isPresented: $saveFailed)
        }
        .presentationDetents([.medium, .large])
    }

    private func grams(_ amount: Double) -> Text {
        Text("\(amount, format: .number.precision(.fractionLength(0...1))) g")
    }

    private func save() {
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await store.update(draft)
                dismiss()
            } catch {
                saveFailed = true
            }
        }
    }
}

extension View {
    /// Tells the person that a nutrition change wasn't saved. Nothing they entered is lost.
    func saveFailedAlert(isPresented: Binding<Bool>) -> some View {
        alert("Couldn't save", isPresented: isPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check your connection and try again.")
        }
    }
}

#Preview("Edit Food") {
    EditNutritionEntryView(entry: NutritionEntry(
        date: .now, slot: .lunch, serving: NutritionServing(food: NutritionFood.catalog[0])
    ))
    .environment(NutritionStore())
}
