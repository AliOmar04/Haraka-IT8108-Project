import SwiftUI

/// Edit Expert Profile · Feature F14. A coach or advisor writes what members see in Find an Expert
/// and on their profile: about, specialties, languages, experience, price and kinds of session.
struct ExpertDetailsView: View {
    @Environment(ExpertStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var expert: Expert
    @State private var specialties: String
    @State private var price: String
    @State private var years: String
    @State private var isSaving = false
    @State private var didFail = false

    private static let offeredLanguages = ["Arabic", "English"]

    init(expert: Expert) {
        _expert = State(initialValue: expert)
        _specialties = State(initialValue: expert.specialties.joined(separator: ", "))
        _price = State(initialValue: String(expert.pricePerSession))
        _years = State(initialValue: String(expert.yearsExperience))
    }

    /// The numbers are readable and there is at least one kind of session to book.
    private var isValid: Bool {
        Self.number(price, in: 0...200) != nil && Self.number(years, in: 0...60) != nil && !expert.modes.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("About you") {
                    TextField("A short introduction", text: $expert.bio, axis: .vertical)
                        .lineLimit(3...6)
                        .accessibilityIdentifier("expertDetails.bio")
                    TextField("Specialties, separated by commas", text: $specialties)
                        .accessibilityIdentifier("expertDetails.specialties")
                    LabeledContent("Years of experience") {
                        TextField("0", text: $years)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("expertDetails.years")
                    }
                    if expert.kind == .fitnessCoach {
                        Toggle("Show me under \"Female coach\"", isOn: $expert.isFemale)
                    }
                }
                Section("Languages") {
                    ForEach(Self.offeredLanguages, id: \.self) { language in
                        Toggle(language, isOn: Binding(
                            get: { expert.languages.contains(language) },
                            set: { isOn in
                                expert.languages.removeAll { $0 == language }
                                if isOn { expert.languages.append(language) }
                            }
                        ))
                    }
                }
                Section {
                    LabeledContent("Price in BD") {
                        TextField("0", text: $price)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("expertDetails.price")
                    }
                    modeToggle("Online video", .online)
                    modeToggle("In person", .inPerson)
                } header: {
                    Text("Sessions")
                } footer: {
                    Text("A price of 0 shows as Free. Choose at least one kind of session.")
                }
            }
            .navigationTitle("Expert Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!isValid || isSaving)
                        .accessibilityIdentifier("expertDetails.save")
                }
            }
            .alert("Couldn't save your profile", isPresented: $didFail) {
                Button("OK") {}
            } message: {
                Text("Please try again.")
            }
        }
    }

    private func modeToggle(_ title: LocalizedStringKey, _ mode: CoachSession.Mode) -> some View {
        Toggle(title, isOn: Binding(
            get: { expert.modes.contains(mode) },
            set: { isOn in
                if isOn { expert.modes.insert(mode) } else { expert.modes.remove(mode) }
            }
        ))
    }

    private func save() {
        guard !isSaving, let price = Self.number(price, in: 0...200), let years = Self.number(years, in: 0...60) else { return }
        // Only the details: hours the expert changed on the Schedule stay as they are in the store.
        var edited = store.allExperts.first { $0.id == expert.id } ?? expert
        edited.bio = expert.bio.trimmingCharacters(in: .whitespacesAndNewlines)
        edited.specialties = Self.list(specialties)
        edited.languages = expert.languages
        edited.modes = expert.modes
        edited.isFemale = expert.isFemale
        edited.pricePerSession = price
        edited.yearsExperience = years
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await store.saveDetails(of: edited)
                dismiss()
            } catch {
                didFail = true
            }
        }
    }

    /// "Strength, Mobility," → ["Strength", "Mobility"].
    static func list(_ text: String) -> [String] {
        text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    static func number(_ text: String, in range: ClosedRange<Int>) -> Int? {
        Int(text.trimmingCharacters(in: .whitespaces)).flatMap { range.contains($0) ? $0 : nil }
    }
}

#Preview {
    ExpertDetailsView(expert: SampleExperts.all[0])
        .environment(ExpertStore())
}
