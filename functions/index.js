// Push notifications for HARAKA.
//
// The app writes every notification to Firestore: inboxes/{inboxID}/items/{itemID}
// (a member's account id, an expert id such as "expert-lina", or "admins").
// Each phone signed in to that inbox saves its FCM token in inboxes/{inboxID}/pushTokens/{token}.
// This function sends each new notification to those phones as a push notification, so it
// arrives even when the app is closed. Tokens Firebase refuses (signed out, app deleted) are removed.
//
// Deploy: see docs/PushNotifications.md (needs the Blaze plan and an APNs key in Firebase).

const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");

initializeApp();

exports.sendInboxPush = onDocumentCreated("inboxes/{inboxID}/items/{itemID}", async (event) => {
  const item = event.data && event.data.data();
  if (!item) return;

  const inboxID = event.params.inboxID;
  const tokensSnapshot = await getFirestore()
    .collection("inboxes").doc(inboxID).collection("pushTokens").get();
  const tokens = tokensSnapshot.docs.map((doc) => doc.id);
  if (tokens.length === 0) return;

  const response = await getMessaging().sendEachForMulticast({
    tokens,
    notification: { title: item.title || "HARAKA", body: item.message || "" },
    data: { inboxID, itemID: event.params.itemID, kind: item.kind || "" },
    apns: {
      headers: {
        // The same id the app uses for its own banner, so a notification never shows twice.
        "apns-collapse-id": `inbox-${event.params.itemID}`,
      },
      payload: { aps: { sound: "default" } },
    },
  });

  // Remove tokens that no longer work.
  const stale = [];
  response.responses.forEach((result, index) => {
    const code = result.error && result.error.code;
    if (code === "messaging/registration-token-not-registered" || code === "messaging/invalid-registration-token") {
      stale.push(tokensSnapshot.docs[index].ref.delete());
    }
  });
  await Promise.all(stale);
});
