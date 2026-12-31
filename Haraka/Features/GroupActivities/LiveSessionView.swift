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
                } onClose: {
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
    @State private var isSendingSOS = false

    var body: some View {
        ScrollView {
            // iPhone: one column, as in the prototype. iPad: the map on the left, and the
            // stats, leaderboard and message on the right.
            AdaptiveColumns {
                statusRow
                notices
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
        // A locked phone stops sending positions, so the screen stays on while the session is open.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .sheet(isPresented: $isChatOpen) {
            LiveChatSheet(session: session)
        }
        .confirmationDialog("Send an SOS?", isPresented: $isConfirmingSOS, titleVisibility: .visible) {
            Button("Send SOS", role: .destructive) {
                sendSOS()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if session.position == nil {
                Text("Your location isn't known, so the group will see that you need help but not where you are.")
            } else {
                Text("Your location is shared with the group, including the host, so they can find you.")
            }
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
            Text(session.sosResult == .failed ? "SOS not sent" : "SOS sent"),
            isPresented: Binding(get: { session.sosResult != nil }, set: { if !$0 { session.dismissSOSResult() } }),
            presenting: session.sosResult
        ) { result in
            if result == .failed {
                Button("Try Again") { sendSOS(after: .milliseconds(600)) }
                Button("Cancel", role: .cancel) {}
            } else {
                Button("OK", role: .cancel) {}
            }
        } message: { result in
            switch result {
            case .sentWithLocation:
                Text("The group can see where you are.")
            case .sentWithLastLocation:
                Text("The group can see the last place your phone knew, not where you are now.")
            case .sentWithoutLocation:
                Text("The group knows you need help, but not where you are. Tell them in the chat. In an emergency, call 999.")
            case .failed:
                Text("The group didn't get it. Check your internet connection and try again. In an emergency, call 999.")
            }
        }
    }

    /// - Parameter delay: lets the "SOS not sent" alert finish closing before trying again. If the
    ///   new try failed while it was still closing, the member would never be told.
    private func sendSOS(after delay: Duration = .zero) {
        guard !isSendingSOS else { return }
        isSendingSOS = true
        Task {
            try? await Task.sleep(for: delay)
            await session.sendSOS()
            isSendingSOS = false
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

    /// What isn't working right now: no location, or no connection to the group.
    @ViewBuilder
    private var notices: some View {
        if session.isLocationOff {
            LocationOffNotice(text: "Location is off. The group can't see where you are, and your distance isn't counted.")
        }
        if session.isOffline {
            NoticeBanner(symbol: .offline, text: "Can't reach the group. Your time still counts, and we keep trying.")
                .accessibilityIdentifier("live.offline")
        }
    }

    private var statusText: Text {
        session.phase == .paused
            ? Text("PAUSED")
            : Text("LIVE · ^[\(session.memberCount) member](inflect: true)")
    }

    private var statusTint: Color { session.phase == .paused ? .textSecondary : .coralStrong }
    private var statusBackground: Color { session.phase == .paused ? .border : .coralTint }

    /// 3 · Distance, average pace and time.
    private var stats: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            // Stacks at accessibility sizes so labels and values aren't cut off.
            AccessibleRow(spacing: Spacing.tileGap) {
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
        // Stacks at accessibility sizes so SOS, Pause and End stay readable.
        AccessibleRow(spacing: Spacing.cardGap) {
            Button {
                isConfirmingSOS = true
            } label: {
                Group {
                    if isSendingSOS {
                        ProgressView()
                    } else {
                        Label("SOS", symbol: .sos)
                    }
                }
                .font(.haraka.button)
                    .foregroundStyle(.coralStrong)
                    .frame(maxWidth: .infinity, minHeight: Size.primaryButtonHeight)
                    .background(.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                            .strokeBorder(.coralStrong, lineWidth: 1.5)
                    }
            }
            .disabled(isSendingSOS)
            .accessibilityLabel("SOS")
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
        Map(initialPosition: .region(LiveSessionMath.region(fitting: route))) {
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
            ForEach(session.sosAlerts) { alert in
                if let location = alert.location {
                    Annotation("\(alert.authorName) needs help", coordinate: location.coordinate) {
                        MapPin(symbol: .sos, tint: .coralStrong)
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
}

private struct MapPin: View {
    let symbol: AppSymbol
    var isYou = false
    var tint = Color.igniteStrong

    var body: some View {
        Image(symbol: symbol)
            .font(.haraka.subheadline)
            .foregroundStyle(isYou ? Color.indigoStrong : tint)
            .frame(width: isYou ? 40 : 32, height: isYou ? 40 : 32)
            .background(isYou ? Color.indigoTint : .surface, in: .circle)
            .overlay { Circle().strokeBorder(isYou ? Color.indigoStrong : tint, lineWidth: 2) }
    }
}

// MARK: - Chat

/// The session chat: every message in the session, and a field to write one.
struct LiveChatSheet: View {
    let session: LiveSessionStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var didFailToSend = false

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
                VStack(alignment: .leading, spacing: Spacing.small) {
                    if didFailToSend {
                        Text(session.isSuspended
                            ? "Your account is suspended, so you can't send messages."
                            : "Message not sent. Check your internet connection and try again.")
                            .font(.haraka.caption)
                            .foregroundStyle(.alert)
                            .accessibilityIdentifier("live.chat.failed")
                    }
                    messageField
                }
                .padding(Spacing.screenMargin)
                .background(.bar)
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var messageField: some View {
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
    }

    private func send() {
        let text = draft
        draft = ""
        didFailToSend = false
        Task {
            if await session.send(text) == false {
                didFailToSend = true
                // Put the text back, unless the member already started another message.
                if draft.isEmpty { draft = text }
            }
        }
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
