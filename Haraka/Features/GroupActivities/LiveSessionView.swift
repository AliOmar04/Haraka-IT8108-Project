import MapKit
import SwiftUI

/// The full-screen flow for a live session: the live map (5.3), then the Workout Summary (4.3)
/// when the member ends it. Presented with `fullScreenCover` from Activity Details, so the tab
/// bar is hidden while the session runs, like Active Workout.
struct LiveSessionFlow: View {
    @Environment(WorkoutStore.self) private var workouts
    @Environment(\.dismiss) private var dismiss

    let session: LiveSessionStore
    /// Set when the member ends the session; switches the flow to the Summary.
    @State private var finished: CompletedWorkout?

    var body: some View {
        NavigationStack {
            if let finished {
                WorkoutSummaryView(workout: finished) { workout in
                    try await workouts.save(workout)
                    dismiss()
                }
                .transition(.opacity)
            } else {
                LiveSessionView(session: session) { workout in
                    withAnimation { finished = workout }
                }
            }
        }
    }
}

/// Screen 5.3 Live Group Session · Feature F5 · Owner: Mohammed.
///
/// The advanced real-time feature: everyone's position on the map, the member's own distance,
/// pace and time, a mini leaderboard and the latest message, with SOS, Pause and End.
/// Location is only shared while the session runs.
struct LiveSessionView: View {
    let session: LiveSessionStore
    /// Called with the finished workout when the member ends the session.
    let onEnd: (CompletedWorkout) -> Void

    @State private var isChatOpen = false
    @State private var isConfirmingSOS = false
    @State private var isConfirmingEnd = false

