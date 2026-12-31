import CoreLocation
import Foundation
import Observation

/// Everything Screen 5.3 shows for one live session: who is where, the member's own distance,
/// pace and time, the leaderboard, the latest message, and the Pause, SOS and End actions.
///
/// `run()` is started by the screen's `.task`. It does four things at once: it follows the
/// member's own positions, shares them every 30 seconds even when they stand still, and listens for
/// the group's positions and messages. When the screen closes, the task is cancelled and all four stop.
@Observable
final class LiveSessionStore: Identifiable {
    var id: GroupActivity.ID { activity.id }

    enum Phase: Equatable {
        case live
        case paused
        case ended
    }

    /// What happened to the member's SOS, so the screen only says what is true.
    enum SOSResult: Equatable {
        /// The group has it, with where the member is now.
        case sentWithLocation
        /// The group has it, with the last place the phone knew (paused, or location turned off since).
        case sentWithLastLocation
        /// The group has it, but not where the member is.
        case sentWithoutLocation
        /// It didn't reach the group.
        case failed
    }

    let activity: GroupActivity
    private let memberName: String
    private let service: any LiveSessionService
    private let positionSource: any PositionSource
    @ObservationIgnored private let now: () -> Date

    private(set) var phase = Phase.live
    /// Everyone in the session as the database last reported, including the member.
    private(set) var participants: [LiveParticipant] = []
    private(set) var messages: [LiveMessage] = []
    /// How far the member has gone, in kilometres.
    private(set) var distanceKm = 0.0
    /// The member's latest position.
    private(set) var position: GeoPoint?
    /// Set after the member sends an SOS, until they close the alert.
    private(set) var sosResult: SOSResult?
    /// Set when sharing with the group fails (e.g. no internet), so the screen can say so.
    private(set) var isOffline = false
    /// The last chat message was refused because the member is suspended or banned.
    private(set) var isSuspended = false
    /// The member refused location access, so the group can't see them and no distance is counted.
    private(set) var isLocationOff = false

    private let startedAt: Date
    private var pausedAt: Date?
    /// Set by `resume()` until the next position arrives.
    private var hasJustResumed = false
    private var pausedTotal: TimeInterval = 0
    private var endedAt: Date?
    private var lastShared = Date.distantPast
    private var isSharing = false
    /// The last message that failed. Sending it again reuses its id, so if the first try reaches
    /// the database late, the group still sees it once.
    private var unsentMessage: LiveMessage?
    /// The member's SOS, if it went out before the phone knew where they are (the first position
    /// takes a few seconds). The location is added to it as soon as there is one.
    private var sosWaitingForLocation: LiveMessage?
    private var isAddingLocation = false
    /// How often the member's position is written to the database.
    private let shareInterval: TimeInterval = 3
    /// How often the member is shared even when they stand still. It must stay well under
    /// `LiveSessionMath.staleAfter`, or a member who stops to rest would drop off the map.
    private let heartbeat: Duration = .seconds(30)

    init(
        activity: GroupActivity,
        memberName: String,
        service: any LiveSessionService,
        positionSource: any PositionSource,
        now: @escaping () -> Date = { .now }
    ) {
        self.activity = activity
        self.memberName = memberName
        self.service = service
        self.positionSource = positionSource
        self.now = now
        self.startedAt = now()
    }

    // MARK: What the screen shows

    var memberID: String { service.memberID }

    /// The member's own row, from this phone's own numbers (no wait for the database).
    private var me: LiveParticipant {
        LiveParticipant(id: memberID, name: memberName, position: position, distanceKm: distanceKm)
    }

    /// Everyone in the session: the other members from the database, and the member from this phone.
    var everyone: [LiveParticipant] {
        participants.filter { $0.id != memberID } + [me]
    }

    /// Others on the map. The member has their own marker.
    var others: [LiveParticipant] {
        participants.filter { $0.id != memberID && $0.position != nil }
    }

