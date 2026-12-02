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
    @State private var barcode = ""
    @State private var manualBarcodeRequest: String?

    let store: NutritionStore
    let date: Date
    let onSave: () -> Void

    private enum Source: String, CaseIterable, Identifiable {
        case search, recent, favorites, meals, photo, barcode
        var id: Self { self }

        var title: LocalizedStringResource {
            switch self {
            case .search: "Search"
            case .recent: "Recent"
            case .favorites: "Favourites"
            case .meals: "My Meals"
            case .photo: "Meal Photo"
            case .barcode: "Barcode"
            }
        }
    }

    init(store: NutritionStore, date: Date, slot: NutritionMealSlot, startsWithScan: Bool,
         onSave: @escaping () -> Void) {
        self.store = store
        self.date = date
        self.onSave = onSave
        _slot = State(initialValue: slot)
        _source = State(initialValue: startsWithScan ? .photo : .search)
    }

    private var slots: [NutritionMealSlot] {
        let current = NutritionMealSlot.slots(ramadan: store.ramadan)
        return current.contains(slot) ? current : current + [slot]
    }

    private var foods: [NutritionFood] {
        switch source {
        case .recent: store.recentFoods
        case .favorites: store.favoriteFoods
        default: NutritionFood.catalog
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
                case .photo, .barcode:
                    scanSection
                case .meals:
                    savedMealSection
                default:
                    foodSection
                }
            }
            .tint(.primaryAction)
            .navigationTitle("Log Meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Log Meal") {
                        store.add(servings, on: date, to: slot)
                        onSave()
                        dismiss()
                    }
                    .disabled(servings.isEmpty || scanning)
                    .accessibilityIdentifier("nutrition.log")
                }
            }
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
            .task(id: manualBarcodeRequest) {
                guard let code = manualBarcodeRequest else { return }
                scanning = true
                defer {
                    scanning = false
                    manualBarcodeRequest = nil
                }
                await lookUpBarcode(code)
            }
            .onChange(of: source) {
                scanStatus = nil
            }
        }
    }

    private var selectedFoods: some View {
        Section("Foods to Log") {
            ForEach($servings) { $serving in
                VStack(alignment: .leading, spacing: 4) {
                    Stepper(value: $serving.count, in: 0.25...20, step: 0.25) {
                        Text(serving.food.name)
                        Text("\(serving.count, format: .number) × \(serving.food.portion)")
                            .font(.caption)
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
            if results.isEmpty {
                Text("No matching foods").foregroundStyle(.secondary)
            }
            ForEach(results) { food in
                HStack {
                    Button {
                        add(food)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(food.name).foregroundStyle(.textPrimary)
                            Text(food.portion).font(.caption).foregroundStyle(.secondary)
                            nutrientText(food.values)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("nutrition.food.\(food.id)")
                    Button {
                        store.toggleFavorite(food)
                    } label: {
                        Image(systemName: store.isFavorite(food) ? "star.fill" : "star")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(store.isFavorite(food) ? "Remove from Favourites" : "Add to Favourites")
                }
            }
        } header: {
            Text(source.title)
        } footer: {
            Text("Review the nutrition values and serving before logging.")
        }
    }

    private var savedMealSection: some View {
        Section("My Meals") {
            if store.savedMeals.isEmpty {
                Text("Save a meal from your diary to reuse it here.").foregroundStyle(.secondary)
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
            if source == .barcode {
                TextField("Enter barcode", text: $barcode).keyboardType(.numberPad)
                Button("Look Up Barcode") { manualBarcodeRequest = barcode }
                    .disabled(barcode.isEmpty || scanning)
            }
            if scanning {
                ProgressView("Scanning…")
            }
            if let scanStatus { Text(scanStatus) }
        } header: {
            Text(source.title)
        } footer: {
            if source == .photo {
                Text("Photo recognition suggests one catalog food. Check the suggestion and set the portion before logging.")
            } else {
                Text("The demo catalog includes barcode 2000000000015.")
                Link("Packaged food data from Open Food Facts", destination: URL(string: "https://world.openfoodfacts.org/")!)
            }
        }
    }

    private func nutrientText(_ values: NutritionValues) -> some View {
        Text("\(values.calories, format: .number.precision(.fractionLength(0))) kcal · \(values.protein, format: .number.precision(.fractionLength(0...1))) g protein · \(values.carbs, format: .number.precision(.fractionLength(0...1))) g carbs · \(values.fat, format: .number.precision(.fractionLength(0...1))) g fat")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private func add(_ food: NutritionFood) {
        servings.append(NutritionServing(food: food))
    }

    private func lookUpBarcode(_ code: String) async {
        scanStatus = String(localized: "Looking up barcode \(code)…")
        do {
            let food = try await ProductBarcodeLookup.food(for: code)
            guard !Task.isCancelled else { return }
            guard let food else {
                scanStatus = String(localized: "Barcode \(code) was read, but the product isn’t listed. Try Food Search.")
                return
            }
            add(food)
            scanStatus = String(localized: "Found \(food.name). Review the serving above.")
        } catch ProductBarcodeLookup.LookupError.invalidBarcode {
            scanStatus = String(localized: "Enter the 8, 12, 13, or 14 digits printed on the package.")
        } catch ProductBarcodeLookup.LookupError.incompleteNutrition {
            scanStatus = String(localized: "The catalog entry for \(code) is missing nutrition details. Try Food Search.")
        } catch {
            if !Task.isCancelled {
                scanStatus = String(localized: "Couldn’t reach the product catalog. Check your connection and try again.")
            }
        }
    }

    private func scan(load: () async throws -> Data) async {
        let scanSource = source
        guard scanSource == .photo || scanSource == .barcode else { return }
        scanning = true
        scanStatus = nil
        defer { scanning = false }
        do {
            let data = try await load()
            let isBarcode = scanSource == .barcode
            let result = try await Task.detached(priority: .userInitiated) {
                try NutritionImageScanner.scan(data, barcode: isBarcode)
            }.value
            guard !Task.isCancelled, source == scanSource else { return }
            if scanSource == .barcode {
                if let code = result.first?.label {
                    barcode = code
                    await lookUpBarcode(code)
                } else {
                    scanStatus = String(localized: "No barcode found. Try a clearer photo or enter the code.")
                }
                return
            }

            for candidate in result where candidate.confidence >= 0.25 {
                let labels = candidate.label.lowercased().components(separatedBy: ", ")
                if let food = NutritionFood.catalog.first(where: { food in
                    food.imageLabels.contains(where: labels.contains)
                }) {
                    add(food)
                    let confidence = Double(candidate.confidence).formatted(.percent.precision(.fractionLength(0)))
                    scanStatus = String(localized: "Suggested \(food.name) · \(confidence) confidence")
                    return
                }
            }
            scanStatus = String(localized: "No confident catalog match. Try a clearer photo or use Food Search.")
        } catch {
            if !Task.isCancelled, source == scanSource {
                scanStatus = String(localized: "Couldn’t scan that image. Try another photo.")
            }
        }
    }
}