    var body: some View {
        ScrollView {
            // iPhone: one column, as in the prototype. iPad: the map on the left, and the
            // stats, leaderboard and message on the right.
            AdaptiveColumns {
                statusRow
                LiveMap(session: session)
            } trailing: {
                stats
                leaderboard
                ticker
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .background(.appBackground)
        .safeAreaBar(edge: .bottom) {
            controls
                .frame(maxWidth: Size.controlMaxWidth)
                .screenMargins()
                .padding(.vertical, Spacing.small)
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await session.run() }
        .sheet(isPresented: $isChatOpen) {
            LiveChatSheet(session: session)
        }
        .confirmationDialog("Send an SOS?", isPresented: $isConfirmingSOS, titleVisibility: .visible) {
            Button("Send SOS", role: .destructive) {
                Task { await session.sendSOS() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your location is shared with the group, including the host, so they can find you.")
        }
        .confirmationDialog("End this session?", isPresented: $isConfirmingEnd, titleVisibility: .visible) {
            Button("End Session", role: .destructive) {
                Task { onEnd(await session.end()) }
            }
            Button("Keep Going", role: .cancel) {}
        } message: {
            Text("Your time is saved, and you stop sharing your location.")
        }
        .alert(
            "SOS sent",
            isPresented: Binding(get: { session.didSendSOS }, set: { if !$0 { session.dismissSOSConfirmation() } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The group can see where you are.")
        }
    }

    // MARK: Parts

    /// 1 · The LIVE pill with the member count, and the chat button.
    private var statusRow: some View {
        HStack {
            HStack(spacing: Spacing.small) {
                Circle()
                    .fill(statusTint)
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                statusText
                    .font(.haraka.pill)
                    .foregroundStyle(statusTint)
            }
            .padding(.horizontal, Spacing.cardGap)
            .frame(minHeight: Size.pillHeight)
            .background(statusBackground, in: .capsule)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("live.status")

            Spacer()

            Button {
                isChatOpen = true
            } label: {
                Image(symbol: .messages)
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .frame(width: Size.minTouchTarget, height: Size.minTouchTarget)
                    .background(.surface, in: .circle)
                    .overlay { Circle().strokeBorder(.border) }
            }
            .accessibilityLabel("Group chat")
            .accessibilityIdentifier("live.chat")
        }
    }

    private var statusText: Text {
        session.phase == .paused
            ? Text("PAUSED")
            : Text("LIVE · \(session.memberCount) members")
    }

    private var statusTint: Color { session.phase == .paused ? .textSecondary : .coralStrong }
    private var statusBackground: Color { session.phase == .paused ? .border : .coralTint }

    /// 3 · Distance, average pace and time.
    private var stats: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: Spacing.tileGap) {
                LiveStat(label: "Distance", value: Text("\(session.distanceKm, format: .number.precision(.fractionLength(2))) km"))
                    .accessibilityIdentifier("live.distance")
                if session.activity.type == .cycle {
                    LiveStat(label: "Avg speed", value: session.averageSpeed(at: context.date).map {
                        Text("\($0, format: .number.precision(.fractionLength(1))) km/h")
                    } ?? Text(verbatim: "–"))
                        .accessibilityIdentifier("live.pace")
                } else {
                    LiveStat(label: "Avg pace", value: Text(verbatim: session.averagePaceText(at: context.date)))
                        .accessibilityIdentifier("live.pace")
                }
                LiveStat(label: "Time", value: Text(verbatim: LiveSessionMath.clockText(session.elapsed(at: context.date))))
                    .accessibilityIdentifier("live.time")
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 4 · The top of the leaderboard, and the member's own row if they are further down.
    private var leaderboard: some View {
        HarakaCard(padding: 0) {
            VStack(spacing: 0) {
                let rows = session.miniLeaderboard
                ForEach(rows) { row in
                    LeaderboardRowView(row: row)
                    if row.id != rows.last?.id { Divider() }
                }
            }
        }
        .clipShape(.rect(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("live.leaderboard")
    }

    /// 5 · The latest chat or SOS message. Tapping it opens the chat.
    private var ticker: some View {
        Button {
            isChatOpen = true
        } label: {
            let message = session.latestMessage
            let isSOS = message?.kind == .sos
            HStack(spacing: Spacing.cardGap) {
                Image(symbol: isSOS ? .sos : .comment)
                    .font(.haraka.headline)
                    .foregroundStyle(isSOS ? .coralStrong : .indigoStrong)
                    .accessibilityHidden(true)
                if let message {
                    Text(verbatim: message.kind == .sos ? message.text : "\(message.authorName): “\(message.text)”")
                        .font(.haraka.body)
                        .foregroundStyle(.textPrimary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text("No messages yet")
                        .font(.haraka.body)
                        .foregroundStyle(.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(Spacing.cardGap)
            .background(isSOS ? .coralTint : .indigoTint, in: .rect(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder((isSOS ? Color.coralBase : Color.indigoBase).opacity(0.5))
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the group chat")
        .accessibilityIdentifier("live.ticker")
    }

    /// 6 · SOS, Pause (or Resume) and End.
    private var controls: some View {
        HStack(spacing: Spacing.cardGap) {
            Button {
                isConfirmingSOS = true
            } label: {
                Label("SOS", symbol: .sos)
                    .font(.haraka.button)
                    .foregroundStyle(.coralStrong)
                    .frame(maxWidth: .infinity, minHeight: Size.primaryButtonHeight)
                    .background(.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                            .strokeBorder(.coralStrong, lineWidth: 1.5)
                    }
            }
            .accessibilityIdentifier("live.sos")

            // The word must never wrap ("Re-sume"), so the label shrinks a little instead.
            Group {
                if session.phase == .paused {
                    SecondaryButton("Resume", symbol: .play) { session.resume() }
                        .accessibilityIdentifier("live.resume")
                } else {
                    SecondaryButton("Pause", symbol: .pause) { session.pause() }
                        .accessibilityIdentifier("live.pause")
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            PrimaryButton("End", symbol: .stop) { isConfirmingEnd = true }
                .accessibilityIdentifier("live.end")
        }
    }
}

// MARK: - Pieces

/// A label above a big number, like the tiles in the prototype.
private struct LiveStat: View {
    let label: LocalizedStringKey
    let value: Text

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            Text(label)
                .font(.haraka.subheadline)
                .foregroundStyle(.textSecondary)
                .lineLimit(1)
            value
                .font(.haraka.statValue)
                .foregroundStyle(.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .padding(Spacing.cardGap)
        .frame(maxWidth: .infinity, minHeight: Size.statTileHeight, maxHeight: .infinity, alignment: .topLeading)
        .background(.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(.border)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct LeaderboardRowView: View {
    let row: LeaderboardRow

    var body: some View {
        HStack(spacing: Spacing.cardGap) {
            Text(row.rank, format: .number)
                .font(.haraka.headline)
                .frame(width: 24, alignment: .leading)
            Circle()
                .fill(.indigoTint)
                .frame(width: Size.iconCircle, height: Size.iconCircle)
                .overlay {
                    Image(symbol: .profile)
                        .foregroundStyle(.indigoStrong)
                }
                .accessibilityHidden(true)
            Text(row.isYou ? "You" : LocalizedStringKey(row.participant.name))
                .font(.haraka.body)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(row.participant.distanceKm, format: .number.precision(.fractionLength(2))) km")
                .font(.haraka.headline)
                .monospacedDigit()
        }
        .foregroundStyle(row.isYou ? Color.igniteStrong : .textPrimary)
        .padding(.horizontal, Spacing.cardPadding)
        .padding(.vertical, Spacing.small)
        .frame(maxWidth: .infinity)
        .background(row.isYou ? Color.igniteTint : .clear)
        .accessibilityElement(children: .combine)
    }
}

/// 2 · The route with Start and Finish, the other members and the member themself.
private struct LiveMap: View {
    let session: LiveSessionStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        let route = session.activity.route
        Map(initialPosition: .region(Self.region(fitting: route))) {
            if route.count > 1, let start = route.first, let finish = route.last {
                MapPolyline(coordinates: route.map(\.coordinate))
                    .stroke(Color.igniteStrong, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [2, 7]))
                Annotation("Start", coordinate: start.coordinate) { MapPin(symbol: .meetingPoint) }
                Annotation("Finish", coordinate: finish.coordinate) { MapPin(symbol: .finish) }
            }
            ForEach(session.others) { member in
                if let position = member.position {
                    Annotation(member.name, coordinate: position.coordinate) {
                        MapPin(symbol: .profile)
                    }
                }
            }
            if let position = session.position {
                Annotation("You", coordinate: position.coordinate) {
                    MapPin(symbol: .profile, isYou: true)
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .frame(height: horizontalSizeClass == .regular ? 520 : 250)
        .clipShape(.rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(.border)
        }
        .accessibilityLabel(Text("Live map of the group"))
        .accessibilityIdentifier("live.map")
    }

    /// The area around the route, with some room at the edges.
    private static func region(fitting route: [GeoPoint]) -> MKCoordinateRegion {
        guard let first = route.first else {
            return MKCoordinateRegion(center: LocationProvider.fallback.coordinate,
                                      span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05))
        }
        var (minLat, maxLat, minLon, maxLon) = (first.latitude, first.latitude, first.longitude, first.longitude)
        for point in route {
            minLat = min(minLat, point.latitude); maxLat = max(maxLat, point.latitude)
            minLon = min(minLon, point.longitude); maxLon = max(maxLon, point.longitude)
        }
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2),
            span: MKCoordinateSpan(latitudeDelta: max((maxLat - minLat) * 1.5, 0.01),
                                   longitudeDelta: max((maxLon - minLon) * 1.5, 0.01))
        )
    }
}

private struct MapPin: View {
    let symbol: AppSymbol
    var isYou = false

    var body: some View {
        Image(symbol: symbol)
            .font(.haraka.subheadline)
            .foregroundStyle(isYou ? Color.indigoStrong : .igniteStrong)
            .frame(width: isYou ? 40 : 32, height: isYou ? 40 : 32)
            .background(isYou ? Color.indigoTint : .surface, in: .circle)
            .overlay { Circle().strokeBorder(isYou ? Color.indigoStrong : .primaryAction, lineWidth: 2) }
    }
}

// MARK: - Chat

/// The session chat: every message in the session, and a field to write one.
struct LiveChatSheet: View {
    let session: LiveSessionStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""

    var body: some View {
        NavigationStack {
            List {
                if session.messages.isEmpty {
                    Text("No messages yet")
                        .foregroundStyle(.textSecondary)
                }
                ForEach(session.messages) { message in
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        HStack {
                            Text(message.authorID == session.memberID ? "You" : LocalizedStringKey(message.authorName))
                                .font(.haraka.headline)
                            Spacer()
                            Text(message.sentAt, format: .dateTime.hour().minute())
                                .font(.haraka.caption)
                                .foregroundStyle(.textSecondary)
                        }
                        Text(verbatim: message.text)
                            .font(.haraka.body)
                            .foregroundStyle(message.kind == .sos ? Color.coralStrong : .textPrimary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .navigationTitle("Group Chat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: Spacing.small) {
                    TextField("Message the group", text: $draft)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.send)
                        .onSubmit(send)
                        .accessibilityIdentifier("live.chat.field")
                    Button(action: send) {
                        Image(symbol: .send)
                            .font(.title)
                            .foregroundStyle(.primaryAction)
                    }
                    .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityLabel("Send")
                    .accessibilityIdentifier("live.chat.send")
                }
                .padding(Spacing.screenMargin)
                .background(.bar)
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func send() {
        let text = draft
        draft = ""
        Task { await session.send(text) }
    }
}

// MARK: - Previews

@MainActor
private func previewSession() -> LiveSessionStore {
    let activity = SampleGroupActivities.activities(around: .now)[0]
    return LiveSessionStore(
        activity: activity,
        memberName: "Naser",
        service: MockLiveSessionService(),
        positionSource: SimulatedPositionSource.sample
    )
}

#Preview("Live Session") {
    LiveSessionFlow(session: previewSession())
        .environment(WorkoutStore())
}

#Preview("Live Session — Dark") {
    LiveSessionFlow(session: previewSession())
        .environment(WorkoutStore())
        .preferredColorScheme(.dark)
}
