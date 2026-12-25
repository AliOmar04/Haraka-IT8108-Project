import CoreLocation
import SwiftUI

// Pieces shared by the map preview card (5.1) and the details screen (5.2).

/// The card shown at the bottom of the map when a pin is tapped: what, when, how far,
/// who's going, and Join. Tapping the top part opens the details.
struct ActivityPreviewCard: View {
    let activity: GroupActivity
    /// The member's location, or `nil` if it isn't known (distances then use central Manama).
    let from: CLLocation?

    private var summary: String {
        let distanceAway = ActivityFormat.distance(activity.distance(from: from ?? LocationProvider.fallback))
        let away = from == nil
            ? String(localized: "\(distanceAway) from central Manama")
            : String(localized: "\(distanceAway) away")
        let length = activity.distanceKm.map { ActivityFormat.routeLength($0) }
        return [ActivityFormat.when(activity.startDate), length, away]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                NavigationLink(value: ActivityDetailsRoute(id: activity.id)) {
                    HStack(alignment: .top, spacing: Spacing.small) {
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            Text(verbatim: "\(activity.title) · \(activity.place)")
                                .font(.haraka.headline)
                                .foregroundStyle(.textPrimary)
                            Text(verbatim: summary)
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                            ActivityBadges(activity: activity)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Image(symbol: .disclosure)
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows the activity details")
                .accessibilityIdentifier("activity.preview")

                HStack(spacing: Spacing.cardGap) {
                    ParticipantsRow(count: activity.participantCount) {
                        Text("\(activity.participantCount) joined")
                    }
                    Spacer(minLength: 0)
                    JoinButton(activity: activity)
                }
            }
        }
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
    }
}

/// Small capsules for the level and, if it applies, "Women-only".
struct ActivityBadges: View {
    let activity: GroupActivity

    var body: some View {
        HStack(spacing: Spacing.xSmall) {
            badge(Text(activity.level.title))
            if activity.isWomenOnly {
                badge(Text("Women-only"))
            }
        }
    }

    private func badge(_ text: Text) -> some View {
        text
            .font(.haraka.caption)
            .foregroundStyle(.textPrimary)
            .padding(.horizontal, Spacing.small)
            .padding(.vertical, Spacing.xSmall)
            .background(.border, in: .capsule)
    }
}

/// Up to three avatar circles followed by a label such as "12 joined".
struct ParticipantsRow<Label: View>: View {
    let count: Int
    @ViewBuilder var label: Label

    var body: some View {
        HStack(spacing: Spacing.small) {
            HStack(spacing: -10) {
                ForEach(0..<min(count, 3), id: \.self) { _ in
                    Image(symbol: .profile)
                        .symbolVariant(.fill)
                        .font(.haraka.caption)
                        .foregroundStyle(.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(.border, in: .circle)
                        .overlay { Circle().strokeBorder(.surface, lineWidth: 2) }
                }
            }
            .accessibilityHidden(true)

            label
                .font(.haraka.subheadline)
                .foregroundStyle(.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Join / Joined / Full, used on the preview card. Joining reserves a spot through the store.
struct JoinButton: View {
    @Environment(GroupActivityStore.self) private var store
    let activity: GroupActivity

    @State private var isWorking = false
    @State private var errorMessage: LocalizedStringResource?

    var body: some View {
        Group {
            if store.isJoined(activity) {
                Label("Joined", symbol: .done)
                    .font(.haraka.pill)
                    .foregroundStyle(.success)
                    .padding(.horizontal, Spacing.cardPadding)
                    .frame(minHeight: Size.minTouchTarget)
                    .accessibilityIdentifier("activity.joined")
            } else if activity.isFull {
                Text("Full")
                    .font(.haraka.pill)
                    .foregroundStyle(.textSecondary)
                    .padding(.horizontal, Spacing.cardPadding)
                    .frame(minHeight: Size.minTouchTarget)
                    .accessibilityIdentifier("activity.full")
            } else {
                Button {
                    join()
                } label: {
                    Text("Join")
                        .font(.haraka.button)
                        .foregroundStyle(.textOnAction)
                        .padding(.horizontal, Spacing.cardPadding * 1.5)
                        .frame(minHeight: Size.minTouchTarget)
                        .background(.primaryAction, in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .disabled(isWorking)
                .accessibilityLabel(Text("Join \(activity.title)"))
                .accessibilityIdentifier("activity.join")
            }
        }
        .alert(
            Text("Couldn't join"),
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            if let errorMessage { Text(errorMessage) }
        }
    }

    private func join() {
        isWorking = true
        Task {
            do {
                try await store.join(activity)
            } catch GroupActivityError.full {
                errorMessage = "This activity is full."
            } catch {
                errorMessage = "Please try again."
            }
            isWorking = false
        }
    }
}

/// A short warning in the Coral alert colours: an icon, what is wrong, and an optional button.
struct NoticeBanner<Action: View>: View {
    let symbol: AppSymbol
    let text: LocalizedStringKey
    @ViewBuilder var action: Action

    var body: some View {
        HStack(spacing: Spacing.cardGap) {
            Image(symbol: symbol)
                .font(.haraka.headline)
                .foregroundStyle(.alert)
                .accessibilityHidden(true)
            Text(text)
                .font(.haraka.subheadline)
                .foregroundStyle(.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            action
        }
        .padding(Spacing.cardGap)
        .background(.coralTint, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Color.alert.opacity(0.35))
        }
        .accessibilityElement(children: .contain)
    }
}

extension NoticeBanner where Action == EmptyView {
    init(symbol: AppSymbol, text: LocalizedStringKey) {
        self.init(symbol: symbol, text: text) { EmptyView() }
    }
}

/// Says location is off and what that means here, with a button to this app's page in Settings
/// (iOS only asks for permission once, so Settings is the only way back).
struct LocationOffNotice: View {
    @Environment(\.openURL) private var openURL
    let text: LocalizedStringKey

    var body: some View {
        NoticeBanner(symbol: .locationOff, text: text) {
            PillButton("Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .accessibilityIdentifier("location.openSettings")
        }
        .accessibilityIdentifier("location.off")
    }
}

#Preview("Notices") {
    VStack(spacing: Spacing.cardGap) {
        LocationOffNotice(text: "Location is off. Distances are from central Manama.")
        NoticeBanner(symbol: .offline, text: "Can't reach the group. Your time still counts, and we keep trying.")
    }
    .padding(Spacing.screenMargin)
    .frame(maxHeight: .infinity)
    .background(.appBackground)
}
