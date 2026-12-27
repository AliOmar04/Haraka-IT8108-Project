import Foundation

/// A live session with sample members, for the demo, previews and tests. No internet is needed.
///
/// Eight sample members walk the activity's route at different speeds, starting at different
/// points, and two of them post a message. They move faster than real walking (about 2 m/s, so a
/// demo shows progress in minutes), and `now` decides where everyone is. The member's own `share` and
/// `send` calls are kept like a real server would keep them.
final class MockLiveSessionService: LiveSessionService {
    let memberID = "me"

    private let startedAt: Date
    private let now: () -> Date
    private let isOffline: Bool
    private let isSuspended: Bool
    private var me: LiveParticipant?
    private var sent: [LiveMessage] = []

    /// A sample member: where they start (metres along the route) and how fast they go.
    private struct SampleMember {
        var id: String
        var name: String
        var startMetres: Double
        var metresPerSecond: Double
    }

    private let sampleMembers = [
        SampleMember(id: "ahmed", name: "Ahmed", startMetres: 450, metresPerSecond: 2.5),
        SampleMember(id: "fatima", name: "Fatima", startMetres: 380, metresPerSecond: 2.3),
        SampleMember(id: "yousef", name: "Yousef", startMetres: 320, metresPerSecond: 2.1),
        SampleMember(id: "mariam", name: "Mariam", startMetres: 260, metresPerSecond: 2.2),
        SampleMember(id: "hassan", name: "Hassan", startMetres: 200, metresPerSecond: 1.9),
        SampleMember(id: "layla", name: "Layla", startMetres: 150, metresPerSecond: 2.0),
        SampleMember(id: "omar", name: "Omar", startMetres: 100, metresPerSecond: 1.8),
        SampleMember(id: "sara", name: "Sara", startMetres: 50, metresPerSecond: 1.9),
    ]

    /// - Parameters:
    ///   - startedAt: when the sample session began.
    ///   - now: the current date (injectable for tests).
    ///   - isOffline: every write fails, as with no internet.
    ///   - isSuspended: the member is suspended, so only an SOS can be sent.
    init(startedAt: Date = .now, isOffline: Bool = false, isSuspended: Bool = false, now: @escaping () -> Date = { .now }) {
        self.startedAt = startedAt
        self.isOffline = isOffline
        self.isSuspended = isSuspended
        self.now = now
    }

    func participants(in activity: GroupActivity) -> AsyncStream<[LiveParticipant]> {
        tick { [self] in snapshot(of: activity) }
    }

    func messages(in activity: GroupActivity) -> AsyncStream<[LiveMessage]> {
        tick { [self] in currentMessages() }
    }

    func share(_ me: LiveParticipant, in activity: GroupActivity) async throws {
        if isOffline { throw DeadlineError() }
        self.me = me
    }

    func stopSharing(in activity: GroupActivity) async throws {
        me = nil
    }

    func send(_ message: LiveMessage, in activity: GroupActivity) async throws {
        if isOffline { throw DeadlineError() }
        if isSuspended, message.kind == .chat { throw LiveSessionError.suspended }
        // The same id replaces the message, as in the database.
        sent.removeAll { $0.id == message.id }
        sent.append(message)
    }

    // MARK: Sample data

    /// Everyone's position at the current time: the sample members, plus the member once they share.
    func snapshot(of activity: GroupActivity) -> [LiveParticipant] {
        let seconds = now().timeIntervalSince(startedAt)
        let routeLength = LiveSessionMath.length(of: activity.route)
        let others = sampleMembers.map { member in
            // A member who has reached the finish stays there.
            let metres = min(member.startMetres + member.metresPerSecond * seconds, routeLength)
            return LiveParticipant(
                id: member.id,
                name: member.name,
                position: LiveSessionMath.point(onRoute: activity.route, atMetres: metres),
                distanceKm: metres / 1000
            )
        }
        return others + (me.map { [$0] } ?? [])
    }

    /// The two sample messages (posted just before the session opened), then whatever the member sent.
    /// Nothing new arrives by itself, so what the ticker shows only changes when someone writes.
    func currentMessages() -> [LiveMessage] {
        let seconds = now().timeIntervalSince(startedAt)
        let scripted = [
            LiveMessage(id: "water-stop", authorID: "ahmed", authorName: "Ahmed",
                        text: "Water stop in 300 m, keep going!", sentAt: startedAt.addingTimeInterval(-20)),
            LiveMessage(id: "great-pace", authorID: "fatima", authorName: "Fatima",
                        text: "Great pace everyone 👏", sentAt: startedAt.addingTimeInterval(-10)),
        ]
        return (scripted.filter { $0.sentAt <= startedAt.addingTimeInterval(seconds) } + sent)
            .sorted { $0.sentAt < $1.sentAt }
    }

    /// A stream that gives `value()` straight away and then once a second, like a database
    /// listener that fires when something changes.
    private func tick<Value: Sendable>(_ value: @escaping () -> Value) -> AsyncStream<Value> {
        AsyncStream { continuation in
            let task = Task {
                while !Task.isCancelled {
                    continuation.yield(value())
                    try? await Task.sleep(for: .seconds(1))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// The member's own movement in sample mode: the route walked at a steady speed from a starting
/// point, one position per second. (Real sessions use `GPSPositionSource`.) Like the sample
/// members, it is a little faster than real walking: 2.2 m/s, so a demo shows progress in minutes.
struct SimulatedPositionSource: PositionSource {
    var startMetres: Double
    var metresPerSecond: Double

    /// Sample mode: from the start of the route at 2.2 m/s.
    static let sample = SimulatedPositionSource(startMetres: 0, metresPerSecond: 2.2)

    func positions(for activity: GroupActivity) -> AsyncStream<PositionUpdate> {
        AsyncStream { continuation in
            let task = Task {
                var seconds = 0.0
                while !Task.isCancelled {
                    let metres = startMetres + metresPerSecond * seconds
                    if let point = LiveSessionMath.point(onRoute: activity.route, atMetres: metres) {
                        continuation.yield(.position(point))
                    }
                    seconds += 1
                    try? await Task.sleep(for: .seconds(1))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// A phone whose member refused location access.
struct DeniedPositionSource: PositionSource {
    func positions(for activity: GroupActivity) -> AsyncStream<PositionUpdate> {
        AsyncStream { $0.yield(.denied) }
    }
}
