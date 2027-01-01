import SwiftUI

/// Edit Profile · Owner: Tariq. Change the name, gender and the health profile from sign-up: goals,
/// age, height, weight, activity level, accessibility needs and Ramadan Mode. The
/// Save button spins, turns green with "Saved" and the screen closes.
struct EditProfileView: View {
    @Environment(AccountSettingsStore.self) private var store
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.floatingTabBarHeight) private var tabBarHeight
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var details = ProfileDetails(name: "", health: HealthProfile())
    @State private var ageText = ""
    @State private var heightText = ""
    @State private var weightText = ""
    @State private var didLoadDraft = false
    @State private var isSaving = false
    @State private var didSave = false
    @State private var problem: ProfileError?
    @State private var didFail = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                LabeledField(label: "Name", error: problem == .nameRequired ? "Enter your name." : nil) {
                    TextField("Your name", text: $details.name)
                        .textInputAutocapitalization(.words)
                        .accessibilityIdentifier("editProfile.name")
                }

                // Every role: members and experts see each other's gender when booking.
                GenderPicker(selection: $details.gender, identifier: "editProfile.gender")

                if appState.currentRole == .member {
                    memberFields
                }

                // iPad: right below the form, not at the far end of a tall screen.
                if sizeClass == .regular {
                    saveButton.padding(.top, Spacing.small)
                }
            }
            .readableColumn()
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .background(.appBackground)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom) {
            if sizeClass != .regular {
                saveButton
                    .frame(maxWidth: Size.controlMaxWidth)
                    .screenMargins()
                    .padding(.top, Spacing.small)
                    .padding(.bottom, tabBarHeight + Spacing.small)
            }
        }
        .navigationTitle("Edit Profile")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if !store.hasLoaded { await store.load() }
            loadDraftOnce()
        }
        .alert("Couldn't save your profile", isPresented: $didFail) {
            Button("OK") {}
        } message: {
            Text("Please try again.")
        }
    }

    private var saveButton: some View {
        PrimaryButton("Save Changes", isLoading: isSaving, isSuccess: didSave, successTitle: "Saved") { save() }
            .disabled(isSaving)
            .accessibilityIdentifier("editProfile.save")
    }

    /// Health fields from sign-up. Only members have them.
    private var memberFields: some View {
        VStack(alignment: .leading, spacing: Spacing.cardGap) {
            HStack(alignment: .top, spacing: Spacing.small) {
                LabeledField(label: "Age", error: problem == .ageOutOfRange ? "13 to 100" : nil) {
                    TextField("Years", text: $ageText)
                        .keyboardType(.numberPad)
                        .accessibilityIdentifier("editProfile.age")
                }
                LabeledField(label: "Height (cm)", error: problem == .heightOutOfRange ? "100 to 250" : nil) {
                    TextField("cm", text: $heightText)
                        .keyboardType(.numberPad)
                        .accessibilityIdentifier("editProfile.height")
                }
                LabeledField(label: "Weight (kg)", error: problem == .weightOutOfRange ? "30 to 300" : nil) {
                    TextField("kg", text: $weightText)
                        .keyboardType(.decimalPad)
                        .accessibilityIdentifier("editProfile.weight")
                }
            }

            goals

            VStack(alignment: .leading, spacing: Spacing.small) {
                FieldLabel("Activity level")
                Picker("Activity level", selection: $details.health.activityLevel) {
                    ForEach(MemberActivityLevel.allCases) { level in
                        Text(level.title).tag(level)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("editProfile.activity")
            }

            VStack(alignment: .leading, spacing: Spacing.small) {
                FieldLabel("Accessibility")
                Picker("Accessibility", selection: $details.health.accessibilityNeed) {
                    ForEach(AccessibilityNeed.allCases) { need in
                        Text(need.title).tag(need)
                    }
                }
                .accessibilityIdentifier("editProfile.accessibility")
            }

            HarakaCard {
                Toggle("Ramadan Mode", isOn: $details.health.ramadanMode)
                    .accessibilityIdentifier("editProfile.ramadan")
                    .tint(.primaryAction)
            }
        }
    }

    private var goals: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            FieldLabel("Goals")
            ChipFlowLayout {
                ForEach(WellnessGoal.allCases) { goal in
                    let isOn = details.health.goals.contains(goal)
                    SelectableChip(Text(goal.title), isSelected: isOn) {
                        if isOn { details.health.goals.remove(goal) } else { details.health.goals.insert(goal) }
                    }
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                    .accessibilityIdentifier("editProfile.goal.\(goal.rawValue)")
                }
            }
        }
    }

    /// Fills the form from the saved profile the first time the screen appears.
    private func loadDraftOnce() {
        guard !didLoadDraft else { return }
        didLoadDraft = true
        details = store.profile
        ageText = store.profile.health.age.map(String.init) ?? ""
        heightText = store.profile.health.heightCm.map(String.init) ?? ""
        weightText = store.profile.health.weightKg.map { $0.formatted(.number.precision(.fractionLength(0...1))) } ?? ""
    }

    private func save() {
        guard !isSaving, !didSave else { return }
        var edited = details
        edited.health.age = Int(ageText.trimmingCharacters(in: .whitespaces))
        edited.health.heightCm = Int(heightText.trimmingCharacters(in: .whitespaces))
        edited.health.weightKg = Double(weightText.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
        // A field with text that is not a number is a mistake, not an empty field.
        if (!ageText.isEmpty && edited.health.age == nil) { problem = .ageOutOfRange; return }
        if (!heightText.isEmpty && edited.health.heightCm == nil) { problem = .heightOutOfRange; return }
        if (!weightText.isEmpty && edited.health.weightKg == nil) { problem = .weightOutOfRange; return }

        isSaving = true
        problem = nil
        Task {
            do {
                try await store.save(edited)
                isSaving = false
                didSave = true
                // Let the button show "Saved" for a moment, then close the screen.
                try? await Task.sleep(for: .seconds(1.0))
                dismiss()
            } catch let error as ProfileError {
                isSaving = false
                problem = error
            } catch {
                isSaving = false
                didFail = true
            }
        }
    }
}

#Preview("Edit Profile") {
    NavigationStack {
        EditProfileView()
    }
    .environment(AccountSettingsStore())
    .environment(AppState())
}
