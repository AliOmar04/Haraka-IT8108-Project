import FirebaseCore
import FirebaseFirestore
import Foundation

/// Starts Firebase and checks that the app can reach the project's Firestore database.
///
/// Firebase reads its settings (project, key) from `GoogleService-Info.plist`, which sits in the
/// `Haraka` folder. Feature code never talks to Firebase directly: it keeps using its own service
/// protocol (e.g. `WorkoutService`), and a Firestore-backed service replaces the sample-data one.
enum FirebaseSetup {

    /// Starts Firebase. Call once, when the app launches. Safe to call again.
    static func configure() {
        if FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }
    }

    /// `true` when the app was started with `-sampleData` (UI tests). Features then keep their
    /// in-memory sample services instead of Firestore.
    static var usesSampleData: Bool {
        CommandLine.arguments.contains("-sampleData")
    }

    /// Writes a small document and reads it back from the server, to prove the app is connected
    /// and allowed to use the database. Used by the developer launcher in Debug builds.
    /// Gives up after `timeout` seconds (e.g. no internet), instead of waiting forever.
    static func checkConnection(timeout: Duration = .seconds(8)) async -> ConnectionResult {
        let ping = Firestore.firestore().collection("_health").document("ping")

        do {
            let checkedAt = Date.now
            try await withTimeout(timeout) {
                try await ping.setData(["checkedAt": Timestamp(date: checkedAt)])
            }
            let snapshot = try await withTimeout(timeout) {
                try await ping.getDocument(source: .server)
            }
            return snapshot.exists ? .connected : .failed("The check document was not found.")
        } catch is TimeoutError {
            return .failed("No answer from Firebase. Check the internet connection.")
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    enum ConnectionResult: Equatable {
        case connected
        case failed(String)
    }

    private struct TimeoutError: Error {}

    /// Runs `operation`, or throws `TimeoutError` if it takes longer than `limit`.
    private static func withTimeout<T: Sendable>(
        _ limit: Duration,
        _ operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await operation() }
            group.addTask {
                try await Task.sleep(for: limit)
                throw TimeoutError()
            }
            defer { group.cancelAll() }
            // The first task to finish wins: the result, or the timeout error.
            return try await group.next()!
        }
    }
}
