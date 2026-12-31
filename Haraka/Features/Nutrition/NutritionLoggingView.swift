import AVFoundation
import PhotosUI
import SwiftUI

struct NutritionLoggingView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var slot: NutritionMealSlot
    @State private var source: Source = .search
    @State private var query = ""
    @State private var servings: [NutritionServing] = []
    @State private var photo: PhotosPickerItem?
    @State private var cameraImage: Data?
    @State private var showingCamera = false
    @State private var scanStatus: String?
    @State private var scanning = false
    @State private var isSaving = false
    @State private var saveFailed = false

    let store: NutritionStore
    let date: Date
    let onSave: () -> Void

    private enum Source: String, CaseIterable, Identifiable {
        case search, recent, favorites, meals, custom, photo
        var id: Self { self }

        var title: LocalizedStringResource {
            switch self {
            case .search: "Search"
            case .recent: "Recent"
            case .favorites: "Favourites"
            case .meals: "My Meals"
            case .custom: "Add Your Own Food"
            case .photo: "Meal Photo"
            }
        }
    }

    init(store: NutritionStore, date: Date, slot: NutritionMealSlot, startsWithScan: Bool = false,
         startsWithCustomFood: Bool = false,
         onSave: @escaping () -> Void) {
        self.store = store
        self.date = date
        self.onSave = onSave
        _slot = State(initialValue: slot)
        _source = State(initialValue: startsWithScan ? .photo : startsWithCustomFood ? .custom : .search)
    }

    private var slots: [NutritionMealSlot] {
        let current = NutritionMealSlot.slots(ramadan: store.ramadan)
        return current.contains(slot) ? current : current + [slot]
    }

    private var foods: [NutritionFood] {
        switch source {
        case .recent: store.recentFoods
        case .favorites: store.favoriteFoods
        default: store.searchableFoods
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Meal") {
                    Picker("Meal slot", selection: $slot) {
                        ForEach(slots) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier("nutrition.slot")
                    Picker("Add from", selection: $source) {
                        ForEach(Source.allCases) { Text($0.title).tag($0) }
                    }
                    .disabled(scanning)
                }

                if !servings.isEmpty { selectedFoods }

                switch source {
                case .photo:
                    scanSection
                case .meals:
                    savedMealSection
                case .custom:
                    CustomNutritionFoodFields { food in
                        add(food)
                        query = ""
                        source = .search
                    }
                default:
                    foodSection
                }
            }
            .tint(.primaryAction)
            .scrollContentBackground(.hidden)
            .background(.appBackground)
            .navigationTitle("Log Meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Log Meal") {
                        logMeal()
                    }
                    .disabled(servings.isEmpty || scanning || isSaving)
                    .accessibilityIdentifier("nutrition.log")
                }
            }
            .interactiveDismissDisabled(isSaving)
            .saveFailedAlert(isPresented: $saveFailed)
            .fullScreenCover(isPresented: $showingCamera) {
                NutritionCamera { image in
                    showingCamera = false
                    cameraImage = image
                }
                .ignoresSafeArea()
            }
            .task(id: photo) {
                guard let photo else { return }
                await scan {
                    guard let data = try await photo.loadTransferable(type: Data.self) else {
                        throw NutritionImageScanner.ScanError.unreadableImage
                    }
                    return data
                }
            }
            .task(id: cameraImage) {
                guard let cameraImage else { return }
                await scan { cameraImage }
                if !Task.isCancelled { self.cameraImage = nil }
            }
            .onChange(of: source) {
                scanStatus = nil
            }
        }
    }

    private var selectedFoods: some View {
        Section("Foods to Log") {
            ForEach($servings) { $serving in
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Stepper(value: $serving.count, in: NutritionServing.countRange, step: NutritionServing.countStep) {
                        Text(serving.food.name)
                        Text("\(serving.count, format: .number) × \(serving.food.portion)")
                            .font(.haraka.caption)
                    }
                    nutrientText(serving.values)
                }
            }
            .onDelete { servings.remove(atOffsets: $0) }
            LabeledContent("Meal total") {
                nutrientText(servings.reduce(NutritionValues()) { $0 + $1.values })
            }
        }
    }

    private var foodSection: some View {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let results = foods.filter { search.isEmpty || $0.name.localizedStandardContains(search) }
        return Section {
            TextField("Search foods", text: $query)
                .accessibilityIdentifier("nutrition.foodSearch")
            if source == .search {
                Button("Add Your Own Food") { source = .custom }
            }
            if results.isEmpty {
                Text("No matching foods").foregroundStyle(.textSecondary)
            }
            ForEach(results) { food in
                HStack {
                    Button {
                        add(food)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(food.name).foregroundStyle(.textPrimary)
                            Text(food.portion).font(.haraka.caption).foregroundStyle(.textSecondary)
                            nutrientText(food.values)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("nutrition.food.\(food.id)")
                    Button {
                        Task {
                            do { try await store.toggleFavorite(food) } catch { saveFailed = true }
                        }
                    } label: {
                        Image(symbol: store.isFavorite(food) ? .rating : .favoriteOutline)
                            .frame(minWidth: Size.minTouchTarget, minHeight: Size.minTouchTarget)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(store.isFavorite(food) ? "Remove from Favourites" : "Add to Favourites")
                }
            }
        } header: {
            Text(source.title)
        } footer: {
            Text("Built-in nutrition values are estimates. Check the serving before logging.")
        }
    }

    private var savedMealSection: some View {
        Section("My Meals") {
            if store.savedMeals.isEmpty {
                Text("Save a meal from your diary to reuse it here.").foregroundStyle(.textSecondary)
            }
            ForEach(store.savedMeals) { meal in
                Button(meal.name) {
                    servings += meal.servings.map { NutritionServing(food: $0.food, count: $0.count) }
                }
            }
        }
    }

    private var scanSection: some View {
        Section {
            if NutritionCamera.isAvailable {
                Button("Take Photo") {
                    photo = nil
                    Task {
                        if await AVCaptureDevice.requestAccess(for: .video) {
                            showingCamera = true
                        } else {
                            scanStatus = String(localized: "Camera access is off. Allow access in Settings or choose a photo.")
                        }
                    }
                }
                .disabled(scanning)
            }
            PhotosPicker("Choose Photo", selection: $photo, matching: .images)
                .disabled(scanning)
            if scanning {
                ProgressView("Scanning…")
            }
            if let scanStatus {
                Text(scanStatus)
                    .accessibilityIdentifier("nutrition.scanStatus")
            }
            Button("Add Your Own Food") { source = .custom }
                .disabled(scanning)
        } header: {
            Text(source.title)
        } footer: {
            Text("Haraka AI (Google Gemini) looks at your photo and suggests the foods. AI estimates can be wrong, so check them before logging. Haraka doesn’t save the photo.")
        }
    }

    private func nutrientText(_ values: NutritionValues) -> some View {
        Text("\(values.calories, format: .number.precision(.fractionLength(0))) kcal · \(values.protein, format: .number.precision(.fractionLength(0...1))) g protein · \(values.carbs, format: .number.precision(.fractionLength(0...1))) g carbs · \(values.fat, format: .number.precision(.fractionLength(0...1))) g fat")
            .font(.haraka.caption)
            .foregroundStyle(.textSecondary)
    }

    /// Saves the meal, then closes. If it can't be saved, the sheet stays open with the foods still in it.
    private func logMeal() {
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await store.add(servings, on: date, to: slot)
                onSave()
                dismiss()
            } catch {
                saveFailed = true
            }
        }
    }

    private func add(_ food: NutritionFood) {
        servings.append(NutritionServing(food: food))
    }

    private func scan(load: () async throws -> Data) async {
        guard source == .photo else { return }
        scanning = true
        scanStatus = nil
        defer { scanning = false }
        do {
            let data = try await load()
            let result = try await MealPhotoReader.shared.read(data, knownFoods: store.searchableFoods)
            guard !Task.isCancelled, source == .photo else { return }
            switch result {
            case .foods(let found):
                servings += found
                let names = found.map(\.food.name).formatted(.list(type: .and))
                scanStatus = String(localized: "Haraka AI found \(names). Check each food and its portion before logging.")
            case .suggestion(let food, let confidence):
                add(food)
                let percent = confidence.formatted(.percent.precision(.fractionLength(0)))
                scanStatus = String(localized: "Suggested \(food.name) · \(percent) confidence")
            case .noFood:
                scanStatus = String(localized: "There is no food in this photo. Try another photo or use Food Search.")
            case .noMatch:
                scanStatus = String(localized: "No confident catalog match. Try a clearer photo or use Food Search.")
            }
        } catch {
            if !Task.isCancelled, source == .photo {
                scanStatus = String(localized: "Couldn’t scan that image. Try another photo.")
            }
        }
    }
}

