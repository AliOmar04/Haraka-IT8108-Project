import SwiftUI

/// What the completion overlay says: a short title and an optional line of detail.
struct CompletionMessage: Equatable, Identifiable {
    let id = UUID()
    var title: LocalizedStringResource
    var detail: LocalizedStringResource?

    init(_ title: LocalizedStringResource, detail: LocalizedStringResource? = nil) {
        self.title = title
        self.detail = detail
    }
}

/// A short "it worked" moment shown on top of a screen: a card with a self-drawing tick, a title
/// and a line of detail. It replaces the system alert with a single "OK" button for good news.
/// It closes by itself after a moment (or when tapped), then runs `onFinish` (for example to close
/// the screen). Set the binding to a message to show it.
///
///     .harakaCompletion($completion) { dismiss() }
///
/// For people using VoiceOver, the message is also announced, so nothing is lost by it closing
/// by itself. With Reduce Motion on, it fades instead of popping.
private struct CompletionModifier: ViewModifier {
    @Binding var message: CompletionMessage?
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay {
                if let message {
                    ZStack {
                        Color.black.opacity(0.28)
                            .ignoresSafeArea()
                        card(for: message)
                    }
                    .contentShape(.rect)
                    .onTapGesture { finish() }
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.85)))
                    .task(id: message.id) {
                        AccessibilityNotification.Announcement(String(localized: message.title)).post()
                        try? await Task.sleep(for: .seconds(1.4))
                        if !Task.isCancelled { finish() }
                    }
                }
            }
            .animation(reduceMotion ? nil : Motion.celebrate, value: message)
            .sensoryFeedback(.success, trigger: message?.id) { _, id in id != nil }
    }

    private func card(for message: CompletionMessage) -> some View {
        VStack(spacing: Spacing.small) {
            SuccessCheckmark(tint: .success, size: 72)
                .padding(.bottom, Spacing.xSmall)
            Text(message.title)
                .font(.haraka.title)
                .foregroundStyle(.textPrimary)
                .multilineTextAlignment(.center)
            if let detail = message.detail {
                Text(detail)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(Spacing.cardPadding * 1.5)
        .frame(maxWidth: 320)
        .background(.surface, in: .rect(cornerRadius: Radius.card * 1.5, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 24, y: 10)
        .padding(Spacing.screenMargin)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("completion.overlay")
    }

    private func finish() {
        guard message != nil else { return }
        message = nil
        onFinish()
    }
}

extension View {
    /// Shows a short "it worked" card while `message` is set, then clears it and runs `onFinish`.
    func harakaCompletion(_ message: Binding<CompletionMessage?>, onFinish: @escaping () -> Void = {}) -> some View {
        modifier(CompletionModifier(message: message, onFinish: onFinish))
    }
}

#Preview("CompletionOverlay") {
    @Previewable @State var message: CompletionMessage? = CompletionMessage(
        "Application approved",
        detail: "Reem now has the verified badge and can accept clients."
    )
    Color.appBackground
        .ignoresSafeArea()
        .harakaCompletion($message)
}
