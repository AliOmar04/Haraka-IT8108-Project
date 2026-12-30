import FirebaseAuth
import FirebaseFirestore
import FirebaseMessaging
import UIKit

/// Push notifications through Firebase Cloud Messaging: they reach the phone even when the app is
/// closed. The app registers the phone with Apple, Firebase turns that into an FCM token, and the
/// token is saved under each inbox the signed-in account reads (`inboxes/{inboxID}/pushTokens/{token}`).
/// When a notification is written to an inbox, the Cloud Function in `functions/index.js` sends it to
/// those tokens.
///
/// What it needs outside the code (see `docs/PushNotifications.md`): the Push Notifications capability,
/// which a free (personal) Apple team can't have; an APNs key uploaded to Firebase; and the function
/// deployed, which needs Firebase's Blaze plan. Until then registering fails quietly, and notifications
/// still arrive as banners while the app runs (`NotificationStore.listen()`).
final class PushNotifications: NSObject, MessagingDelegate {
    static let shared = PushNotifications()

    /// The inboxes of the signed-in account, set by `HarakaApp`.
    var inboxIDs: () -> [String] = { [] }
    private var token: String?

    /// Called at launch for real accounts (never in sample-data runs).
    func start() {
        Messaging.messaging().delegate = self
        UIApplication.shared.registerForRemoteNotifications()
    }

    func didRegister(deviceToken: Data) {
        Messaging.messaging().apnsToken = deviceToken
    }

    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        Task { @MainActor in
            self.token = fcmToken
            await self.saveToken()
        }
    }

    /// Saves the phone's token under the signed-in account's inboxes. Called after each sign-in.
    func saveToken() async {
        guard Auth.auth().currentUser != nil else { return }
        if token == nil { token = try? await (Messaging.messaging() as any FCMTokens).token() }
        guard let token else { return }
        let inboxes = inboxIDs().filter { !$0.isEmpty }
        let database = Firestore.firestore()
        for inbox in inboxes {
            let reference = database.collection("inboxes").document(inbox).collection("pushTokens").document(token)
            _ = try? await withDeadline(FirebaseSessionService.timeout) {
                try await reference.setData(["platform": "ios", "updatedAt": FieldValue.serverTimestamp()])
            }
        }
    }

    /// Signed out: this phone must stop getting the account's notifications. The account can no longer
    /// write to its inboxes, so the token itself is deleted; Firebase then refuses it and the Cloud
    /// Function removes it. The next sign-in gets a new token (`messaging(_:didReceiveRegistrationToken:)`).
    func signedOut() async {
        guard token != nil else { return }
        token = nil
        try? await (Messaging.messaging() as any FCMTokens).deleteToken()
    }
}

/// The FCM token calls the Cloud Function depends on: it sends to the tokens saved under each inbox.
/// Firebase marks them deprecated in favour of `register(completion:)` / `unregister(completion:)`,
/// but those register the Firebase Installation ID instead of a token, fail unless
/// `FirebaseMessagingInstallationIdEnabled` is set in Info.plist, and would need the Cloud Function
/// to send to installation IDs. Until push moves over as a whole, the app keeps using tokens, called
/// through this protocol so the build stays free of deprecation warnings.
private protocol FCMTokens {
    func token() async throws -> String
    func deleteToken() async throws
}

extension Messaging: FCMTokens {}

/// Passes Apple's device token on to Firebase Cloud Messaging.
final class HarakaAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PushNotifications.shared.didRegister(deviceToken: deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        // Expected without the Push Notifications capability (free Apple team). Banners still work while the app runs.
    }
}
