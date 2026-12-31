import SwiftUI

/// The member's own daily calorie and macro targets. They can be typed, or suggested from the health
/// profile (age, height, weight, activity level and goals).
struct NutritionTargetsView: View {
    @Environment(NutritionStore.self) private var store
    @Environment(AccountSettingsStore.self) private var settings
    @Environment(\.dismiss) private var dismiss

    @State private var calories: Double?
    @State private var protein: Double?
    @State private var carbs: Double?
    @State private var fat: Double?
    @State private var isSaving = false
    @State private var saveFailed = false

    private var draft: NutritionValues? {
        guard let calories, let protein, let carbs, let fat else { return nil }
        let values = NutritionValues(calories: calories, protein: protein, carbs: carbs, fat: fat)
        return NutritionTargets.isValid(values) ? values : nil
    }

    private var suggestion: NutritionValues? { NutritionTargets.suggested(for: settings.profile.health) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    field("Calories (kcal)", value: $calories, identifier: "calories")
                    field("Protein (g)", value: $protein, identifier: "protein")
                    field("Carbs (g)", value: $carbs, identifier: "carbs")
                    field("Fat (g)", value: $fat, identifier: "fat")
                } header: {
                    Text("Daily Targets")
                } footer: {
                    if draft == nil {
                        Text("Enter 1,200 to 6,000 kcal, and 1 to 1,000 g for each of the others.")
                    }
                }
                Section {
                    if let suggestion {
                        Button("Suggest from My Profile") { fill(with: suggestion) }
                            .accessibilityIdentifier("nutrition.targets.suggest")
                    }
                    Button("Use Standard Targets") { fill(with: NutritionTargets.standard) }
                } footer: {
                    if suggestion == nil {
                        Text("Add your age, height and weight in Edit Profile to get a suggestion. Suggestions are for adults.")
                    } else {
                        Text("The suggestion is an estimate from your age, height, weight, activity level and goals. It isn't medical advice.")
                    }
                }
            }
            .tint(.primaryAction)
            .scrollContentBackground(.hidden)
            .background(.appBackground)
            .navigationTitle("Edit Targets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(draft == nil || isSaving)
                        .accessibilityIdentifier("nutrition.targets.save")
                }
            }
            .interactiveDismissDisabled(isSaving)
            .saveFailedAlert(isPresented: $saveFailed)
            .onAppear { fill(with: store.targets) }
            .task {
                if !settings.hasLoaded || settings.didFailToLoad { await settings.load() }
            }
        }
    }

    private func field(_ title: LocalizedStringKey, value: Binding<Double?>, identifier: String) -> some View {
        LabeledContent(title) {
            TextField(title, value: value, format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .accessibilityIdentifier("nutrition.targets.\(identifier)")
        }
    }

    private func fill(with values: NutritionValues) {
        calories = values.calories
        protein = values.protein
        carbs = values.carbs
        fat = values.fat
    }

    private func save() {
        guard let draft else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                // The standard targets are saved as "none", so they follow the app if they ever change.
                try await store.setTargets(draft == NutritionTargets.standard ? nil : draft)
                dismiss()
            } catch {
                saveFailed = true
            }
        }
    }
}

#Preview("Edit Targets") {
    NutritionTargetsView()
        .environment(NutritionStore())
        .environment(AccountSettingsStore())
}
