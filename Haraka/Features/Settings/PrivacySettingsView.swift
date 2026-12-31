import SwiftUI

/// Privacy · Owner: Tariq. Who can see the member's profile and progress, whether the coaches and
/// advisors they work with can see their workouts and meals, and who can send friend requests.
struct PrivacySettingsView: View {
    @Environment(AccountSettingsStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.floatingTabBarHeight) private var tabBarHeight
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var settings = PrivacySettings()
    @State private var didLoadDraft = false
    @State private var isSaving = false
    @State private var didSave = false
    @State private var didFail = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    FieldLabel("Who can see your profile and activity")
                    Picker("Profile visibility", selection: $settings.visibility) {
                        ForEach(ProfileVisibility.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("privacy.visibility")
                }

                HarakaCard {
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        Toggle("Share progress with my coach and advisor", isOn: $settings.sharesProgressWithExperts)
                            .accessibilityIdentifier("privacy.shareWithExperts")
                        Text("They see your workouts and meals, so they can give better feedback.")
                            .font(.haraka.caption)
                            .foregroundStyle(.textSecondary)
                        Divider()
                        Toggle("Allow friend requests", isOn: $settings.allowsFriendRequests)
                            .accessibilityIdentifier("privacy.friendRequests")
                    }
                    .tint(.primaryAction)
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
        .safeAreaBar(edge: .bottom) {
            if sizeClass != .regular {
                saveButton
                    .frame(maxWidth: Size.controlMaxWidth)
                    .screenMargins()
                    .padding(.top, Spacing.small)
                    .padding(.bottom, tabBarHeight + Spacing.small)
            }
        }
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if !store.hasLoaded { await store.load() }
            if !didLoadDraft {
                didLoadDraft = true
                settings = store.privacy
            }
        }
        .alert("Couldn't save your choices", isPresented: $didFail) {
            Button("OK") {}
        } message: {
            Text("Please try again.")
        }
    }

    private var saveButton: some View {
        PrimaryButton("Save Privacy", isLoading: isSaving, isSuccess: didSave, successTitle: "Saved") { save() }
            .disabled(isSaving)
            .accessibilityIdentifier("privacy.save")
    }

    private func save() {
        guard !isSaving, !didSave else { return }
        isSaving = true
        Task {
            do {
                try await store.save(settings)
                isSaving = false
                didSave = true
                try? await Task.sleep(for: .seconds(1.0))
                dismiss()
            } catch {
                isSaving = false
                didFail = true
            }
        }
    }
}

#Preview("Privacy") {
    NavigationStack {
        PrivacySettingsView()
    }
    .environment(AccountSettingsStore())
}
