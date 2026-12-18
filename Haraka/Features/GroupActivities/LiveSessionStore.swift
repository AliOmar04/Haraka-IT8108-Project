import CoreLocation
import Foundation
import Observation

/// Everything Screen 5.3 shows for one live session: who is where, the member's own distance,
/// pace and time, the leaderboard, the latest message, and the Pause, SOS and End actions.
///
/// `run()` is started by the screen's `.task`. It does three things at once: it follows the
/// member's own positions, and it listens for the group's positions and messages. When the screen
/// closes, the task is cancelled and all three stop.
@Observable
final class LiveSessionStore: Identifiable {
    var id: GroupActivity.ID { activity.id }


    enum Phase: Equatable {
        case live
        case paused
        case ended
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
    /// Set when the member sends an SOS, so the screen can confirm it.
    private(set) var didSendSOS = false
    /// Set when sharing with the group fails (e.g. no internet), so the screen can say so.
    private(set) var isOffline = false

    private let startedAt: Date
    private var pausedAt: Date?
    private var pausedTotal: TimeInterval = 0
    private var endedAt: Date?
    private var lastShared = Date.distantPast
    /// How often the member's position is written to the database.
    private let shareInterval: TimeInterval = 3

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
                for await point in positionSource.positions(for: activity) {
                    await receive(point)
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
        guard phase == .live else { return }
        if let previous = position {
            let step = previous.location.distance(from: point.location)
            // Tiny movements are GPS noise, not walking.
            guard step >= LiveSessionMath.minimumStepMetres else { return }
            distanceKm += step / 1000
        }
        position = point
        await shareIfDue()
    }

    private func shareIfDue() async {
        let date = now()
        guard date.timeIntervalSince(lastShared) >= shareInterval else { return }
        lastShared = date
        do {
            try await service.share(me, in: activity)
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
        // The next position is shared straight away.
        lastShared = .distantPast
    }

    /// Finishes the session and returns the workout to save in the Summary (Screen 4.3).
    func end() async -> CompletedWorkout {
        let date = now()
        let duration = elapsed(at: date)
        endedAt = date
        phase = .ended
        try? await service.stopSharing(in: activity)

        let kind: WorkoutKind = activity.type == .yoga ? .yoga : .outdoorRun
        return CompletedWorkout(
            name: "\(activity.title) – \(activity.place)",
            kind: kind,
            startedAt: startedAt,
            duration: duration,
            calories: WorkoutMath.calories(kind: kind, duration: duration),
            exercises: []
        )
    }

    /// Posts a chat message to the group. Empty messages are ignored.
    func send(_ text: String) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        try? await service.send(message(text, kind: .chat), in: activity)
    }

    /// Tells the group, including the host, that the member needs help, and where they are.
    func sendSOS() async {
        let text = String(localized: "\(memberName) needs help")
        do {
            try await service.send(message(text, kind: .sos, location: position), in: activity)
            didSendSOS = true
        } catch {
            didSendSOS = false
            isOffline = true
        }
    }

    func dismissSOSConfirmation() {
        didSendSOS = false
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
