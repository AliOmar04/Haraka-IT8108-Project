import SwiftUI

/// Screen 2.1 AI Coach Chat · Feature F2 ★ · Owner: Naser.
/// The member asks Haraka AI about their day and gets an answer that uses their own numbers
/// (steps, water, meals, sleep, mood). Opened from "Ask Haraka AI" on Home and "Ask AI" in Quick Log.
/// Answers come from Gemini, Apple's on-device model or the offline coach (see `HarakaAI`), and
/// every question goes through `AIGuard` first.
struct AICoachChatView: View {
    @Environment(WellnessStore.self) private var wellness
    @Environment(WorkoutStore.self) private var workouts
    @Environment(NutritionStore.self) private var nutrition
    @Environment(AppState.self) private var appState

    @Environment(HarakaAIStore.self) private var ai

    /// The screen opened from the chat. State instead of a link value, because the chat is opened
    /// from several navigation stacks (Home, Wellness Score and the Quick Log sheet).
    @State private var destination: Destination?

    private enum Destination: Hashable, Identifiable {
        case weeklyPlan
        case settings
        var id: Self { self }
    }

    private var store: AICoachStore { ai.chat }

    private static let bottomID = "ai.bottom"

    /// Today's data, read again for every question so new Quick Log entries count straight away.
    private var context: CoachContext {
        CoachContext(
            day: wellness.today(including: workouts.history, meals: nutrition.entries),
            targets: wellness.targets,
            firstName: appState.currentUser?.name.split(separator: " ").first.map(String.init),
            feelsLikeCelsius: wellness.context.feelsLikeCelsius,
            settings: ai.settings
        )
    }

    /// The data in the answers: what the member allows, and the weather only when it is known.
    private var usedSources: [AIDataSource] {
        ai.settings.sourcesInOrder.filter { $0 != .weather || wellness.context.feelsLikeCelsius != nil }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.cardGap) {
                    AIIntroCard(engine: store.engine)

                    DataChips(sources: usedSources) { destination = .settings }

                    Button {
                        destination = .weeklyPlan
                    } label: {
                        IconRowCard(
                            symbol: .schedule,
                            tint: .ai,
                            title: Text("Your Week Plan"),
                            subtitle: ai.acceptedToday.map { Text("Today: \($0.name)") }
                                ?? Text("Workouts, steps and nutrition for 7 days")
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("ai.weeklyPlan")

                    Text("Haraka AI isn't a doctor. For medical advice, see a professional.")
                        .font(.haraka.caption)
                        .foregroundStyle(.textSecondary)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)

                    AIBubble(
                        text: HarakaAICoach.reply(to: "hello", context: context),
                        isFromMember: false,
                        source: nil
                    )
                    .accessibilityIdentifier("ai.welcome")

                    ForEach(Array(store.messages.enumerated()), id: \.element.id) { index, message in
                        AIBubble(text: message.text, isFromMember: message.isFromMember, source: message.source)
                            .accessibilityIdentifier("ai.message.\(index)")
                    }

                    if store.isThinking {
                        ThinkingRow()
                    }

                    Color.clear.frame(height: 1).id(Self.bottomID)
                }
                .padding(.horizontal, Spacing.screenMargin)
                .padding(.vertical, Spacing.small)
            }
            .scrollDismissesKeyboard(.interactively)
            // A saved conversation opens at its latest message.
            .task {
                if store.hasStarted { proxy.scrollTo(Self.bottomID, anchor: .bottom) }
            }
            .onChange(of: store.messages.count) {
                withAnimation { proxy.scrollTo(Self.bottomID, anchor: .bottom) }
            }
        }
        .background(.appBackground)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: Spacing.small) {
                if !store.hasStarted {
                    suggestions
                }
                AIMessageBar(store: store) {
                    Task { await store.sendDraft(context: context) }
                }
            }
            // At the largest text sizes the bar would cover most of the chat, so it stops growing at
            // accessibility size 2 (the messages above still use the member's full size).
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .padding(.bottom, Spacing.small)
            .background(.appBackground)
        }
        .navigationTitle("Haraka AI")
        .navigationBarTitleDisplayMode(.inline)
        .hidesFloatingTabBar()
        .navigationDestination(item: $destination) { destination in
            switch destination {
            case .weeklyPlan: AIWeeklyPlanView()
            case .settings: AISettingsView()
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    destination = .settings
                } label: {
                    Image(symbol: .settings)
                }
                .accessibilityLabel("AI Coach Settings")
                .accessibilityIdentifier("ai.settings")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    store.clear()
                } label: {
                    Image(symbol: .swap)
                }
                .disabled(!store.hasStarted || store.isThinking)
                .accessibilityLabel("New chat")
                .accessibilityIdentifier("ai.newChat")
            }
        }
    }

    private var suggestions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.small) {
                ForEach(HarakaAICoach.suggestions(for: context), id: \.self) { question in
                    Button {
                        Task { await store.ask(question, context: context) }
                    } label: {
                        Text(question)
                            .font(.haraka.pill)
                            .foregroundStyle(.ai)
                            .padding(.horizontal, Spacing.cardGap)
                            .frame(minHeight: Size.pillHeight)
                            .background(.indigoTint, in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isThinking)
                }
            }
            .padding(.horizontal, Spacing.screenMargin)
        }
        .accessibilityIdentifier("ai.suggestions")
    }
}

/// The card at the top: who Haraka AI is and what answers the questions.
private struct AIIntroCard: View {
    let engine: AIReplySource

