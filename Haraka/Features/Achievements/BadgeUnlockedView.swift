import SwiftUI

/// Screen 9.2 Badge Unlocked · Goals, Habits & Achievements · Owner: Mohammed.
///
/// A celebration card over the dimmed screen: the badge, why it was earned and its XP. The member
/// can share it to the Community feed or close it.
struct BadgeUnlockedView: View {
    @Environment(CommunityStore.self) private var community
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let badge: Badge
    let onDone: () -> Void

    @State private var hasAppeared = false
    @State private var isSharing = false
    @State private var isShared = false
    @State private var didFail = false
    @AccessibilityFocusState private var isTitleFocused: Bool

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            // Scrolls only when the text is too large to fit.
            ViewThatFits(in: .vertical) {
                card
                ScrollView { card }
            }
            .frame(maxWidth: 400)
            .padding(Spacing.columnGap)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .sensoryFeedback(.success, trigger: hasAppeared)
        .onAppear {
            withAnimation(reduceMotion ? nil : Motion.celebrate) { hasAppeared = true }
            isTitleFocused = true
        }
    }

    private var card: some View {
        VStack(spacing: Spacing.cardGap) {
            BadgeMedal(badge: badge, isEarned: true, size: 112)
                .scaleEffect(hasAppeared ? 1 : 0.6)
            Text("Badge unlocked!")
                .font(.haraka.title)
                .foregroundStyle(.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isTitleFocused)
                .accessibilityIdentifier("badgeUnlocked.heading")
            Text(badge.title)
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)
                .accessibilityIdentifier("badgeUnlocked.badge")
            Text(badge.reason)
                .font(.haraka.subheadline)
                .foregroundStyle(.textSecondary)
            Text("+\(badge.xp) XP")
                .font(.haraka.pill)
                .foregroundStyle(.surface)
                .padding(.horizontal, Spacing.cardPadding)
                .frame(minHeight: Size.pillHeight)
                .background(.textPrimary, in: .capsule)
            if didFail {
                Text("Your badge couldn't be shared. Check your internet connection and try again.")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.alert)
            }
            PrimaryButton(
                "Share to Community", symbol: .share, isLoading: isSharing, isSuccess: isShared, successTitle: "Shared",
                action: share
            )
            .accessibilityIdentifier("badgeUnlocked.share")
            Button("Done", action: onDone)
                .font(.haraka.button)
                .foregroundStyle(.textLink)
                .frame(minWidth: Size.minTouchTarget, minHeight: Size.minTouchTarget)
                .contentShape(.rect)
                .accessibilityIdentifier("badgeUnlocked.done")
        }
        .multilineTextAlignment(.center)
        .padding(Spacing.columnGap)
        .frame(maxWidth: .infinity)
        .background(.surface, in: .rect(cornerRadius: Radius.card * 1.5, style: .continuous))
    }

    private func share() {
        isSharing = true
        didFail = false
        Task {
            var post = PostDraft()
            post.text = String(localized: "I just earned the \(String(localized: badge.title)) badge on Haraka! \(String(localized: badge.reason))")
            do {
                try await community.publish(post)
                isShared = true
            } catch {
                didFail = true
            }
            isSharing = false
        }
    }
}

#Preview {
    BadgeUnlockedView(badge: .earlyBird) {}.habitPreviewStores()
}

#Preview("Dark") {
    BadgeUnlockedView(badge: .hydrated) {}.habitPreviewStores().preferredColorScheme(.dark)
}
