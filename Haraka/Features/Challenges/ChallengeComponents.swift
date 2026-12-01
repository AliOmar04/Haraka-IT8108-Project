import SwiftUI

// Pieces shared by the challenge screens (10.1, 10.2 and 10.3).

/// Screens pushed from the Community tab by Feature 10.
enum ChallengeRoute: Hashable {
    /// Screen 10.3 Challenge Leaderboard.
    case leaderboard(Challenge.ID)
    /// The challenge's group chat (Screen 12.2, Feature 12).
    case chat(name: String)

    @ViewBuilder
    var screen: some View {
        switch self {
        case .leaderboard(let id):
            ChallengeLeaderboardView(challengeID: id)
        case .chat(let name):
            PlaceholderScreen(title: "\(name)", screen: "12.2 Group Chat", feature: "F12", owner: "Khalid")
        }
    }
}

/// A small capsule such as "4 days left" or "Team".
struct ChallengeBadge: View {
    let text: Text

    var body: some View {
        text
            .font(.haraka.caption)
            .foregroundStyle(.textPrimary)
            .padding(.horizontal, Spacing.small)
            .padding(.vertical, Spacing.xSmall)
            .background(.border, in: .capsule)
    }
}

/// A round placeholder avatar (profile photos arrive with Feature 1).
struct AvatarCircle: View {
    var size: CGFloat = Size.iconCircle

    var body: some View {
        Image(symbol: .profile)
            .font(.haraka.subheadline)
            .foregroundStyle(.ai)
            .frame(width: size, height: size)
            .background(.indigoTint, in: .circle)
            .accessibilityHidden(true)
    }
}

/// A thin progress bar from 0 to 1.
struct ChallengeProgressBar: View {
    let value: Double

    var body: some View {
        Capsule()
            .fill(Color.border)
            .frame(height: 8)
            .overlay(alignment: .leading) {
                GeometryReader { geometry in
                    Capsule()
                        .fill(Color.primaryAction)
                        .frame(width: geometry.size.width * min(max(value, 0), 1))
                }
            }
            .accessibilityHidden(true)
    }
}

/// A dark confirmation message, e.g. "You moved up to #2!".
struct ChallengeToast: View {
    let symbol: AppSymbol
    let message: String

    var body: some View {
        HStack(spacing: Spacing.cardGap) {
            Image(symbol: symbol)
                .accessibilityHidden(true)
            Text(verbatim: message)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.haraka.subheadline)
        // Text Primary fill with Surface text: Ink and white, inverted in dark mode.
        .foregroundStyle(Color.surface)
        .padding(Spacing.cardPadding)
        .background(Color.textPrimary, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("leaderboard.toast")
    }
}
