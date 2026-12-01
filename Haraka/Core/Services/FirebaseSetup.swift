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
            try await withDeadline(timeout) {
                try await ping.setData(["checkedAt": Timestamp(date: checkedAt)])
            }
            let snapshot = try await withDeadline(timeout) {
                try await ping.getDocument(source: .server)
            }
            return snapshot.exists ? .connected : .failed("The check document was not found.")
        } catch is DeadlineError {
            return .failed("No answer from Firebase. Check the internet connection.")
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    enum ConnectionResult: Equatable {
        case connected
        case failed(String)
    }
}
