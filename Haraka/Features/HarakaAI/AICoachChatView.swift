import SwiftUI

/// Screen 2.1 AI Coach Chat · Feature F2 ★ · Owner: Naser.
/// The member asks Haraka AI about their day and gets an answer that uses their own numbers
/// (steps, water, meals, sleep, mood). Opened from "Ask Haraka AI" on Home and "Ask AI" in Quick Log.
/// Answers come from Gemini, Apple's on-device model or the offline coach (see `HarakaAI`), and
/// every question goes through `AIGuard` first.
struct AICoachChatView: View {
    @Environment(WellnessStore.self) private var wellness
    @Environment(WorkoutStore.self) private var workouts
    @Environment(AppState.self) private var appState

    @State private var store: AICoachStore

    init(store: AICoachStore = AICoachStore()) {
        _store = State(initialValue: store)
    }

    private static let bottomID = "ai.bottom"

    /// Today's data, read again for every question so new Quick Log entries count straight away.
    private var context: CoachContext {
        CoachContext(
            day: wellness.today(including: workouts.history),
            targets: wellness.targets,
            firstName: appState.currentUser?.name.split(separator: " ").first.map(String.init),
            feelsLikeCelsius: wellness.context.feelsLikeCelsius
        )
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.cardGap) {
                    AIIntroCard(engine: store.engine)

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
        .toolbar {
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

    private var sourceLabel: LocalizedStringKey? {
        switch source {
        case .cloud: "Gemini"
        case .onDevice: "On-device AI"
        case .offline: "Offline coach"
        case .guarded: "Safety check"
        case .safety: "Safety answer"
        case nil: nil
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
        AICoachChatView(store: AICoachStore(service: OfflineAIService(), engine: .offline))
    }
    .environment(WellnessStore())
    .environment(WorkoutStore())
    .environment(AppState())
}
