import MapKit
import SwiftUI

/// Screen 5.2 Activity Details · Feature F5 · Owner: Mohammed.
///
/// Everything needed to decide whether to join: the route, the host (with a verified badge for
/// trust), the key facts, the heat and safety note, and who is going, with one primary button.
struct ActivityDetailsView: View {
    @Environment(GroupActivityStore.self) private var store
    @Environment(AppState.self) private var appState
    @Environment(\.floatingTabBarHeight) private var tabBarHeight
    let activityID: GroupActivity.ID

    @State private var isWorking = false
    @State private var isConfirmingLeave = false
    /// The live session shown full screen (Screen 5.3), if the member has opened it.
    @State private var liveSession: LiveSessionStore?
    @State private var errorMessage: LocalizedStringResource?

    var body: some View {
        if let activity = store.activity(id: activityID) {
            content(activity)
        } else {
            ContentUnavailableView {
                Label("Activity not found", symbol: .community)
            } description: {
                Text("It may have been cancelled.")
            }
        }
    }

    private func content(_ activity: GroupActivity) -> some View {
        ScrollView {
            // iPhone: one column, as in the prototype. iPad: route and host on the left,
            // facts and who is going on the right.
            AdaptiveColumns {
                RouteMap(activity: activity)

                VStack(alignment: .leading, spacing: Spacing.small) {
                    Text(verbatim: "\(activity.title) – \(activity.place)")
                        .font(.haraka.largeTitle)
                        .foregroundStyle(.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    ActivityBadges(activity: activity)
                }

                hostRow(activity.host)
            } trailing: {
                facts(activity)

                if let note = activity.safetyNote {
                    SafetyNote(text: note)
                }

                ParticipantsRow(count: activity.participantCount) {
                    if activity.isFull {
                        Text("\(activity.participantCount) going · full")
                    } else {
                        Text("\(activity.participantCount) going · ^[\(activity.spotsLeft) spot](inflect: true) left")
                    }
                }
                .accessibilityIdentifier("activity.participants")
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .background(.appBackground)
        .safeAreaBar(edge: .bottom) {
            joinControl(activity)
                .harakaAnimation(Motion.celebrate, value: store.isJoined(activity))
                .sensoryFeedback(.success, trigger: store.isJoined(activity)) { _, joined in joined }
                .frame(maxWidth: Size.controlMaxWidth)
                .screenMargins()
                .padding(.top, Spacing.small)
                // Sits above the floating tab bar, which this screen is pushed under.
                .padding(.bottom, tabBarHeight + Spacing.small)
        }
        .navigationTitle(activity.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: shareText(activity)) {
                    Label("Share", symbol: .share)
                }
                .accessibilityIdentifier("activity.share")
            }
        }
        .fullScreenCover(item: $liveSession) { session in
            LiveSessionFlow(session: session)
        }
        .confirmationDialog("Leave this activity?", isPresented: $isConfirmingLeave, titleVisibility: .visible) {
            Button("Leave Activity", role: .destructive) {
                run { try await store.leave(activity) }
            }
            Button("Stay", role: .cancel) {}
        } message: {
            Text("Your spot will be given to someone else.")
        }
        .alert(
            Text("Something went wrong"),
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            if let errorMessage { Text(errorMessage) }
        }
    }

    // MARK: Parts

    @ViewBuilder
    private func hostRow(_ host: ActivityHost) -> some View {
        let row = HStack(spacing: Spacing.cardGap) {
            Image(symbol: .profile)
                .font(.haraka.headline)
                .foregroundStyle(.ai)
                .frame(width: Size.iconCircle, height: Size.iconCircle)
                .background(.indigoTint, in: .circle)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("Hosted by \(host.name)")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                hostSubtitle(host)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if host.isVerifiedCoach {
                Image(symbol: .disclosure)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, Spacing.xSmall)
        .contentShape(.rect)

        if host.isVerifiedCoach {
            // Verified coaches have a profile (Feature 14, Screen 14.2).
            NavigationLink(value: TrainDestination.expertProfile(name: host.name)) { row }
                .buttonStyle(.plain)
                .accessibilityIdentifier("activity.host")
        } else {
            row
        }
    }

    private func hostSubtitle(_ host: ActivityHost) -> Text {
        let role = host.isVerifiedCoach ? Text("Verified coach") : Text("Community host")
        guard let rating = host.rating else { return role }
        let score = rating.formatted(.number.precision(.fractionLength(1)))
        return Text("\(role) · \(score) \(Image(symbol: .rating))")
            // VoiceOver would read the star icon as "Favorite".
            .accessibilityLabel(Text("\(role), rated \(score) out of 5"))
    }

    private func facts(_ activity: GroupActivity) -> some View {
        HarakaCard {
            VStack(spacing: Spacing.small) {
                factRow("Date & time", ActivityFormat.when(activity.startDate))
                if let distance = activity.distanceKm {
                    let length = ActivityFormat.routeLength(distance)
                    factRow("Distance", activity.routeNote.map { "\(length) · \($0)" } ?? length)
                }
                if let pace = activity.pace {
                    factRow("Pace", "\(String(localized: activity.level.title)) · \(pace)")
                }
                factRow("Meeting point", activity.meetingPoint)
            }
        }
    }

    private func factRow(_ label: LocalizedStringKey, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.cardGap) {
            Text(label)
                .font(.haraka.body)
                .foregroundStyle(.textSecondary)
            Spacer(minLength: Spacing.small)
            Text(verbatim: value)
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func joinControl(_ activity: GroupActivity) -> some View {
        if store.isJoined(activity) {
            VStack(spacing: Spacing.small) {
                if store.canOpenLiveSession(activity) {
                    PrimaryButton("Join Live Session", symbol: .play) {
                        liveSession = store.makeLiveSession(
                            for: activity,
                            memberName: appState.currentUser?.name ?? String(localized: "Member")
                        )
                    }
                    .accessibilityIdentifier("activity.liveSession")
                } else if activity.route.count > 1 {
                    Text("The live session opens 30 minutes before the start.")
                        .font(.haraka.caption)
                        .foregroundStyle(.textSecondary)
                        .accessibilityIdentifier("activity.liveSessionLater")
                }
                SecondaryButton("You're going · Leave", symbol: .done) {
                    isConfirmingLeave = true
                }
                .disabled(isWorking)
                .accessibilityIdentifier("activity.leave")
            }
            .transition(.scale(scale: 0.92).combined(with: .opacity))
        } else if activity.isFull {
            PrimaryButton("Activity Full") {}
                .disabled(true)
                .accessibilityIdentifier("activity.full")
        } else {
            PrimaryButton("Join Activity") {
                run { try await store.join(activity) }
            }
            .disabled(isWorking)
            .transition(.scale(scale: 0.92).combined(with: .opacity))
            .accessibilityIdentifier("activity.joinActivity")
        }
    }

    private func shareText(_ activity: GroupActivity) -> String {
        String(localized: "Join me at \(activity.title) – \(activity.place), \(ActivityFormat.when(activity.startDate)). Meeting point: \(activity.meetingPoint). Found on Haraka.")
    }

    /// Runs a join or leave, showing an error if it fails.
    private func run(_ action: @escaping () async throws -> Void) {
        isWorking = true
        Task {
            do {
                try await action()
            } catch GroupActivityError.full {
                errorMessage = "This activity is full."
            } catch {
                errorMessage = "Please try again."
            }
            isWorking = false
        }
    }
}

/// A small, non-interactive map of the route with Start and Finish (or just the meeting point).
private struct RouteMap: View {
    let activity: GroupActivity

    var body: some View {
        Map(
            initialPosition: activity.route.count > 1 ? .region(LiveSessionMath.region(fitting: activity.route)) : .automatic,
            interactionModes: []
        ) {
            if let start = activity.route.first, let finish = activity.route.last, activity.route.count > 1 {
                MapPolyline(coordinates: activity.route.map(\.coordinate))
                    .stroke(Color.igniteStrong, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [2, 7]))
                Annotation("Start", coordinate: start.coordinate) {
                    RoutePin(symbol: .meetingPoint)
                }
                Annotation("Finish", coordinate: finish.coordinate) {
                    RoutePin(symbol: .finish)
                }
            } else {
                Annotation(activity.meetingPoint, coordinate: activity.location.coordinate) {
                    RoutePin(symbol: .meetingPoint)
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .frame(height: 200)
        .clipShape(.rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(.border)
        }
        .accessibilityLabel(Text("Route map from \(activity.meetingPoint)"))
        .accessibilityIdentifier("activity.routeMap")
    }
}

private struct RoutePin: View {
    let symbol: AppSymbol

    var body: some View {
        Image(symbol: symbol)
            .font(.haraka.subheadline)
            .foregroundStyle(.igniteStrong)
            .frame(width: 32, height: 32)
            .background(.surface, in: .circle)
            .overlay { Circle().strokeBorder(Color.primaryAction, lineWidth: 2) }
    }
}

/// The host's heat, hydration and safety note, in the Lagoon (water) colours.
private struct SafetyNote: View {
    let text: String

    var body: some View {
        HStack(spacing: Spacing.cardGap) {
            Image(symbol: .water)
                .font(.title3)
                .foregroundStyle(.lagoonStrong)
                .accessibilityHidden(true)
            Text(verbatim: text)
                .font(.haraka.body)
                .foregroundStyle(.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Spacing.cardGap)
        .background(.lagoonTint, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(.lagoonBase.opacity(0.4))
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("Activity Details") {
    NavigationStack {
        ActivityDetailsView(activityID: "sunset-walk-bahrain-bay")
    }
    .environment(PreviewStores.groupActivities())
    .environment(AppState())
    .environment(WorkoutStore())
}

#Preview("Activity Details — Dark") {
    NavigationStack {
        ActivityDetailsView(activityID: "sunrise-yoga-arad-fort")
    }
    .environment(PreviewStores.groupActivities())
    .environment(AppState())
    .environment(WorkoutStore())
    .preferredColorScheme(.dark)
}

/// Stores with their sample data already loaded, for previews.
@MainActor
enum PreviewStores {
    static func groupActivities() -> GroupActivityStore {
        let store = GroupActivityStore()
        Task { await store.load() }
        return store
    }
}