    var leaderboard: [LeaderboardRow] {
        LiveSessionMath.leaderboard(everyone, you: memberID)
    }

    var miniLeaderboard: [LeaderboardRow] {
        LiveSessionMath.miniLeaderboard(leaderboard)
    }

    /// The latest SOS of each other member that says where they are, for the pins on the map.
    var sosAlerts: [LiveMessage] {
        var latest: [String: LiveMessage] = [:]
        for message in messages where message.kind == .sos && message.location != nil && message.authorID != memberID {
            latest[message.authorID] = message
        }
        return latest.values.sorted { $0.sentAt < $1.sentAt }
    }

    /// The newest message, for the ticker under the leaderboard.
    var latestMessage: LiveMessage? { messages.last }

    /// "LIVE · 9 members".
    var memberCount: Int { everyone.count }

    /// Time spent moving. It stops while paused and after the session ends.
    func elapsed(at date: Date) -> TimeInterval {
        let end = endedAt ?? pausedAt ?? date
        return max(end.timeIntervalSince(startedAt) - pausedTotal, 0)
    }

    func averagePaceText(at date: Date) -> String {
        LiveSessionMath.paceText(LiveSessionMath.paceSecondsPerKm(distanceKm: distanceKm, elapsed: elapsed(at: date)))
    }

    func averageSpeed(at date: Date) -> Double? {
        LiveSessionMath.speedKmh(distanceKm: distanceKm, elapsed: elapsed(at: date))
    }

    // MARK: Running