    var body: some View {
        HarakaCard {
            HStack(spacing: Spacing.cardGap) {
                Image(symbol: .aiPlan)
                    .font(.haraka.title)
                    .foregroundStyle(.ai)
                    .frame(width: Size.iconCircle, height: Size.iconCircle)
                    .background(.indigoTint, in: .circle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Haraka AI")
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    Text(engineText)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ai.intro")
    }

    private var engineText: LocalizedStringKey {
        switch engine {
        case .cloud: "Your wellness coach · Powered by Gemini"
        case .onDevice: "Your wellness coach · Runs on your iPhone"
        case .offline, .guarded, .safety: "Your wellness coach · Works offline"
        }
    }
}

/// Which data Haraka AI uses in its answers. Tapping opens the settings to change it.
private struct DataChips: View {
    let sources: [AIDataSource]
    let openSettings: () -> Void

    var body: some View {
        // The button is inside the scroll view: a scroll view inside a button would take its taps.
        ScrollView(.horizontal, showsIndicators: false) {
            Button(action: openSettings) {
                HStack(spacing: Spacing.small) {
                    if sources.isEmpty {
                        Text("Not using your data")
                            .font(.haraka.caption)
                            .foregroundStyle(.textSecondary)
                    }
                    ForEach(sources) { source in
                        Label {
                            Text(source.chipTitle)
                        } icon: {
                            Image(symbol: source.symbol)
                        }
                        .font(.haraka.caption)
                        .foregroundStyle(.textSecondary)
                        .padding(.horizontal, Spacing.small)
                        .padding(.vertical, Spacing.xSmall)
                        .background(.surface, in: .capsule)
                        .overlay { Capsule().strokeBorder(.border) }
                    }
                }
                .frame(minHeight: Size.minTouchTarget)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Data Haraka AI uses"))
        .accessibilityValue(Text(verbatim: sources.map { String(localized: $0.chipTitle) }.joined(separator: ", ")))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { openSettings() }
        .accessibilityIdentifier("ai.dataChips")
    }
}

/// One message: the member's on the right in the action colour, Haraka AI's on the left.
private struct AIBubble: View {
    let text: String
    let isFromMember: Bool
    let source: AIReplySource?

    var body: some View {
        HStack {
            if isFromMember { Spacer(minLength: Spacing.columnGap * 2) }
            VStack(alignment: isFromMember ? .trailing : .leading, spacing: Spacing.xSmall) {
                Text(verbatim: text)
                    .font(.haraka.body)
                    .foregroundStyle(isFromMember ? Color.textOnAction : Color.textPrimary)
                    .padding(.horizontal, Spacing.cardGap + 2)
                    .padding(.vertical, Spacing.small + 2)
                    .background(
                        isFromMember ? Color.primaryAction : Color.surface,
                        in: .rect(cornerRadius: Radius.card, style: .continuous)
                    )
                    .overlay {
                        if !isFromMember {
                            RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(.border)
                        }
                    }
                    .textSelection(.enabled)
                if let label = sourceLabel {
                    Text(label)
                        .font(.haraka.caption)
                        .foregroundStyle(.textSecondary)
                }
            }
            if !isFromMember { Spacer(minLength: Spacing.columnGap * 2) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(isFromMember ? "You: \(text)" : "Haraka AI: \(text)"))
    }

    /// Shown only when something other than Gemini answered. Gemini is the normal case.
    private var sourceLabel: LocalizedStringKey? {
        switch source {
        case .cloud, nil: nil
        case .onDevice: "On-device AI"
        case .offline: "Offline coach"
        case .guarded: "Safety check"
        case .safety: "Safety answer"
        }
    }
}

private struct ThinkingRow: View {
    var body: some View {
        HStack(spacing: Spacing.small) {
            ProgressView()
            Text("Haraka AI is thinking…")
                .font(.haraka.subheadline)
                .foregroundStyle(.textSecondary)
        }
        .padding(.vertical, Spacing.small)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ai.thinking")
    }
}

/// The text field and Send button at the bottom of the chat.
private struct AIMessageBar: View {
    @Bindable var store: AICoachStore
    let onSend: () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: Spacing.small) {
            TextField("Ask Haraka AI", text: $store.draft, axis: .vertical)
                .font(.haraka.body)
                .lineLimit(1...5)
                .submitLabel(.send)
                .onSubmit(onSend)
                .padding(.horizontal, Spacing.cardGap + 2)
                .frame(minHeight: Size.minTouchTarget)
                .background(.surface, in: .rect(cornerRadius: Size.minTouchTarget / 2, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Size.minTouchTarget / 2, style: .continuous).strokeBorder(.border)
                }
                .onChange(of: store.draft) {
                    if store.draft.count > HarakaAICoach.maximumQuestionLength {
                        store.draft = String(store.draft.prefix(HarakaAICoach.maximumQuestionLength))
                    }
                }
                .accessibilityIdentifier("ai.input")

            Button(action: onSend) {
                Image(symbol: .sendMessage)
                    // A fixed size so the icon always fits inside its 44-point circle.
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.textOnAction)
                    .frame(width: Size.minTouchTarget, height: Size.minTouchTarget)
                    .background(.primaryAction, in: .circle)
                    .opacity(store.canSend ? 1 : 0.4)
            }
            .disabled(!store.canSend)
            .accessibilityLabel("Send")
            .accessibilityIdentifier("ai.send")
        }
        .padding(.horizontal, Spacing.screenMargin)
    }
}

#Preview {
    NavigationStack {
        AICoachChatView()
    }
    .environment(WellnessStore())
    .environment(HarakaAIStore())
    .environment(WorkoutStore())
    .environment(NutritionStore())
    .environment(AppState())
}
