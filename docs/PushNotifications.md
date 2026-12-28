# Notifications and push notifications

## What works now, with no extra setup

Real Firebase accounts (email sign-in) get notifications through Firestore:

| Event | Who is told |
| --- | --- |
| A member books a session | The expert (coach or advisor) |
| The expert accepts or declines | The member |
| The member cancels | The expert |
| The expert cancels a confirmed session | The member |
| A member reports a post, group or chat message | Every admin |
| A new coach or advisor signs up (waits for verification) | Every admin |

Each notification is written to `inboxes/{inboxID}/items/{id}`. The phone listens to its inboxes, adds
the notification to the bell list and shows it as a **system banner**, also while the app is in the
background, for as long as iOS keeps the app running.

The Debug role picker and UI tests (`-sampleData`) keep the old sample list and send nothing.

## What is needed for push notifications when the app is closed

The code is in place (`Haraka/App/PushNotifications.swift`, `functions/index.js`). It needs three things
outside the code:

1. **A paid Apple Developer team.** A free (personal) team can't use the Push Notifications capability.
   In Xcode: target Haraka → Signing & Capabilities → + Capability → Push Notifications. This adds
   `Haraka.entitlements` with `aps-environment`.
2. **An APNs key in Firebase.** Apple Developer → Keys → + → Apple Push Notifications service. Upload
   the `.p8` file in Firebase console → Project settings → Cloud Messaging → Apple app configuration.
3. **Deploy the Cloud Function** (needs the Blaze plan):
   ```
   npm install -g firebase-tools
   firebase login
   cd functions && npm install && cd ..
   firebase deploy --only functions --project harakaapp-60d7f
   ```

Without these, registering for push fails quietly and banners still work while the app runs.

## Firestore rules

`firestore.rules` has rules for `bookings`, `bookingSlots`, `expertProfiles`, `gyms` and `inboxes`.
Copy the file into Firebase console → Firestore → Rules (or `firebase deploy --only firestore:rules`).
Without them, booking and notifications fail with "permission denied" for real accounts.