    /// Follows the member and the group until the task is cancelled.
    func run() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { @MainActor [self] in
                for await update in positionSource.positions(for: activity) {
                    handle(update)
                    // Not awaited: with no internet a write takes seconds to give up, and the
                    // distance must keep counting meanwhile.
                    Task { await self.shareIfDue() }
                    Task { await self.addLocationToSOS() }
                }
            }
            group.addTask { @MainActor [self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: heartbeat)
                    if !Task.isCancelled { await shareIfDue() }
                }
            }
            group.addTask { @MainActor [self] in
                for await people in service.participants(in: activity) {
                    participants = people
                }
            }
            group.addTask { @MainActor [self] in
                for await latest in service.messages(in: activity) {
                    messages = latest
                }
            }
        }
    }

    /// A new position from the phone: adds the step to the distance and shares it with the group.
    /// Positions that arrive while paused or after the end are ignored.
    func receive(_ point: GeoPoint) async {
        handle(.position(point))
        await shareIfDue()
        await addLocationToSOS()
    }

    /// Takes in what the phone says about the member's location.
    func handle(_ update: PositionUpdate) {
        switch update {
        case .denied:
            isLocationOff = true
        case .position(let point):
            isLocationOff = false
            track(point)
        }
    }

    private func track(_ point: GeoPoint) {
        guard phase == .live else { return }
        if hasJustResumed {
            // Where the member went while paused isn't counted: measure again from here.
            hasJustResumed = false
        } else if let previous = position {
            let step = previous.location.distance(from: point.location)
            // Tiny movements are GPS noise, not walking.
            guard step >= LiveSessionMath.minimumStepMetres else { return }
            if step <= LiveSessionMath.maximumStepMetres { distanceKm += step / 1000 }
        }
        position = point
    }

    private func shareIfDue() async {
        let date = now()
        guard phase == .live, !isSharing, date.timeIntervalSince(lastShared) >= shareInterval else { return }
        lastShared = date
        isSharing = true
        defer { isSharing = false }
        var shared = me
        // The last known place is kept for an SOS, but it isn't shared as where the member is now.
        if isLocationOff { shared.position = nil }
        do {
            try await service.share(shared, in: activity)
            isOffline = false
        } catch {
            isOffline = true
        }
    }

    // MARK: Actions

    /// Stops tracking and takes the member off the map until they resume.
    func pause() {
        guard phase == .live else { return }
        phase = .paused
        pausedAt = now()
        Task { try? await service.stopSharing(in: activity) }
    }

    func resume() {
        guard phase == .paused, let pausedAt else { return }
        pausedTotal += now().timeIntervalSince(pausedAt)
        self.pausedAt = nil
        phase = .live
        hasJustResumed = true
        // Back on the map straight away, even if the member is standing still.
        lastShared = .distantPast
        Task { await shareIfDue() }
    }

    /// Finishes the session and returns the workout to save in the Summary (Screen 4.3).
    func end() async -> CompletedWorkout {
        let date = now()
        let duration = elapsed(at: date)
        endedAt = date
        phase = .ended
        // Not awaited, so with no internet the member doesn't wait to see their summary.
        Task { try? await service.stopSharing(in: activity) }

        let kind = activity.type.workoutKind
        return CompletedWorkout(
            name: "\(activity.title) – \(activity.place)",
            kind: kind,
            startedAt: startedAt,
            duration: duration,
            calories: WorkoutMath.calories(kind: kind, duration: duration),
            exercises: [],
            distanceKm: activity.type == .yoga ? nil : distanceKm
        )
    }

    /// Posts a chat message to the group. Empty messages are ignored.
    /// Returns `false` if it couldn't be sent, so the screen can keep the text.
    @discardableResult
    func send(_ text: String) async -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return true }
        return await deliver(message(text, kind: .chat)) != nil
    }

    /// Tells the group, including the host, that the member needs help, and where they are if the
    /// phone knows it.
    func sendSOS() async {
        let text = position == nil
            ? String(localized: "\(memberName) needs help. Location unknown.")
            : sosText
        guard let sent = await deliver(message(text, kind: .sos, location: position)) else {
            sosResult = .failed
            return
        }
        guard sent.location != nil else {
            sosResult = .sentWithoutLocation
            sosWaitingForLocation = sent
            // It may have arrived while the SOS was being sent.
            await addLocationToSOS()
            return
        }
        sosWaitingForLocation = nil
        sosResult = isLocationOff || phase != .live ? .sentWithLastLocation : .sentWithLocation
    }

    private var sosText: String { String(localized: "\(memberName) needs help") }

    /// Writes the location into the SOS that went out without one. It keeps the same id, so the
    /// group sees one SOS. If it fails, the next position tries again.
    private func addLocationToSOS() async {
        guard let position, var sos = sosWaitingForLocation, !isAddingLocation else { return }
        isAddingLocation = true
        defer { isAddingLocation = false }
        sos.text = sosText
        sos.location = position
        guard (try? await service.send(sos, in: activity)) != nil else { return }
        sosWaitingForLocation = nil
        // Only if the alert is still open: it must not come back after the member closed it.
        if sosResult == .sentWithoutLocation { sosResult = .sentWithLocation }
    }

    func dismissSOSResult() {
        sosResult = nil
    }

    /// Sends a message and records whether the group can be reached. Returns what was sent, or
    /// `nil` if it failed.
    private func deliver(_ new: LiveMessage) async -> LiveMessage? {
        var message = new
        // An SOS is the same SOS even if its text changed because the location is known now.
        if let unsentMessage, unsentMessage.kind == new.kind, new.kind == .sos || unsentMessage.text == new.text {
            message.id = unsentMessage.id
        }
        do {
            try await service.send(message, in: activity)
            unsentMessage = nil
            isOffline = false
            isSuspended = false
            return message
        } catch LiveSessionError.suspended {
            // The group was reached, so this isn't a connection problem.
            isSuspended = true
            return nil
        } catch {
            isSuspended = false
            unsentMessage = message
            isOffline = true
            return nil
        }
    }

    private func message(_ text: String, kind: LiveMessage.Kind, location: GeoPoint? = nil) -> LiveMessage {
        LiveMessage(
            id: UUID().uuidString,
            authorID: memberID,
            authorName: memberName,
            text: text,
            sentAt: now(),
            kind: kind,
            location: location
        )
    }
}
