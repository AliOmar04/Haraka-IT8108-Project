import SwiftUI

/// Screen 2.3 AI Personalisation & Privacy · Feature F2 ★ · Owner: Naser.
/// What Haraka AI may use, how it speaks, the evening check-in, and deleting the chat.
/// Opened from the settings button in the AI Coach Chat. Every change saves straight away.
struct AISettingsView: View {
    @Environment(HarakaAIStore.self) private var store
    @State private var isConfirmingDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                SectionHeader("Data Haraka AI can use")
                dataCard
                note("Turned-off data is never sent to the AI. Weekly plans also use the goals and activity level in your profile, but never your name or email.")

                SectionHeader("Coaching style")
                styleCard
                note("Style and language work with the online and on-device AI. The offline coach answers in English.")

                checkInCard
                if store.isReminderBlocked {
                    note("Notifications are off for Haraka. Turn them on in the iPhone's Settings app, then try again.")
                        .accessibilityIdentifier("aiSettings.reminderBlocked")
                }

                deleteButton
            }
            .readableColumn()
            .screenMargins()
            .padding(.vertical, Spacing.cardGap)
        }
        .background(.appBackground)
        .clearsFloatingTabBar()
        .navigationTitle("AI Coach Settings")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Delete chat history?", isPresented: $isConfirmingDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { store.deleteChatHistory() }
        } message: {
            Text("Haraka AI will forget your past conversations. Your workouts and meals are not affected.")
        }
    }

    private var dataCard: some View {
        HarakaCard {
            VStack(spacing: Spacing.small) {
                ForEach(AIDataSource.allCases) { source in
                    if source != AIDataSource.allCases.first { Divider() }
                    Toggle(isOn: Binding(
                        get: { store.settings.allows(source) },
                        set: { store.setAllowed($0, source) }
                    )) {
                        Label {
                            Text(source.title)
                                .font(.haraka.body)
                                .foregroundStyle(.textPrimary)
                        } icon: {
                            Image(symbol: source.symbol)
                                .foregroundStyle(color(of: source))
                        }
                    }
                    .tint(Color.mintStrong)
                    .frame(minHeight: Size.minTouchTarget)
                    .accessibilityIdentifier("aiSettings.data.\(source.rawValue)")
                }
            }
        }
    }

    private var styleCard: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                Text("Coaching tone")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                Picker("Coaching tone", selection: Binding(get: { store.settings.tone }, set: { store.setTone($0) })) {
                    ForEach(AICoachTone.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("aiSettings.tone")

                Text("Language")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                Picker("Language", selection: Binding(get: { store.settings.language }, set: { store.setLanguage($0) })) {
                    ForEach(AICoachLanguage.allCases) { Text(verbatim: $0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("aiSettings.language")
            }
        }
    }

    private var checkInCard: some View {
        HarakaCard {
            Toggle(isOn: Binding(
                get: { store.settings.dailyCheckIn },
                set: { isOn in Task { await store.setDailyCheckIn(isOn) } }
            )) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Daily check-in reminder")
                            .font(.haraka.body)
                            .foregroundStyle(.textPrimary)
                        Text("Every evening at 8:00 PM")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                } icon: {
                    Image(symbol: .notifications)
                        .foregroundStyle(.ai)
                }
            }
            .tint(Color.mintStrong)
            .accessibilityIdentifier("aiSettings.checkIn")
        }
    }

    private var deleteButton: some View {
        Button(role: .destructive) {
            isConfirmingDelete = true
        } label: {
            Label("Delete AI chat history", symbol: .delete)
                .font(.haraka.button)
                .foregroundStyle(.alert)
                .frame(maxWidth: .infinity, minHeight: Size.primaryButtonHeight)
                .overlay { Capsule().strokeBorder(Color.alert, lineWidth: 1.5) }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .disabled(store.chat.messages.isEmpty)
        .opacity(store.chat.messages.isEmpty ? 0.4 : 1)
        .padding(.top, Spacing.cardGap)
        .accessibilityIdentifier("aiSettings.delete")
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.haraka.caption)
            .foregroundStyle(.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func color(of source: AIDataSource) -> Color {
        switch source {
        case .activity: Pillar.move.strong
        case .meals: Pillar.eat.strong
        case .sleepAndMood: Pillar.rest.strong
        case .weather: .alert
        }
    }
}

#Preview {
    NavigationStack {
        AISettingsView()
    }
    .environment(HarakaAIStore())
}