private struct CustomNutritionFoodFields: View {
    @Environment(\.locale) private var locale
    @State private var name = ""
    @State private var portion = ""
    @State private var calories = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fat = ""

    let onAdd: (NutritionFood) -> Void

    private var values: NutritionValues? {
        func parse(_ input: String) -> Double? {
            let normalized = input.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: locale.decimalSeparator ?? ".", with: ".")
            return Double(normalized)
        }
        guard let calories = parse(calories), let protein = parse(protein),
              let carbs = parse(carbs), let fat = parse(fat) else { return nil }
        let values = NutritionValues(calories: calories, protein: protein, carbs: carbs, fat: fat)
        return values.isValidForCustomFood ? values : nil
    }

    var body: some View {
        Section("Custom Food") {
            TextField("Food or dish name", text: $name)
            TextField("Serving size (e.g. 1 bowl)", text: $portion)
        }
        Section {
            nutrientField("Calories (kcal)", text: $calories)
            nutrientField("Protein (g)", text: $protein)
            nutrientField("Carbs (g)", text: $carbs)
            nutrientField("Fat (g)", text: $fat)
            Button("Add to Current Meal") {
                guard let values, let food = NutritionFood.custom(name: name, portion: portion, values: values) else { return }
                onAdd(food)
            }
            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                      || portion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || values == nil)
        } header: {
            Text("Estimated Nutrition per Serving")
        } footer: {
            Text("Enter 0 for nutrients the food doesn’t contain. Log the meal to save this food for future searches.")
        }
    }

    private func nutrientField(_ title: LocalizedStringKey, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .keyboardType(.decimalPad)
    }
}

#Preview("Food Search") {
    NutritionLoggingView(store: NutritionStore(),
                         date: .now, slot: .lunch, startsWithScan: false, onSave: {})
}

#Preview("Meal Scan — Dark") {
    NutritionLoggingView(store: NutritionStore(),
                         date: .now, slot: .lunch, startsWithScan: true, onSave: {})
        .preferredColorScheme(.dark)
}
