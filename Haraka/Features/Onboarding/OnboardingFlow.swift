import SwiftUI

/// The signed-out app — Feature F1 · Owner: Naser. Sign In (1.1) is the root; Create Account
/// (1.2), Goals & Health Profile (1.3) and the Quick Tour (1.4) are pushed on one stack, so
/// Back always retraces the path.
struct OnboardingFlow: View {
    @Environment(AppState.self) private var appState
    @State private var path: [OnboardingRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            SignInView(path: $path)
                .navigationDestination(for: OnboardingRoute.self) { route in
                    switch route {
                    case .createAccount:
                        CreateAccountView(path: $path)
                    case .healthProfile(let user):
                        HealthProfileView(user: user, path: $path)
                    case .quickTour(let user):
                        QuickTourView(user: user)
                    }
                }
        }
        // A member who closed the app during onboarding goes back to Goals (1.3).
        .onChange(of: appState.onboardingUser, initial: true) { _, user in
            if let user { path = [.healthProfile(user)] }
        }
    }
}

/// The screens after Sign In.
enum OnboardingRoute: Hashable {
    case createAccount
    /// Members only, after their account is created.
    case healthProfile(User)
    case quickTour(User)
}

// MARK: - Shared pieces

/// "Step 1 of 3" progress bar at the top of the sign-up steps.
struct StepBar: View {
    let step: Int
    let total: Int

    var body: some View {
        HStack(spacing: Spacing.xSmall) {
            ForEach(1...max(total, 1), id: \.self) { index in
                Capsule()
                    .fill(index <= step ? Color.primaryAction : Color.border)
                    .frame(height: 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Step \(step) of \(total)"))
    }
}

/// A form field with a label above it and an optional error below it. The box gets a Coral
/// border while there is an error.
/// Male or Female, as two chips. Used at sign-up (every role) and in Edit Profile.
struct GenderPicker: View {
    @Binding var selection: Gender?
    var error: LocalizedStringResource? = nil
    var identifier = "gender"

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            Text("Gender")
                .font(.haraka.subheadline.weight(.semibold))
                .foregroundStyle(.textSecondary)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: Spacing.small) {
                ForEach(Gender.allCases) { gender in
                    SelectableChip(Text(gender.title), isSelected: selection == gender) {
                        selection = gender
                    }
                    .accessibilityIdentifier("\(identifier).\(gender.rawValue)")
                }
            }
            if let error {
                Label {
                    Text(error)
                } icon: {
                    Image(symbol: .warning)
                }
                .font(.haraka.subheadline)
                .foregroundStyle(.alert)
            }
        }
    }
}

struct LabeledField<Field: View>: View {
    let label: LocalizedStringKey
    var error: LocalizedStringResource? = nil
    @ViewBuilder var field: Field

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            Text(label)
                .font(.haraka.subheadline.weight(.semibold))
                .foregroundStyle(.textSecondary)

            field
                .font(.haraka.body)
                .padding(.horizontal, Spacing.cardGap)
                .frame(minHeight: Size.minTouchTarget)
                .background(.surface, in: .rect(cornerRadius: Radius.small + 2, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.small + 2, style: .continuous)
                        .strokeBorder(error == nil ? Color.border : Color.alert, lineWidth: error == nil ? 1 : 2)
                }

            if let error {
                Label {
                    Text(error)
                } icon: {
                    Image(symbol: .warning)
                }
                .font(.haraka.subheadline)
                .foregroundStyle(.alert)
            }
        }
    }
}

/// A password field with a show / hide button.
struct PasswordField: View {
    let prompt: LocalizedStringKey
    @Binding var text: String
    var isNewPassword = false
    @State private var isVisible = false

    var body: some View {
        HStack(spacing: Spacing.small) {
            Group {
                if isVisible {
                    TextField(prompt, text: $text)
                } else {
                    SecureField(prompt, text: $text)
                }
            }
            // UI tests (`-sampleData`): any password content type makes iOS offer "Use Strong Password?",
            // which covers the field and swallows the typed text. One-time code doesn't, so tests can type.
            .textContentType(isNewPassword ? .newPassword : (FirebaseSetup.usesSampleData ? .oneTimeCode : .password))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()

            Button {
                isVisible.toggle()
            } label: {
                Image(symbol: isVisible ? .hidePassword : .showPassword)
                    .foregroundStyle(.textSecondary)
                    .frame(minWidth: Size.minTouchTarget, minHeight: Size.minTouchTarget)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isVisible ? Text("Hide password") : Text("Show password"))
        }
    }
}

/// Lays chips out in rows, moving to the next row when one doesn't fit (Screen 1.3 goals).
struct ChipFlowLayout: Layout {
    var spacing: CGFloat = Spacing.small

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, maxWidth), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// A selectable chip: Ignite Tint with an Ignite border when selected, like the challenge filters.
struct OnboardingChip: View {
    let title: LocalizedStringResource
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.haraka.pill)
                .foregroundStyle(isSelected ? Color.textLink : Color.textPrimary)
                .padding(.horizontal, Spacing.cardPadding)
                .frame(minHeight: Size.minTouchTarget)
                .background(isSelected ? Color.igniteTint : Color.surface, in: .capsule)
                .overlay { Capsule().strokeBorder(isSelected ? Color.textLink : Color.border) }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Shown while the app checks whether someone is still signed in, so Sign In doesn't flash.
struct LaunchView: View {
    var body: some View {
        VStack(spacing: Spacing.cardGap) {
            Image(.harakaLogo)
                .resizable()
                .scaledToFit()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            ProgressView()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.appBackground)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading Haraka")
    }
}

#Preview("Onboarding") {
    OnboardingFlow()
        .environment(AppState())
}
