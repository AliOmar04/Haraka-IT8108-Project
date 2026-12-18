import SwiftUI

/// Screen 1.3 Goals & Health Profile · Feature F1 · Owner: Naser. Members only, after Create Account.
///
/// Collects what Haraka needs to personalise the app: goals (multi-select chips), age, height and
/// weight, activity level, and preferences grouped in one card (Apple Health, Ramadan Mode,
/// accessibility). Everything is optional: "Skip for now" goes straight to Home.
struct HealthProfileView: View {
    @Environment(AppState.self) private var appState
    let user: User
    @Binding var path: [OnboardingRoute]

    @State private var profile = HealthProfile()
    @State private var age = ""
    @State private var height = ""
    @State private var weight = ""
    @State private var showsErrors = false
    @State private var isSaving = false
    @State private var saveError: SessionError?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                StepBar(step: 2, total: 3)

                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text("Your goals")
                        .font(.haraka.largeTitle)
                        .foregroundStyle(.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text("Step 2 of 3 · Pick all that apply")
                        .font(.haraka.body)
                        .foregroundStyle(.textSecondary)
                }

                ChipFlowLayout {
                    ForEach(WellnessGoal.allCases) { goal in
                        OnboardingChip(title: goal.title, isSelected: profile.goals.contains(goal)) {
                            if profile.goals.contains(goal) {
                                profile.goals.remove(goal)
                            } else {
                                profile.goals.insert(goal)
                            }
                        }
                        .accessibilityIdentifier("health.goal.\(goal.rawValue)")
                    }
                }

                HStack(alignment: .top, spacing: Spacing.small) {
                    numberField("Age", prompt: "22", text: $age, error: ageError, identifier: "health.age")
                    numberField("Height (cm)", prompt: "175", text: $height, error: heightError, identifier: "health.height")
                    numberField("Weight (kg)", prompt: "82", text: $weight, error: weightError, identifier: "health.weight", decimals: true)
                }
                // Tells people they can skip these, and what a good value looks like, before any error.
                Text("Age, height and weight are optional. Whole numbers for age and height, for example 22 and 175.")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)

                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text("Current activity level")
                        .font(.haraka.subheadline.weight(.semibold))
                        .foregroundStyle(.textSecondary)
                    Picker("Current activity level", selection: $profile.activityLevel) {
                        ForEach(MemberActivityLevel.allCases) { level in
                            Text(level.title).tag(level)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("health.activity")
                }

                preferences

                if let saveError {
                    Text(saveError.message)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.alert)
                }

                PrimaryButton(isSaving ? "Saving…" : "Continue", isLoading: isSaving, action: save)
                    .padding(.top, Spacing.small)
                    .accessibilityIdentifier("health.continue")

                Button("Skip for now") {
                    Task { await appState.finishOnboarding(for: user) }
                }
                .font(.haraka.body)
                .foregroundStyle(.textSecondary)
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, minHeight: Size.minTouchTarget)
                .accessibilityIdentifier("health.skip")
            }
            .frame(maxWidth: Size.controlMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            .screenMargins()
            .padding(.bottom, Spacing.cardGap)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.appBackground)
        .navigationBarTitleDisplayMode(.inline)
        // The account already exists, so going back to Create Account would only fail with
        // "already registered". Skip is the way out of this step.
        .navigationBarBackButtonHidden()
    }

    // MARK: Fields

    private func numberField(
        _ label: LocalizedStringKey,
        prompt: LocalizedStringKey,
        text: Binding<String>,
        error: LocalizedStringResource?,
        identifier: String,
        decimals: Bool = false
    ) -> some View {
        LabeledField(label: label, error: error) {
            TextField(prompt, text: text)
                .keyboardType(decimals ? .decimalPad : .numberPad)
                .accessibilityIdentifier(identifier)
        }
        .frame(maxWidth: .infinity)
    }

    /// `true` when the field is empty or its number is in range. Age and height are saved as whole
    /// numbers, so "22.5" is refused instead of being saved as empty.
    static func check(_ text: String, _ range: ClosedRange<Double>, wholeNumber: Bool = false) -> Bool {
        let text = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return true }
        guard let value = Double(text) else { return false }
        if wholeNumber, Int(text) == nil { return false }
        return range.contains(value)
    }

    private var ageError: LocalizedStringResource? {
        showsErrors && !Self.check(age, 13...100, wholeNumber: true) ? "13–100" : nil
    }

    private var heightError: LocalizedStringResource? {
        showsErrors && !Self.check(height, 100...250, wholeNumber: true) ? "100–250" : nil
    }

    private var weightError: LocalizedStringResource? {
        showsErrors && !Self.check(weight, 30...300) ? "30–300" : nil
    }

    // MARK: Preferences

    private var preferences: some View {
        VStack(spacing: 0) {
            Toggle(isOn: $profile.connectsAppleHealth) {
                preferenceLabel("Connect Apple Health", "Import steps, workouts & sleep", symbol: .mind, pillar: .mind)
            }
            .padding(Spacing.cardGap)
            .accessibilityIdentifier("health.appleHealth")

            Divider().padding(.leading, Spacing.cardGap)

            Toggle(isOn: $profile.ramadanMode) {
                preferenceLabel("Ramadan Mode", "Adjust meals & workouts while fasting", symbol: .rest, pillar: .rest)
            }
            .padding(Spacing.cardGap)
            .accessibilityIdentifier("health.ramadan")

            Divider().padding(.leading, Spacing.cardGap)

            HStack(spacing: Spacing.cardGap) {
                preferenceLabel("Accessibility needs", "Adaptive or low-impact workouts", symbol: .profile, pillar: nil)
                Picker("Accessibility needs", selection: $profile.accessibilityNeed) {
                    ForEach(AccessibilityNeed.allCases) { need in
                        Text(need.title).tag(need)
                    }
                }
                .labelsHidden()
                .accessibilityIdentifier("health.accessibility")
            }
            .padding(Spacing.cardGap)
        }
        .tint(.success)
        .background(.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(.border)
        }
    }

    private func preferenceLabel(
        _ title: LocalizedStringKey, _ subtitle: LocalizedStringKey, symbol: AppSymbol, pillar: Pillar?
    ) -> some View {
        HStack(spacing: Spacing.cardGap) {
            Image(symbol: symbol)
                .foregroundStyle(pillar?.strong ?? Color.textPrimary)
                .frame(width: Size.iconCircle, height: Size.iconCircle)
                .background(pillar?.tint ?? Color.border, in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                Text(subtitle)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Save

    private func save() {
        showsErrors = true
        guard ageError == nil, heightError == nil, weightError == nil, !isSaving else { return }

        var profile = profile
        profile.age = Int(age.trimmingCharacters(in: .whitespaces))
        profile.heightCm = Int(height.trimmingCharacters(in: .whitespaces))
        profile.weightKg = Double(weight.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))

        isSaving = true
        saveError = nil
        Task {
            defer { isSaving = false }
            do {
                try await appState.saveHealthProfile(profile, for: user)
                path.append(.quickTour(user))
            } catch {
                saveError = (error as? SessionError) ?? .unknown
            }
        }
    }
}

#Preview("Goals & Health Profile") {
    NavigationStack {
        HealthProfileView(user: MockSessionService.sampleUser(for: .member), path: .constant([]))
    }
    .environment(AppState())
}

#Preview("Goals & Health Profile — Dark") {
    NavigationStack {
        HealthProfileView(user: MockSessionService.sampleUser(for: .member), path: .constant([]))
    }
    .environment(AppState())
    .preferredColorScheme(.dark)
}
