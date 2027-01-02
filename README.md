# Haraka-IT8108-Project

Haraka is a social fitness and wellness app for iPhone and iPad (IT8108 Mobile Programming, group S6-G4, Brief 4). Built with Swift and SwiftUI for iOS 26 and later.

> [!IMPORTANT]
> **Team: please keep "Team progress" below up to date.**
> Whenever you finish a screen or a task, update your rows **in the same pull request as the work**:
> 1. Tick your finished screens (⬜ → ✅) and update your "Left" list.
> 2. Update your numbers in the Summary table, and the Team total.
> 3. Add any shared work you did (components, fixes, setup) to "Shared work".
> 4. Change the "Last updated" date.
>
> That way everyone can see what is done and what to work on next.

## Features

This is the final feature list. Each member develops two features and tests two others. ★ = advanced feature. "Was" gives the numbers from the Design Document: the code comments, the tests and the rest of this README still use them, written F1 to F15.

| # | Feature | Was | What it does | Developer | Tester |
|---|---|---|---|---|---|
| 1 | Onboarding & Health Profile | F1 | Create an account or sign in, reset a forgotten password, choose a role, set wellness goals and a health profile, and take a short tour | Naser Alrayes | Mohammed Jaffar |
| 2 | AI Wellness Coach & Wellness Score ★ | F2 + F3 | A home dashboard with the daily Wellness Score, its trend and Quick Log. An AI coach answers from the member's data, handles risky questions safely and prepares a weekly plan | Naser Alrayes | Ali Salem |
| 3 | Workouts & Live Group Activities ★ | F4 + F5 | Start, log, save, edit and delete workouts. Find activities on a map, join them, and take part in a live session with real-time positions, a leaderboard, group messages and SOS | Mohammed Jaffar | Tariq Ahmed |
| 4 | Goals, Habits & Achievements | F6 + F9 | Track daily habits and mood, create goals with reminders, and earn XP, badges and levels from activity | Mohammed Jaffar | Ali Salem |
| 5 | Meal & Nutrition Logging | F7 | A food diary with calories and macros, food search, custom foods, and food suggestions from a meal photo | Ali Salem | Naser Alrayes |
| 6 | Nutrition Advisor Hub | F8 | Advisors review a client's meals, send feedback, and create, assign, edit and delete meal plans | Ali Salem | Tariq Ahmed |
| 7 | Challenges & Community | F10 + F11 | Friends, challenges with a live leaderboard, community groups with events, and a progress feed with photos, likes, comments and reports | Khalid Albuainain | Mohammed Jaffar |
| 8 | Real-time Group Chat ★ | F12 | Direct and group chats with live messages, shared workouts, polls, pinned announcements, typing and seen status | Khalid Albuainain | Naser Alrayes |
| 9 | Coach Programs & Expert Booking | F13 + F14 | Find, book and review coaches and advisors, who set their availability. Coaches build programs, review AI plans, and give feedback on the workouts and form videos members send | Tariq Ahmed | Khalid Albuainain |
| 10 | Admin Moderation & Expert Verification | F15 | Platform overview, reported content, warnings, suspensions and bans, flagged groups, gym opening hours, and verification of coaches and advisors | Tariq Ahmed | Khalid Albuainain |

**Additional features** (Tariq Ahmed): **Account Settings** (edit the profile and health profile, privacy choices, change password, delete the account) and **Notifications** (a list with an unread count, mark as read and delete).

**Changed since the prototype:** the 15 features became 10, because the tutor's feedback was to combine closely linked ones. Achievements moved from Ali to Mohammed. Barcode scan, Sign in with Apple, Apple Health, Apple Watch heart rate, video calls, AI meal plan drafting, a separate SOS contact, and photo, voice and location messages in chat were removed. Creating or cancelling a group activity is not included. Coaches and advisors upload their ID and certificates, which was added after the final feature list. [Design decisions](#design-decisions) explains the differences screen by screen.

## Run the project

**You need:** an Apple silicon Mac (M1 or later) with Xcode 27 or later, and an iOS 26 or later simulator (iPhone or iPad).

1. Clone the repository and open `Haraka.xcodeproj`.
2. Wait until Xcode has downloaded the Firebase package. The first build takes a few minutes.
3. Choose the **Haraka** scheme and a simulator, and press **Run** (⌘R). The app opens on Sign In. Create an account, or use one you already have.

No keys or extra files are needed: the Firebase settings are in the repository. To run on a real iPhone, choose your own team in Signing & Capabilities.

**Try it without an account or internet:** in Product › Scheme › Edit Scheme › Run › Arguments, add `-sampleData`. The app then opens a role picker (Member, Coach, Advisor or Admin) with sample data that starts fresh on every launch.

**Run the tests:** press ⌘U. The 711 unit tests are in `HarakaTests` and the 92 UI tests in `HarakaUITests`. They only use sample data, never the real database.

**Tested on** (Simulator, iOS 27.2): iPhone 18 Pro, iPhone 18 Pro Max and iPad Pro 13-inch (M5).

**Test accounts:** one for each role (Admin, Member, Fitness coach and Nutrition advisor). They are in the `README.txt` submitted on Moodle, because this repository is public.

## Packages, services and references

| Name | Type | Used for |
|---|---|---|
| [Firebase iOS SDK](https://github.com/firebase/firebase-ios-sdk) 13.2.0 | Swift package (the only one) | `FirebaseCore`, `FirebaseAuth`, `FirebaseFirestore`, `FirebaseMessaging`, `FirebaseAILogic` |
| Firebase Authentication and Cloud Firestore | Online service | Accounts and app data ([Firebase](#firebase)) |
| Google Gemini, through Firebase AI Logic | Online service | AI coach, weekly plan and meal photo suggestions ([Haraka AI](#haraka-ai)) |
| Cloudinary | Online service, called with `URLSession` | Post photos, form videos, and the ID and certificates of coaches and advisors ([Cloudinary](#cloudinary)) |
| [Open-Meteo](https://open-meteo.com) | Online service, called with `URLSession` | Current temperature in Bahrain |
| SwiftUI, Observation, MapKit, CoreLocation, Swift Charts, PhotosUI, AVKit, Vision, UserNotifications, FoundationModels | Apple frameworks | Interface, maps, charts, photos, videos, reminders and on-device AI |
| Compendium of Physical Activities | Reference | MET values for the calorie estimates |

## How the code is organised

The app uses MVVM with SwiftUI and `@Observable`:

- **View:** shows the data and sends taps to the store, for example `TrainRootView`.
- **Store (view model):** holds the state and the rules of a feature, for example `WorkoutStore`. Views get it from `@Environment`.
- **Service:** a protocol that loads and saves, for example `WorkoutService`. Each one has a Firestore version for real accounts and a `Mock` version with sample data, so the tests and the demo run without internet. `HarakaApp` chooses which one the app uses.
- **Model:** plain `struct`s that can be saved (`Codable`), for example `CompletedWorkout`.

| Folder | What is in it |
|---|---|
| `Haraka/App` | The app's start, and creating the stores and services |
| `Haraka/Core` | Models, services, and the tab bar of each role |
| `Haraka/DesignSystem` | Colours, fonts, spacing, icons and shared components |
| `Haraka/Features` | The screens, one folder per feature |
| `Haraka/Resources` | Colours and images, texts (String Catalog) and the launch screen |
| `firestore.rules` | Who can read and write what in the database |
| `functions`, `docs` | The server code for push notifications and how to turn it on. It is not deployed, because it needs a paid Firebase plan and an Apple push key |

## Team progress

**What counts as done:** a screen is ✅ when it is built, works with sample data, has tests, and is merged into `develop`. Placeholder screens (the ones that show "Screen / Feature / Owner") don't count. Shared work (project setup, design system, navigation, fixes) isn't a screen, so it is listed separately. The percentage only measures feature screens, not effort. Every feature saves its data in Firebase for real accounts (see [Firebase](#firebase)).

**Last updated:** 2 Jan 2027 · **Code due:** 31 Dec 2026 · **Demo:** 7 Jan 2027, 9:40 AM, room 36.208

### Summary

| Member | Features | Feature screens done | Progress | Shared work done |
|---|---|---|---|---|
| Naser Alrayes | 1, 2 ★ | 10 / 10 | 100% | Real sign-in with Firebase Authentication for the whole app, tab switching from any Member screen (`MemberTabRouter`), shared `ProgressBar` and `IconRowCard` |
| Mohammed Jaffar | 3 ★, 4 | 11 / 11 | 100% | Liquid Glass tab bar, dark mode, iPad support and layouts, Firebase setup |
| Ali Salem | 5, 6 | 6 / 6 | 100% | Created the GitHub repository |
| Khalid Albuainain | 7, 8 ★ | 8 / 8 | 100% | Chat symbols in `AppSymbol`, and `hidesFloatingTabBar()` so a screen with its own bottom bar (a chat) can hide the tab bar |
| Tariq Ahmed Guthyan | 9, 10, and the two additional features | 9 / 9 | 100% | The app's whole foundation: Xcode project, design system, navigation for all four roles, tests (see his section) |
| **Team** | 10 features | **44 / 44** | **100%** | |

★ = advanced feature.

### Team tasks (not part of one feature)

| Task | Owner | Status |
|---|---|---|
| Xcode project, design system, role-based tab bars, tests (the foundation every feature is built on) | Tariq | ✅ Done |
| Liquid Glass tab bar, dark mode, iPad support and adaptive layouts (`AdaptiveColumns`, `CardGrid`), `StatTile`, `SecondaryButton` | Mohammed | ✅ Done |
| Set up Firebase (Firestore) for the whole app: project, package, config file, connection check (see [Firebase](#firebase)) | Mohammed | ✅ Done |
| Firebase Auth (real sign-in), tied to F1 | Naser | ✅ Done (see [Firebase](#firebase)) |
| Cloudinary photo and video upload service (see [Cloudinary](#cloudinary)) | Mohammed | ✅ Done, used by post photos (F11), form videos (F13) and expert documents (F15) |
| Firestore security rules (`firestore.rules`): sign-in needed everywhere, own data only for workouts, joins and live positions, only admins read reports, banned members can't post or send messages | Mohammed | ✅ Published on 31 Dec 2026, with the rules for bookings, coach programs, notifications, AI plan approval, friends, shared challenges and expert verification |
| Branded launch screen (required by the brief): logo and name on the app background, in light and dark (`Resources/LaunchScreen.storyboard`) | Mohammed | ✅ Done |
| Demo test data in Firebase | Everyone, for their own features | ✅ Done: the member account has two weeks of steps and workouts, and two challenges with teammates |
| README: setup steps, features, architecture (graded in the demo) | Everyone | ✅ Done |
| Demo PowerPoint (template from the tutor) | Everyone | ⬜ Not started |

### Naser Alrayes: features 1 and 2 ★ (10 / 10)

| Feature | Screens | Status |
|---|---|---|
| 1 Onboarding & Health Profile (F1) | 1.1 Sign In ✅ · 1.2 Create Account ✅ · 1.3 Goals & Health Profile ✅ · 1.4 Quick Tour ✅ | ✅ 4 / 4 (Firebase Authentication and Firestore) |
| 2 ★ AI Wellness Coach (F2) | 2.1 AI Coach Chat ✅ · 2.2 AI Weekly Plan ✅ · 2.3 AI Coach Settings ✅ | ✅ 3 / 3 (Gemini through Firebase; the chat, plan and settings are saved on the phone for each account; see [Haraka AI](#haraka-ai)) |
| 2 ★ Home, Wellness Score & Quick Log (F3) | 3.1 Home ✅ · 3.2 Wellness Score ✅ · 3.3 Quick Log ✅ | ✅ 3 / 3 (each day is saved to the signed-in account in Firestore) |

**Done (F3):** Home (greeting, heat banner, Wellness Score rings and pillar bars, stats, today's program workout with Start opening F4's Active Workout, habits card, Ask Haraka AI), Wellness Score (Day / Week / Month, trend chart, the four pillars with their data, AI tip, "How is my score calculated?"), and Quick Log (six tiles, typed sentences such as "I drank 2 glasses", Log again, and a toast with Undo). The data is in `WellnessStore`: real accounts use `FirestoreWellnessService`, and `-sampleData` uses `MockWellnessService`. Unit tests (`WellnessTests`, `WellnessDayKeyTests`) and UI tests.

**How the Wellness Score works:** each pillar is scored 0–100 against the member's daily targets, and the score is their average, 25% each (`WellnessMath`). Move = steps and active minutes; Eat = calories close to the target, protein and water; Rest = sleep; Mind = mood check-in and mindful minutes. Workouts saved today (F4) count as active minutes.

**Done (F1):** Sign In with email and password (inline errors, Forgot password), Create Account with a password strength label, gender (Male or Female) and role choice (Member, Fitness Coach, Nutrition Advisor), Goals & Health Profile (goal chips, age, height, weight, activity level, Ramadan Mode, accessibility), and a three-card Quick Tour. Real accounts use Firebase Authentication, and the app remembers who is signed in. Unit tests (`AccountTests`) and UI tests run on the in-memory accounts.

**Done (F2):** AI Coach Chat (answers from the member's own numbers, in English or Arabic), AI Weekly Plan (seven days with nutrition targets and a reason; Regenerate, Edit, Accept, and send to a coach), and AI Coach Settings (which data the AI can use, tone, language, a daily check-in reminder and Delete chat history). An accepted plan shows on Home and Train, and its calorie, protein and water targets are used in the Wellness Score. Unit tests (`HarakaAITests`, `WeeklyPlanTests`) and UI tests.

**Left:** The weather is live for Bahrain (Open-Meteo, free, no key), so with a real account the heat banner and the plan's hot-weather rule only show from 38 °C; `-sampleData` always has a hot day. Firebase App Check has to be added before 21 January 2027 (see [Haraka AI](#haraka-ai)).

### Mohammed Jaffar: features 3 ★ and 4 (11 / 11)

| Feature | Screens | Status |
|---|---|---|
| 3 ★ Workouts (F4) | 4.1 Train Hub ✅ · 4.2 Active Workout ✅ · 4.3 Workout Summary ✅ | ✅ 3 / 3 (finished workouts are in Firestore; the coach program comes from Feature 9; the templates and exercises ship with the app) |
| 3 ★ Live Group Activities (F5) | 5.1 Nearby Map ✅ · 5.2 Activity Details ✅ · 5.3 Live Group Session ✅ | ✅ 3 / 3 (activities, joins and live sessions are in Firestore; other members' movement is sample data in the demo) |
| 4 Goals & Habits (F6) | 6.1 Habits ✅ · 6.2 New Goal ✅ | ✅ 2 / 2 (saved to the signed-in account in Firestore) |
| 4 Achievements, Badges & Levels (F9) | 9.0 Profile ✅ · 9.1 Achievements ✅ · 9.2 Badge Unlocked ✅ | ✅ 3 / 3 (earned badges are in Firestore; XP is counted from the member's activity) |

**Done (F6):** Habits (streak, week strip, one-tap logging with Undo, mood check-in, accountability buddy with Nudge) and New Goal (type, target stepper, repeat days, reminder as a local notification, share with the buddy). A goal can be edited, paused and deleted, and shows its last eight weeks. Mood & Weight shows 30 days of mood and the weight log with its chart. Water, sleep, steps, mindful minutes and mood use the same daily record as Quick Log (`WellnessStore`), so nothing is logged twice.

**What breaks a streak:** a day with habits due and none of them done. Days off and paused goals are skipped, and today only counts once something is done. A new target counts from the day it is changed, never for earlier days (`HabitMath`).

**Done (F9):** Profile shows the level, streak and badges. Achievements has 12 badges (tap one to see how to earn it), milestones and personal records. Badge Unlocked appears when a badge is earned, and can post it to the Community feed.

**How XP works (`XPMath`):** a completed habit is 10 XP, a personal record 25, a workout 50, a finished challenge 100 (the sample challenges don't count), and a badge 50 to 500. Level *n* starts at 50 × *n* × (*n* − 1) XP.

**Habits demo:** with `-sampleData`, open Home → Today's habits and tap +1 on Drink water three times. The seventh day on target unlocks the Hydrated badge.

**Good to know (features 3 and 4):**
- An SOS goes to everyone in the live session. There is no separate emergency contact (see the final feature list) and no push notification for it.
- A workout that is running isn't kept if the app is closed before it is saved.
- Members don't build their own routines: programs come from their coach, and the quick starts ship with the app.
- Joined activities are marked on the map and on their page. There is no separate list of them, and no reminder before one starts.
- **Women-only** is a filter and a badge. Joining doesn't check the member's gender, so it can't stop anyone from joining.
- Calories are estimates for a 70 kg person (`WorkoutMath`, with MET values from the Compendium of Physical Activities).
- A member's location is only shared while their live session is open, and it is removed when they pause or end. The phone has to stay unlocked, so the screen doesn't switch off during a session.
- Goal reminders are local notifications for real accounts. `-sampleData` doesn't schedule them.

**Left:** nothing to build.

### Ali Salem: features 5 and 6 (6 / 6)

| Feature | Screens | Status |
|---|---|---|
| 5 Meal & Nutrition Logging (F7) | 7.1 Nutrition Diary ✅ · 7.2 Meal Scan ✅ · 7.3 Food Search ✅ | ✅ 3 / 3 (diary and targets are in Firestore) |
| 6 Nutrition Advisor Hub (F8) | 8.1 Advisor Clients ✅ · 8.2 Client Nutrition Review ✅ · 8.3 Meal Plan Builder ✅ | ✅ 3 / 3 (clients, feedback and meal plans are in Firestore) |

**F7:** The Nutrition Diary supports search across 44 built-in foods, foods suggested from a meal photo by Gemini, and custom foods with estimated nutrition per serving. Logged custom foods are available for reuse in search. A logged food can be opened to change its servings or meal, or deleted. **Edit Targets** sets the member's own calories and macros, typed or suggested from the health profile (adults only, an estimate). The diary and targets are saved to the signed-in account in Firestore.

**Meal Scan (7.2):** `MealPhotoReader` sends a smaller copy of the photo, without its location and date, to the same Gemini as Haraka AI (no key needed). A food that is in the catalog or in the member's own foods keeps those values; any other food is marked "AI estimate". `MealPhotoRules` checks every answer, and nothing is logged until the member taps Log Meal. If Gemini can't answer (no internet or the free limit is used up), Apple's Vision on the phone suggests one catalog food. With `-sampleData` only Vision is used.

Foods in the diary count in the Eat score on Home, and Quick Log's Meal tile opens Meal Scan.

**F8:** A member picks one advisor in Nutrition → Choose an Advisor, which shares their diary, and can stop sharing at any time. Advisors review a client's meals and send feedback, and build meal plans with foods grouped by meal and servings they can change, so the daily totals update. A plan can be assigned, moved to another client with Save, unassigned, duplicated and deleted, and it has a start date and a length in weeks. On the member side, Nutrition → Advisor Updates shows feedback and the assigned plan grouped by day and meal, and the plan disappears once it is unassigned.

**F8 local demo:** With `-sampleData`, log a meal as Member, switch to Advisor, and open Naser in Clients. Send feedback and assign a meal plan, then switch back to Member and open Nutrition → Advisor Updates. Both roles read the same in-memory data for the app run.

**F8 left:** New data appears when a screen is opened or pulled to refresh, not live. An advisor can be chosen before an admin has verified them, and is shown as "Not verified yet".


### Khalid Albuainain: features 7 and 8 ★ (8 / 8)

F10 and F11 share the Community tab, with the sections Feed, Challenges and Groups.

| Feature | Screens | Status |
|---|---|---|
| 7 Challenges & Community (F10 + F11) | 10.1 Challenges ✅ · 10.2 Create Challenge ✅ · 10.3 Challenge Leaderboard ✅ · 11.1 Community Feed ✅ · 11.2 Group Page ✅ · 11.3 Create Post ✅ | ✅ 6 / 6 (saved in Firestore with the signed-in account, post photos in Cloudinary; friends are real accounts, and the sample challenges keep their sample people) |
| 8 ★ Real-time Group Chat (F12) | 12.1 Messages ✅ · 12.2 Group Chat ✅ | ✅ 2 / 2 (saved in Firestore and live; people come from the real accounts) |

**Done (F12):** Messages (search, All / Friends / Groups / Coaches filters, unread badges, New Chat for one person or a group) and Group Chat (live text messages, shared workouts, polls with live votes, a pinned announcement, typing indicators, "Seen", online count, copy, report, and remove or pin for group admins). Chats are in Firestore and every phone listens to them, so a message appears on the other phone as it is sent. Chats are tied to the signed-in account (Firebase user id), so two phones signed in as different people can talk. The chat of a community group or a challenge is the same chat for everyone who opens it. Only members can open a group's chat (the Chat tab asks others to join first), and leaving a group takes the member out of its chat.

**Friends and other additions (F10, F11, F12):** Friends (a button on the Community tab: find a member by name, send, accept, decline or withdraw a request, message or remove a friend), challenges between real friends, leaving a challenge or cancelling your own, making and deleting a community group, choosing a reason when reporting, editing a post's text, and adding or removing people in a group made in New Chat. Send a Cheer puts a notification in the inbox of everyone else in a challenge between real friends, and the Messages button shows how many messages are unread. A friend who joins a team challenge late counts from the day they joined, and a team challenge doesn't count as a Challenge Win.

**Known limits (F10, F11, F12):** the feed loads the newest 100 posts, search finds the first 20 people.

**Left:** photos, voice messages and locations in chat, push notifications for new messages (Firebase Cloud Messaging). Chats with a real coach, advisor or client reach them; the sample ones (sample-data runs only) have no account, so nobody answers. F11's posts, likes, comments, groups, events and reports are saved in Firestore (the feed and groups are shared by every phone), post photos are in Cloudinary, and "Friends" posts are only shown to the author's friends, and a new post is for Everyone unless the member changes it. F10's challenges are saved in Firestore and shared by the people in them (see Firebase below), and its challenge chat button and the group chat tab open that challenge's or group's chat (F12). The Workout Summary's "Share to Community feed" choice becomes a feed post.

### Tariq Ahmed Guthyan: features 9 and 10 (9 / 9)

| Feature | Screens | Status |
|---|---|---|
| 9 Coach Programs & Client Feedback (F13) | 13.1 Coach Dashboard ✅ · 13.2 Program Builder ✅ · 13.3 Client Workout Review ✅ | ✅ 3 / 3 |
| 9 Find & Book an Expert (F14) | 14.1 Find an Expert ✅ · 14.2 Expert Profile ✅ · 14.3 Book Session ✅ | ✅ 3 / 3 |
| 10 Admin Moderation & Expert Verification (F15) | 15.1 Admin Overview ✅ · 15.2 Review Report ✅ · 15.3 Expert Verification ✅ | ✅ 3 / 3 |

**Done (shared foundation, used by every feature):**
- Xcode project for iOS 26 and the shared `.gitignore`.
- Design system: colour, typography, spacing and radius tokens, the app icon and logo, `AppSymbol` (every icon in one place), and the shared components `HarakaCard`, `PrimaryButton`, `PillButton`, `LargeTitleHeader` and `SectionHeader`.
- App state and routing: `AppState`, `RootView`, the `SessionService` protocol with a mock, and the debug role picker.
- Navigation: a tab bar for each of the four roles, each tab with its own navigation stack, the system Liquid Glass tab bar (`HarakaTabScaffold`), the Quick Log sheet, and a placeholder screen for every tab.
- Tests: unit tests for role routing and UI tests for tab navigation.
- Fixed a flaky UI test: signing in now waits up to 15 seconds for the role picker, because the first launch on a fresh Simulator can be slow.
- `PillButtonStyle` is now shared, so other buttons can use the pill look.

**Done (F15):** the Admin Overview (platform numbers, new sign-ups chart, "Action required" list), the report queue and Review Report (the reported content, the author's history, Remove with a confirmation, Warn, Dismiss), and Expert Verification (applications queue, submitted documents with a preview, checklist, note to the applicant, Approve and Reject). Approving an expert who has a listing makes them appear in Find an Expert (F14). The admin can also suspend (1 day, 7 days or 30 days) or ban a user with a reason and an optional note, choose the reason the author is sent when a post is removed, list every account on a Users tab (name, role and Active, Suspended or Banned, with a search and an All / Suspended / Banned filter), suspend or ban anyone from there and lift a decision, and warn the owner of a flagged group, remove the group or dismiss the flag. Built on `AdminStore`, with unit tests (`AdminTests`) and UI tests.

**Verification (F15):** after signing in, a coach or advisor who isn't verified is asked for a photo ID and up to four certificates (photos or PDFs). The files go to Cloudinary, and their addresses are in `verificationDocuments/{uid}`, which only that expert and the admins can read. Until an admin approves them, a coach can't create, change or assign programs, an advisor can't create, change or assign meal plans, and neither can set their availability. Approval unlocks these while the app is open. After a rejection they see the admin's note and can send again. `firestore.rules` also checks this for programs and meal plans. `-sampleData` accounts count as verified.

**Done (F14):** the Find an Expert list (coaches and nutrition advisors, search by name or specialty, filter chips), the Expert Profile (credentials, stats, bio, reviews, Message and Book Session), the Book Session sheet (session type, seven-day date strip, hourly slots (only the times the expert can take), note, summary and confirmation), and the member's upcoming sessions on Find an Expert and each profile, with Cancel. A member can hold up to two upcoming sessions, and one per day, with each expert, with no limit on how many different experts they book, and can't be in two overlapping sessions; cancelling frees the slot again (see Booking and availability below). Coaches and advisors have a Schedule tab where they accept or decline booking requests and set their working hours for each weekday and switch hours or single times off; a member sees "Awaiting confirmation", "Confirmed" or a declined notice, can reschedule a session, gets a reminder before it, and can rate and review a finished session. For a signed-in account, the experts are the coach and advisor accounts an admin approved, and each one has their own bookings, Schedule and messages (their expert id is their account id). They write their about, specialties, languages, price and kinds of session from their Profile tab (`ExpertDetailsView`). The sample experts are only in sample-data runs. Built on `ExpertStore`, with unit tests (`ExpertTests`, `CrossAccountTests`) and UI tests.

**Done (F13):** the Coach Dashboard (stats, "Needs attention" with review, nudge and AI-plan tasks, next session, programs), the program library and Program Builder (weeks, days, exercises with sets, reps and rest, save as draft, assign to clients), and the Client Workout Review (summary, form video, heart-rate chart, feedback cues and written feedback). Built on `CoachStore`, with unit tests (`CoachTests`) and UI tests. A member sends a finished workout to their coach from the Train tab (Coach Feedback), with a form video of one exercise if they want, and reads the coach's feedback there; the coach reviews it, sees each client's progress on the program and can remove a client from it. F13's "Message" button opens a chat with the client (F12). A Haraka AI week plan a member sends (F2) is saved in `planReviews/{planID}`: the coach reads and approves that plan, and the member is told.

**Done (Account Settings and Notifications, not numbered in the Design Document):** from the Profile tab a member opens Account settings: Edit profile (name, gender, goals, age, height, weight, activity level, accessibility, Ramadan Mode), Privacy (who sees the profile, sharing progress with coaches and advisors, friend requests), Change password (strength label, current password checked), Delete account (type DELETE, then the member is signed out) and Notifications. The bell on the Profile tab shows the unread count and opens the notification list (unread dots, tap to mark read, swipe to delete, Mark all read). Built on `AccountSettingsStore` and `NotificationStore`, with unit tests (`AccountSettingsTests`) and UI tests. For real accounts they are saved in Firestore (`FirebaseAccountSettingsService`, `FirestoreNotificationService`).

## Booking and availability

Booking is two separate checks, and a session is booked only when both pass. `ExpertStore` makes them in the booking logic itself (not only by disabling buttons), so the rules hold however a request arrives.

**Member booking restrictions** (per coach or advisor, each counted on its own):
- At most **2 upcoming sessions** with the same expert, and at most **1 per day** with the same expert.
- **No limit** on the total number of upcoming sessions, or on how many different experts a member books.
- A member can't have **two overlapping sessions**, with the same or different experts. Back-to-back sessions are allowed.
- Waiting (requested) and confirmed sessions count. Completed, cancelled and declined sessions don't, so a finished session frees the limit.
- Free and paid sessions follow the same rules. The price (or "Free") is shown before confirming. There are no payments, packages, subscriptions or credits.
- A refused booking says why, for example "You have the maximum of 2 upcoming sessions with this expert" or "You already have a booking with this expert that day".

**Coach and advisor availability** (Schedule tab): working hours for each weekday (or a day off), hours switched off on every day, and single times blocked on one date. A time with a session can't be changed until the session is cancelled. An expert can't get two overlapping sessions. Members only see times the expert can take; times their own rules rule out are greyed with a reason.

**Gym operating hours:** a coach assigned to a gym (`Expert.gymID`) can only be booked while the gym is open. The gym's hours and the coach's own hours are kept apart, and a slot is bookable only if both allow it. Coaches without a gym use their own hours. An admin sets each gym's opening and closing hour for every weekday, or marks a day closed, from Overview › Gyms › Gym operating hours (`setGymHours`). The change applies at once to coach availability and member slots.

**Booking window:** members can book from today for 7 days (`ExpertStore.defaultBookingWindowDays`). The window is a setting of the store (`ExpertStore(bookingWindowDays: 14)`), not a hard-coded rule. Slots stay on the hourly grid from 8 AM to 9 PM.

**How clashes are prevented:** a real booking runs in a Firestore transaction (`FirestoreExpertService.book`). It writes the booking together with a hold on that expert's hour, and fails if the hour is already held, so two phones can't book the same hour with one expert. The member's own limits (2 upcoming and 1 per day with each expert, no overlaps) are checked in `ExpertStore` on the phone, not on the server. `-sampleData` uses `MockExpertService`, in memory, with the same checks.

## Haraka AI

Feature 2's AI Coach Chat (Screen 2.1) answers the member's questions from their own data for today (`WellnessStore`). `HarakaAI` tries, in order:

1. **Safety questions** (pain, injury, feeling faint) are answered on the phone by the offline coach: stop, see a doctor or call 999. They are never sent to a model.
2. **`AIGuard`** refuses prompt-injection attempts on the phone and limits AI requests to 8 a minute.
3. **Google Gemini** (`FirebaseGemini`, model `gemini-3.5-flash-lite`), through Firebase AI Logic. The system prompt is `AIGuard.systemPrompt`; only today's numbers are sent, never the member's name or email.
4. **Apple Foundation Models** (the on-device Apple Intelligence model in iOS 26), if the phone or Mac supports it. Free, no key, nothing leaves the device.
5. **The offline coach** (`HarakaAICoach`), which always works.

**No API key needed:** the app calls Gemini through the team's Firebase project, and Firebase keeps the key on Google's servers. Pull the repo, run the app, and it works. Never add a Gemini key to the app or the repo: the repo is public, and Google disables any key it finds on GitHub. If Gemini can't answer (no internet or the free limit is used up), the on-device model or the offline coach answers. Then a small label under the answer says so ("On-device AI" or "Offline coach"). A Gemini answer has no label.

**AI Weekly Plan (Screen 2.2):** the app sends the member's goals, age, activity level, accessibility need, recent days and the temperature, without the data that is switched off in AI Coach Settings. Gemini answers in a fixed JSON format, then the on-device model or the offline plan maker (`WeeklyPlanMaker`) is used if it can't. `WeeklyPlanRules` checks every plan before it is shown:

| Rule | Limit |
|---|---|
| Calories | 1,500 to 3,200 a day; at least 2,000 for members under 18 |
| Training | At most 5 training days a week, 10 to 60 minutes a day |
| Steps and water | 2,000 to 15,000 steps and 6 to 14 glasses a day |
| Low-impact need | HIIT becomes yoga, and hard becomes moderate |
| Hot weather | Training moves to the evening |

**AI Coach Settings (Screen 2.3):** data that is switched off is never sent to the AI. The total Wellness Score is also left out when any part of it is switched off, because it would give the other numbers away.

**App Check:** Firebase App Check is not in the app yet, so it is not enforced for AI Logic. Google starts enforcing it on 21 January 2027, and Gemini stops answering then unless App Check has been added.

## Firebase

The app is connected to one shared Firebase project (**harakaapp-60d7f**, Firestore, free Spark plan).

- **Package:** the Firebase iOS SDK (`firebase-ios-sdk`, version 13.2.0, products `FirebaseCore`, `FirebaseFirestore`, `FirebaseAuth`, `FirebaseMessaging` and `FirebaseAILogic`), added with Swift Package Manager. It is the only outside library in the app. Xcode downloads it the first time you build, so the first build is slower.
- **Config:** `Haraka/GoogleService-Info.plist` holds the project settings. `HarakaApp` calls `FirebaseSetup.configure()` once when the app starts.
- **Check it works:** in a Debug build the role picker shows **Firebase: connected ✓** at the bottom. It writes one small document (`_health/ping`) and reads it back from the server. This check needs a signed-in account, so an error there while signed out is expected.
- **Already on Firestore:** group activities (F5). The activities are in `groupActivities`, who joined is in `groupActivities/{id}/participants`, and each member's joins are in `members/{id}/joinedActivities`. `FirestoreGroupActivityService` adds a set of sample activities (their ids have the date) the first time, and again when fewer than three are left or no live session is open, so there is always something to join and a session to open; it never overwrites an activity that already exists. Joining and leaving run in a database transaction, so the last spot can't be taken twice. The member is the signed-in account (the Debug role picker's sample users fall back to `DeviceMemberID`). If Firestore doesn't answer within 10 seconds (no internet), the map shows "Couldn't load activities" with a Try again button.
- **Live Group Session (5.3):** while a session runs, each member's own document in `groupActivities/{id}/participants/{memberID}` gets `name`, `latitude`, `longitude`, `distanceKm`, `isLive` and `updatedAt` (the position is removed when the member pauses, ends or turns location off), and chat messages and SOS alerts are in `groupActivities/{id}/liveMessages`. `FirestoreLiveSessionService` uses snapshot listeners, so a change on one phone reaches the others in a moment. A member who stops sending positions for two minutes drops off the map; standing still is fine, because the phone still sends every 30 seconds. A write gives up after 8 seconds, so with no internet the screen says the group can't be reached, and an SOS that didn't arrive says **SOS not sent**. Sending it again reuses the same message id, so the group never sees it twice. An SOS pressed before the phone knows where it is goes out at once, and the location is added to the same message when it arrives.
- **Workouts (F4):** finished workouts are in `members/{uid}/workouts/{workoutID}`. The member can open one from History, change its effort and notes, or delete it. `FirestoreWorkoutService` does this behind `WorkoutService`. The "Continue program" card on Train and Home is the program a coach assigned (Feature 9), at the first day the member hasn't finished; without one there is no card. The coach's programs are in `coachPrograms`, and assigning one saves a copy for the member in `members/{uid}/assignedProgram/current`, which their app reads. The member can open the full program from the card on Train.
- **Habits, weight and badges (F6, F9):** goals are in `members/{uid}/habits/{habitID}`, weigh-ins in `members/{uid}/weights/{yyyy-MM-dd}`, the chosen buddy in `members/{uid}/buddy/current`, what the buddy may see today in `members/{uid}/buddyShare/today` (only that buddy can read it), and earned badges in `members/{uid}/achievements/badges`. XP isn't stored: it is counted from the member's activity each time, so it can't disagree with it.
- **Coach feedback (F13):** a workout a member sends is in `clientWorkouts/{id}`, with the coach's feedback. A form video adds `formVideoURL` (its Cloudinary address), `formVideoExercise` and `formVideoSentAt` to it.
- **Showing the failure cases:** with `-sampleData`, add `-locationOff` to act as if location was refused, `-liveSessionOffline` to act as if the group can't be reached, or `-workoutsOffline` to act as if a finished workout can't be saved. `-photoPosts` fills the feed with 100 posts of large photos.
- **Sign-in (Feature 1):** Firebase Authentication with email and password (product `FirebaseAuth`). Each user has a document `users/{uid}` with `name`, `email`, `role` (`member`, `coach`, `advisor` or `admin`), `gender` (`male` or `female`; missing on accounts made before 1 Jan 2027, until they choose one in Edit Profile), `createdAt`, `verification` (`pending` for new coaches and advisors, until an Admin approves them in F15) and `healthProfile` (Screen 1.3). `FirebaseSessionService` does this behind the `SessionService` protocol; the app remembers who is signed in and opens their tab bar on launch. Admin accounts are made by the team: create the user in the app or console, then set `role` to `admin` in their document. **Email/Password must be enabled** in the console (Authentication → Sign-in method). Now that members have real ids (`appState.currentUser?.id`), community, challenges and chat use them (`DeviceMemberID` is only for the Debug role picker), and the Firestore rules can check them.
- **Debug role picker:** a normal Debug run opens the real Sign In, with a small "Developer: choose a role" button that opens the role picker (offline sample users, as before). UI tests start with `-sampleData` and still get the role picker first; add `-signInFlow` to test the real Sign In with in-memory accounts (sample: `naser@example.com` / `Haraka123`).
- **Also on Firestore:** friends. `friendships/{idA_idB}` is one document per pair of accounts (the two ids in alphabetical order) with both names, who asked, and `status` (`pending` or `accepted`). `FirestoreFriendService` listens to the member's own, so a request reaches the other phone as it is sent. Only accounts with the member role are found, because coaches and advisors have no Community tab to answer in. Deleting an account doesn't remove its friendships and challenge places yet.
- **Also on Firestore:** friend challenges (F10). A challenge between real members is one shared document in `challenges` (its id starts with `friends-`), with everyone in it in `memberIDs`, so scores, answers and leaving reach the others. Inviting a group invites the real members of a community group the member joined (50 at most). Only the host can cancel; the others leave. The sample challenges are each member's own copy in `members/{id}/challenges/{challengeID}`; `members/{id}` has `challengesSeededAt` and `leftChallengeIDs` (the ones they left, which don't come back). `FirestoreChallengeService` adds the sample challenges the first time, and again when none is running or coming up. The Steps Battle gets one step update from its sample friends (remembered in the `stepsSynced` field so it is added only once).
- **Also on Firestore:** the community (F11). Posts are in `communityPosts` (likes are a count plus `members/{id}/likedPosts`, comments are inside the post), groups are in `communityGroups` (with their members and events), and reports are in `reports`, so every phone sees the same feed and groups. Each member's own records are under `members/{id}`: `likedPosts`, `joinedGroups`, `goingEvents`, `reportedPosts` and `deletedPosts` (also written when an admin removes a post, so a shared workout isn't posted again). The app never adds posts or groups of its own: everything in the feed and the groups list was saved to the database by an account. Counts change in transactions. The member is the signed-in account. Photos are uploaded to Cloudinary and the post keeps their addresses in `photoURLs`; older posts with photos inside them (`photos`) still show. What a phone saved under its old phone id (before 25 Dec 2026) stays in the database but no longer belongs to anyone, except shared workouts, which move to the account when it opens the feed (one whose post was deleted back then is posted again). "Friends" posts are shown to the author's friends only. A member's own group has an id that starts with `community-`, and its maker is the host.
- **Also on Firestore:** chat (F12). A conversation is `chats/{chatID}` (kind, title, `memberIDs`, `adminIDs`, the pinned text, the latest message for the inbox row, `unread` per member and `reads` per member for "Seen"). Its messages are `chats/{chatID}/messages/{id}` (a poll keeps its `votes`, one entry per member, in the message), and who is in the chat and typing is `chats/{chatID}/presence/{memberID}`. Reported messages go to `reports` with `targetType: "chatMessage"`, for Admin Moderation (F15). The ids say what a chat is: `group_{groupID}`, `challenge_{challengeID}`, `direct_{idA}_{idB}`, `contact_{id}` (a sample client or expert) and `group_{uuid}` for a group made in New Chat, the only kind whose admins add and remove people. `FirestoreChatService` listens with snapshot listeners and uses the signed-in member's Firebase user id and name. New Chat searches `users` by the start of the name (a range query on `name`, tried as typed, in lower case and with capital letters, 20 results at most), so it needs no list of every account. Searching without regard to capitals would need a lower-case copy of the name saved at sign-up (Feature 1).
- **Testing chat with two phones:** sign in with real accounts (Create Account), one on each phone. The Debug role picker uses a sample user, so there the app uses each phone's own id instead, and the chat works but names show as the sample name.
- **UI tests use sample data:** they start the app with `-sampleData`, so features use their in-memory sample services and the role picker skips the connection check. The tests never read or write the real database. Add the same launch argument to any new UI test setup.
- **Also on Firestore:** nutrition (F7 and F8). Logged foods are in `members/{uid}/nutritionEntries/{entryID}`, and targets, favourites, saved meals and own foods are in `members/{uid}/nutrition/profile`. The advisor a member chose is in `nutritionClients/{memberID}`, meal plans are in `mealPlans/{planID}` and feedback is in `nutritionFeedback/{feedbackID}`. `FirestoreNutritionService` and `FirestoreAdvisorService` do this behind `NutritionService` and `AdvisorService`; `-sampleData` uses the mocks.
- **Also on Firestore:** wellness days (F3). Each day is one document, `members/{uid}/wellnessDays/{yyyy-MM-dd}`, with that day's numbers, such as steps, calories, water, sleep and mood. `FirestoreWellnessService` does this behind `WellnessService`; `-sampleData` uses the mock.
- **How features use it:** features keep depending on their service protocol (`WorkoutService`, `GroupActivityService`, `ChallengeService`, `CoachService`, and so on). To save data, add a Firestore-backed class that conforms to the same protocol and use it in the store's default `init`. The screens and the sample-data services do not change, and the tests keep using the sample-data services, so they run without internet.
- **Rules:** `firestore.rules` holds the real rules: everything needs a signed-in account, nobody can make themselves an admin, and a member's workouts, joined activities and live positions can only be written by that member. A nutrition diary is read only by its member and the advisor they chose, and meal plans and feedback only by that advisor and client. Friendships and challenges between friends are only open to the members in them. The community, the chat and the sample challenges still only check that someone is signed in, so they can be made stricter. A suspended or banned member can still read and send an SOS, but can't post, comment, send messages or lift their own ban. **They are published** (last on 31 Dec 2026). So the Debug role picker's sample users can't reach the database (they aren't signed in); use a real account or `-sampleData`. Don't change the rules in the console without telling Mohammed.
- **Never commit** passwords, service-account files or other private keys. `GoogleService-Info.plist` is fine to commit: it only says which project to talk to. What protects the data is the Firestore rules, not hiding this file.

## Cloudinary

Photos and videos are stored in Cloudinary (the brief asks for it). Post photos (F11), the form videos members send their coach (F13), and the ID and certificates of coaches and advisors (F15) use the shared service.

- **No package.** The app sends one `multipart/form-data` request with `URLSession`, so Cloudinary adds no outside library. Firebase is still the only one.
- **Account:** cloud name `k1nv5uaw`, folder `haraka`. The upload preset is **`haraka_unsigned`** (Unsigned, no overwrite). Both names are in `CloudinaryConfig.haraka`. They are not secret: an unsigned preset needs no key.
- **Never put the API secret in the app or in git.** Anyone can read it out of an iOS app. If the team ever needs to delete or transform files from the server, that needs a backend, which this project does not have.
- **How a screen uses it:** `let uploads = MediaUploads.makeService()`, then `try await uploads.upload(data, kind: .image, filename: "meal.jpg")`. It returns an `UploadedMedia` with the `https` address to save in Firestore. Photos are limited to 10 MB and videos to 100 MB, and errors are `MediaUploadError`.
- **Sample data:** with `-sampleData` (UI tests) the service is `MockMediaUploadService`, which returns a made-up address and sends nothing. `CloudinaryMediaUploadService` is the real one.
- **Tests:** `MediaUploadTests` covers the request, the form body, reading the server's answer, the size rules and the mock. The real preset was also checked by uploading a test image and a form video.

## Design decisions

The Design Document allows the design to evolve as long as every change is documented. These are the places where the app differs from the Figma prototype, and why.

| Decision | Prototype | App | Why |
|---|---|---|---|
| Liquid Glass navigation | Floating white tab bar pill with grey outline icons, a solid peach highlight behind the selected tab, and a solid orange `+` | The system `TabView` bar. iOS 26 draws it in real Liquid Glass, so the size, the sliding highlight and the scroll-edge effect are Apple's own. The selected tab uses the app's orange. The orange `+` floats above the bar's right end on iPhone. On iPad the system moves the bar to the top of the screen, and the `+` stays in the bottom corner. Screen content scrolls underneath the bar | Liquid Glass is the native iOS 26 material for navigation (Apple Human Interface Guidelines), and using the system bar means it looks and behaves like every other iOS 26 app. It is used for the navigation layer only; cards and lists stay solid so content stays easy to read |
| Dark mode | Light mode only | Every neutral, Tint and Strong colour has a dark appearance, generated in OKLCH with the same hues as the light palette. `ColorContrastTests` checks the pairings against WCAG AA in both modes | The brief requires light and dark mode support |
| iPad | iPhone only | Runs natively on iPad in all orientations. Screens adapt by size class: with room (regular width) they switch to two columns (`AdaptiveColumns`) and card grids (`CardGrid`), and in narrow space (iPhone, or iPad Split View) they keep the prototype's single column. Text keeps the same sizes as on iPhone. The system moves the tab bar to the top | The brief requires the app to work on iPhone and iPad using adaptive layouts. Apple's guidelines say to use the extra space for more content, not to enlarge everything |
| Font | Inter | SF Pro (the iOS system font) | Scales automatically with Dynamic Type, includes Arabic letters (Inter has none; the AI coach answers in Arabic and members can write in it), and uses Apple's default 17 pt body size |
| Train Hub search (4.1) | Search bar always visible under the title | Search bar appears when the list is pulled down, as in Mail and Settings | On iOS 26 an always-visible search bar shrinks the title. The large "Train" title is kept, because the Design Document uses large titles to show where the user is |
| Train Hub `+` (4.1) | Round `+` next to the title | Not included | The Design Document gives it no function (it isn't in the screen's element list). The quick-start tiles and the Library already start any workout |
| Exercise video (4.2) | "Tap for form video" | "Tap for form guide": written form tips for each exercise | The app has no exercise videos; the tips give the same guidance |
| Outdoor Run, HIIT and Yoga tiles (4.1) | "GPS tracked", "Interval timer" and "Guided" | "Timed run", "Sets, short rests" and "Timed session" | The labels say what the app does. A run or yoga started here is a timer; distance by GPS is measured in the Live Group Session (5.3). HIIT is logged in sets with a 20-second rest timer |
| Heart rate (4.2) | Live bpm from an Apple Watch | The tile shows kg lifted (or reps for HIIT, and planned minutes for a timed session) | Heart rate needs HealthKit and an Apple Watch. A tile that always shows a dash tells the member nothing |
| Saved workout (4.1 History) | No screen drawn | Tapping a workout in History opens it, with Edit (effort and notes) and Delete | Members should be able to correct or remove what they logged |
| Workout Summary "Done" (4.3) | "Done" in the top bar and "Save Workout" at the bottom | "Save Workout" only | "Done" sat exactly where "End" is on the previous screen, so tapping End twice saved the workout before it could be rated. One primary action per screen |
| Nearby map (5.1) | Map zoomed into one neighbourhood, with filter chips and a search bar above it | The map starts on central Manama and zooms to fit the matching activities when a filter is chosen. The filter chips float over the map in Liquid Glass | Zoomed out to all of Bahrain, pins a few hundred metres apart overlap and can't be tapped. The chips are controls floating over content, so they use the navigation material |
| Live Group Session entry (5.3) | Opened from the activity | A **Join Live Session** button on Activity Details, for members who joined, from 30 minutes before the start until 4 hours after it, and only for activities with a route | Without a rule nothing says when "live" starts. Yoga and other activities without a route have no distance or leaderboard to show, so they have no live session |
| Live Group Session in the demo (5.3) | Real members moving | In sample mode (`-sampleData`, UI tests and the demo) eight sample members and the member walk the route a little faster than real walking (about 2 m/s), so progress shows in minutes. Real builds use the phone's GPS and Firestore | A demo has one phone and one person, and a real walk is too slow to show. Two phones on the real database already see each other |
| Live leaderboard (5.3) | Rows 1 and 2 | The top two members, plus the member's own row with their real rank if they are lower | Keeps the screen short, and the member can always find themselves |
| SOS (5.3) | Shares location with the host and an emergency contact | Sends an SOS message with the member's location to everyone in the session, shown to them in the message strip and the chat. If location is off or the SOS can't be sent, the alert says so and suggests calling 999. Another member's SOS is pinned on the map | The final feature list has no separate emergency contact, and an SOS sends no push notification. The host sees it while the session is open |
| End (5.3) | End finishes and opens the Summary | Asks "End this session?" first, then opens the Workout Summary (4.3), which saves the session to History | One accidental tap must not end a walk. The session is saved as a Walk, Outdoor Run or Cycle, with its distance |
| Calendar and Apple Health (5.2, 4.3) | Joining adds the activity to the calendar, and saving a workout syncs to Apple Health | Joined activities stay in the app and workouts are saved in Firestore. Neither is sent to Calendar or Apple Health | They are not in the final feature list |
| Activity host (5.2) | "Verified coach · 4.8 ★" | Same for coaches. Members and clubs who host show "Community host", and only verified coaches link to a profile (Feature 14) | The Design Document allows members as well as coaches to host activities |
| New Challenge "Create" (10.2) | "Create" in the top bar and "Create Challenge" at the bottom | "Create Challenge" only | The two did the same thing. One primary action per screen |
| Inviting a group (10.2) | Group row with a chevron | The group row is ticked like a friend | The whole group is invited, so there is no further screen to open |
| Challenge scores (10.3) | Live steps from everyone's phones | In a challenge with real friends each member records their own steps or habit, saved workouts count in Workouts and Active minutes challenges (also one saved up to two days after the challenge ended), and every change shows on the others' leaderboards straight away. The sample challenges have sample people with sample scores | Steps need HealthKit |
| Leaving and cancelling (10.3) | Not shown | "Leave Challenge", or "Cancel Challenge" for its host, in the "…" menu with a confirmation. A challenge can't be changed after it is created | Changing the rules halfway would be unfair to the others |
| Friends | Not shown | A Friends screen, opened from the Community tab and from New Challenge | Challenges and "Friends" posts need to know who the member's friends are |
| Making a group (11.2) | Not shown | `+` on the Groups section. The maker is the host, who can delete the group but not leave it | A group always has someone responsible for it |
| Editing a post (11.1) | Not shown | "Edit" in the "…" menu changes the text, and the post then says "Edited" | Readers and commenters can see that the words changed |
| Logging steps and habits (10.3) | No button | "Log Today's Steps" and "I Did It Today" on the leaderboard | Nothing in the app measures steps or a challenge habit yet, so without this those challenges could never progress |
| Invite selection (10.2) | Grey tick beside selected friends | A filled tick when selected, an empty circle when not | The choice doesn't rely on colour alone |
| Helper text (Community, Train, Group Activities, Habits, Achievements) | Short explanations under titles, fields and buttons | Icons and short titles only. Text stays where it is needed: errors, a warning before something is deleted, and who can see a group. Friends has an "Add a friend by name" field and icon buttons for add, accept and decline, each with a VoiceOver label | Other social apps don't explain what a friend or a chat is, and the screens are easier to read |
| Community `+` (10.1) | Round `+` beside the title | `+` in the navigation bar | The standard iOS place for it with a large title |
| Challenge chat on create (10.2) | Creating a challenge opens its group chat | The sheet closes and the challenge is listed. The leaderboard's chat button opens the challenge's chat | Opening the chat is one tap from the leaderboard, so the new challenge isn't skipped past |
| Habit goal (10.2) | No goal field | Habit challenges have an optional "Daily goal" field, shown on the leaderboard | Otherwise nobody knows what "I Did It Today" means |
| Invitations list (10.1) | One invitation with an orange Accept | Each invitation in the Invites list has its own orange Accept | Every invitation is answered where it is, as on the Active list |
| Suggested challenge (10.1) | "10K steps weekend" | Opens a filled-in 3-day Steps challenge that starts today | Challenges start on the day they are created; there is no step target yet |
| Rank changes (10.3) | "Rank-change notifications" | A message on the leaderboard while it is open | Push notifications need Firebase Cloud Messaging |
| Send a Cheer icon (10.3) | Heart | Clapping hands | The app uses one symbol per meaning, and the heart already means Mind |
| Like icon (11.1) | Heart | Thumbs-up | The app uses one symbol per meaning, and the heart already means Mind |
| Messages and New Post (11.1) | Two round buttons beside the large title | Messages (all three Community sections) and a pencil for New Post (Feed only) in the navigation bar | The standard iOS place for them with a large title |
| Photos in posts (11.1, 11.3) | Photo and Add tiles, camera and location icons | Up to four photos from the library, shrunk to 1,600 pixels and uploaded to Cloudinary when the member taps Post. The feed shows each photo whole in its own shape, several as a row to swipe through, and a tap opens it full screen with zoom. No camera or location button, and no privacy notice in New Post | Deleting a post doesn't delete its photos from Cloudinary, because that needs a secret key an app must not hold. Anyone with a photo's link can open it. The feed only keeps photos near the screen in memory and asks Cloudinary for a smaller JPEG copy (1,080 pixels); full screen loads the original. The notice was removed because other social apps don't show one there. The Simulator has no camera, and the app has no location sharing for posts |
| Attached workout (11.3) | Workout card attached from the last session | Same, with an "Add last workout" button to add it back after removing it with the X | Removing it by mistake shouldn't be permanent |
| Reporting a post (11.1) | "Report" in the "…" menu | "Report" asks for a reason, saves the report in the `reports` collection for Admin Moderation, and hides the post from the member's feed (it stays hidden after restarting). Members get "Delete" on their own posts | The member sees the result straight away; Admin Moderation (Feature 15) reads the reports later |
| Comments (11.1) | A comment count | Tapping the count opens a sheet with the comments and a field to add one | The count is only useful if comments can be read and written |
| Private groups (11.2) | Not shown | A private group shows a lock and keeps its posts, events and members hidden until the member joins | The Design Document gives groups a public or private setting |
| Join Event (11.2) | Adds the event to the calendar and the live map | The button changes to "You're Going" and the member's count goes up. Only members can join, and leaving the group leaves its events | A group's event is not a live activity (Feature 3), so it has no live map, and Calendar is not in the final feature list |
| Group chat tab (11.2) | The group's chat | A "Group chat" row that opens the group's chat (12.2) | The chat is a screen of its own, so the tab links to it |
| Coach Dashboard numbers (13.1) | Fixed numbers in the mockup | Active clients, To review and Sessions today are counted from the coach's clients, workouts and bookings, and change as the coach reviews workouts | The numbers stay true to what the screen lists |
| Coach name and role (13.1) | Small line under the "Clients" title | The iOS 26 navigation subtitle ("Fitness Coach · Coach …") | The system subtitle sits in the navigation bar, matches the rest of iOS and scales with Dynamic Type |
| Session Join (13.1) | "Join" opens the video call | No Join button. The next session shows the client, "In person" and its length | Every session is in person, so there is no call to join |
| New week (13.2) | "+ Add week" adds an empty week | A new week starts as a copy of the last one, which the coach then edits | Most programs repeat a week with small changes, so a copy saves typing |
| Exercises (13.2) | Free-text exercise names | Exercises are picked from the same searchable library as the Train Hub (Feature 4) | Coach programs and member workouts then use the same exercise names and form tips |
| Heart-rate chart (13.3) | A chart of the client's heart rate with a "This week" caption | A Swift Charts line of sample heart-rate data, labelled with the session's average bpm | Real heart rate needs HealthKit and an Apple Watch. The chart covers one workout, so the average is more useful than "This week" |
| Form-check video (13.3) | A playable video of the client's set | The member can add a video of one exercise when they send a workout. It is shrunk to 720p, uploaded to Cloudinary, and the coach plays it in the review, also in full screen. A video sent after the coach replied puts the workout back in "Needs attention" | A phone's own 4K video is too big to send quickly. Sending a new video doesn't delete the old one from Cloudinary, because an unsigned upload can't delete |
| Send Feedback (13.3) | Sends feedback to the client | Saves the feedback with the workout, marks it reviewed and tells the client in their notifications | Same as the prototype for real accounts; with `-sampleData` nothing is sent |
| Feedback keyboard (13.3) | Not shown | A Done button above the keyboard | The feedback field takes several lines, so Return adds a line. Done puts the keyboard away so Send can be reached |
| Sign in with Apple (1.1) | "Sign in with Apple" signs in | Removed; members sign in with email and password | It needs the Sign in with Apple capability on the team's paid Apple Developer membership |
| Field icons (1.1, 1.2) | Envelope and lock icons inside the fields | Labels above the fields, no icons; the password field has a show/hide button | The envelope already means "invitation" in the app's symbol list (one symbol per meaning), and labels are clearer for VoiceOver |
| Sign-up steps (1.2) | "Step 1 of 3" for everyone | Members see 3 steps; coaches and advisors have 1 and go straight to their workspace | Goals, the health profile and the pillar tour are about the member's own wellness |
| Gender (1.2) | Not asked | Everyone chooses Male or Female at sign-up and can change it in Edit Profile. Members see it on coaches and advisors, and coaches and advisors see it on booking requests and sessions | Sessions are in person, so both sides know who they are meeting, and the Female coach filter uses it |
| Back on Goals (1.3) | Back button | No Back; "Skip for now" instead | The account is already created at this point, so going back to Create Account could only fail with "already registered" |
| Apple Health (1.3) | Connects Apple Health | Removed; members log their day with Quick Log | Reading HealthKit needs the HealthKit capability and a real iPhone; the Simulator demo has no health data |
| Password strength (1.2) | "Strong" label | Too short / Weak / Fair / Strong, from length and the kinds of characters | Tells the member how to improve it; Firebase itself only needs 6 characters, the app asks for 8 |
| Quick Tour (1.4) | The last of three cards | All three cards: what Haraka is, the Quick Log `+`, and the four pillars, with Next, Skip and page dots | The Design Document describes a three-card tour |
| Home greeting (3.1) | Greeting, date and bell/profile buttons in the screen content | The greeting is the navigation title and the date its subtitle; the bell and profile buttons are in the navigation bar. Profile switches to the Profile tab | The standard iOS large title, like the other tabs. The bell opens Notifications |
| Today's workout (3.1) | "30 min · from your AI plan · 7:30 PM" | "45 min · from Coach Sara's program" | The card shows the member's real next workout from Feature 4. An accepted AI plan (Feature 2) has its own card below it |
| Habits card (3.1) | "Today's habits · 4 of 5 done" | The real count from Habits. Without goals it says "Habits & goals" | A new member needs a way in to add their first goal |
| Habit rows (6.1) | Sleep and steps show a percentage | They show a log button, and a row opens the goal | Steps and sleep are typed in, because the app doesn't read Apple Health |
| Past days in the week strip (6.1) | View completion on earlier days | Same, view only | Logging for an earlier day would let a member repair a broken streak |
| Goal page, Mood & Weight (6.1) | Not in the prototype | Two extra pages with history and charts | Asked for in the tutor's feedback |
| Badges (9.1) | First 5K and AI Explorer | First Run and Record Breaker | Workouts have no distance, and AI chats aren't counted |
| Levels (9.1) | "2,340 / 3,000 XP to Level 8" | 2,340 XP is also level 7, and level 8 starts at 2,800 | One formula for every level is easier to explain |
| Profile (9.0) | Level bar inside the name card, Workouts tile | The level has its own card, and workouts are in "Your training" | The name card is shared by every role's Profile |
| Heat banner (3.1) | "Feels like 41°C" from the weather | Live "feels like" temperature for Bahrain from Open-Meteo; shown from 38 °C | WeatherKit needs a paid developer account; Open-Meteo is free, needs no key, and the app doesn't need the member's location |
| Wellness Score formula (3.2) | Not specified | Average of the four pillars, 25% each, against daily targets (see Naser's section) | Fair and easy to explain, as answered in the Tutor Interview (question 5) |
| Wellness Score chart (3.2) | One trend line for every range | Day shows today's four pillars as bars; Week and Month show the daily score trend | One day has only one score, so a line wouldn't show anything |
| Pillar rows (3.2) | Each row opens "the related screen" | Move opens Train, Eat opens Nutrition, Rest and Mind open Habits (6.1) | Where each pillar is improved |
| Quick Log voice (3.3) | "Or just say it" processed by Haraka AI | A text field that understands short sentences ("2 glasses", "slept 7 hours", "walked 20 minutes", "ran 2 km", "10k steps", "feeling great") and asks for one thing at a time; the keyboard's dictation button speaks them | The sentence reader works offline and answers at once, without using the free AI limit |
| Quick Log Mood and Sleep (3.3) | Tiles only | Mood asks with an action sheet (five moods), and Sleep opens a wheel in half-hour steps | One more tap, but the amount is right |
| Quick Log Workout (3.3) | "Start now" | Starts the next program workout (or a Strength workout without a program); closing it also closes Quick Log | The same Active Workout as the Train Hub (Feature 4) |
| Expert list filters (14.1) | Filters by session type, coach gender, language, level and price | Three chips (Female coach, Arabic, Beginner) and Up to 10 BD. There is no session-type filter, because every session is in person. Several can be on at once, and an expert must match all of them | Each filter is a clear yes/no rule, so the result is easy to predict |
| Verified badge (14.1, 14.2) | Shield shown for experts an Admin has verified | Same: an Admin approves the account in Expert Verification (15.3), and unverified experts are not listed. Sample experts carry a verified flag | Members only see experts someone has checked |
| Expert pricing (14.1, 14.3) | Price shown per expert | Price is per 60-minute session, in Bahraini dinars (BD) | The app's currency for Bahrain; one fixed session length keeps booking simple |
| Time slots (14.3) | Time slot grid with unavailable slots dashed | Hourly slots from 08:00 to 20:00 over the next seven days. Past hours, the expert's busy hours and booked hours are dashed and disabled | Matches the prototype; members can't book a time that is already taken |
| Booking saved in the app (14.3) | Booking added to the calendar and the coach's schedule | The booking is on the member's upcoming sessions and in the expert's Schedule tab. The member is reminded one hour before a confirmed session. It isn't added to the iPhone's Calendar | Calendar is not in the final feature list |
| Message button (14.2) | Message opens a chat with the expert | Opens the two-person chat with the expert (12.2), the same one New Chat starts | The expert sees it in Messages and can reply |
| New Chat (12.1) | A pencil that starts a direct or group conversation | A pencil in the navigation bar. One person starts a direct chat, two or more make a group (with a name, and you are its admin). It never lists everyone: before anything is typed it shows the people you already chat with, and a search (two letters or more) finds anyone else by the start of their name, 20 at a time. People you pick stay chosen while you search again | The standard iOS place for it. Real accounts are the only people who can answer |
| Search and filters (12.1) | A search field with a microphone, and All, Groups, Coaches and Unread chips | The system search field, and All, Friends, Groups and Coaches chips. Coaches and advisors see All, Direct and Groups. An unread chat already shows its count in the list. Search looks at the chat name and its latest message | Members look for a friend's chat more often than anything else. Searching every old message would need a search service. Voice input isn't part of the app yet |
| Chat header (12.2) | Group icon, name, "6 members · 3 online" and a video-call button | The group's initials instead of an icon, the name and the counts, without the video-call button. "Online" means seen in the chat in the last 45 seconds. When someone joins, the chat shows "Khalid joined" | A people icon looked the same as the Members button next to it, and initials tell groups apart in Messages. Online needs no extra service. A button that does nothing is worse than none, and video calls are not in the final feature list |
| Pinned banner (12.2) | A pinned announcement | Same. A group admin pins a message from its long-press menu and unpins from the banner. The member who first opens a group or challenge chat is its admin (until groups know their hosts by account id, which needs Feature 1 ids in Feature 11) | The long-press menu is where iOS puts message actions |
| Message bubbles (12.2) | Own messages in solid blue with white text | Own messages on Indigo Tint with dark text and an indigo border | White text on a Strong colour fails the contrast check in dark mode (see the colour notes) |
| Shared walk (12.2) | A shared walk card with distance and route | A shared workout card (name, minutes, calories, personal record) from the member's saved workouts | A saved walk has its distance, but not its route |
| Attachments (12.2) | `+` attaches a photo, workout, poll or location, and a microphone sits in the field | `+` offers Poll and Share a workout. No photo, location or voice | Photos can use the Cloudinary service later, location sharing needs Core Location in chat, and voice needs recording |
| Typing indicator and Seen (12.2) | Typing dots | Dots with "Ali is typing…", and "Seen" under the member's latest message once someone else has opened the chat | The words help VoiceOver users, and Seen is the read status the Design Document describes |
| Remove and report (12.2) | Group admins remove messages, members report them | Same, from the long-press menu, with a confirmation first. A removed message stays as "Message removed". A report is saved in `reports` for Admin Moderation | Confirmation before a destructive action is a Design Document rule |
| Group members (12.2) | Not shown | A Members button lists who is in the chat. In a group made in New Chat its admins add and remove people, and anyone can leave | A community group's or a challenge's chat follows that group or challenge, so its people are changed there |
| Tab bar in a chat (12.2) | The tab bar is visible | The tab bar is hidden while a chat is open | The message bar sits at the bottom, where the tab bar would cover it and the keyboard |
| Expert profile link (14.2) | Profile opens from the expert in the list | Opened by the expert's id from the list, and by name from the activity host link (Feature 5) | Two experts can have the same name; Feature 5 only knows the name |
| Expert names and photos (14.1, 14.2) | Real photos | The account's name, and initials instead of photos | Accounts have no photo yet |
| Report queue (15.2) | Only the Review Report screen is drawn | The Reports tab lists open reports, the most reported first, then the newest. Review on the Overview opens the same list | The admin needs a way to reach each report |
| Warn User (15.2) | Warn User sends a warning | Warn User asks for confirmation first. Remove Post keeps its own alert | A warning goes to another member, so it should not happen with one accidental tap |
| Application queue (15.3) | Only the Expert Verification screen is drawn | The Verify tab lists applications, oldest first. Verify on the Overview opens the same list | The admin needs a way to reach each application |
| Approve and Reject rules (15.3) | Approve and Reject are always shown | Approve stays disabled until the applicant has sent documents and all three checks are on. Reject stays disabled until there is a note | The checklist is there to be used, and an applicant who is rejected must be told what to fix |
| Document View (15.3) | View opens each document | View opens an in-app preview of the uploaded photo or the PDF's first page. The sample documents have no real file behind them | The admin can compare the documents with the checklist without leaving the app |
| Verified badge for experts (15.3, 14.1) | Approve gives the verified badge | Approving a coach or advisor account shows them in Find an Expert the next time it opens; rejecting keeps them hidden | Members only see experts an admin checked |
| Overview numbers (15.1) | Fixed numbers in the mockup, with "Active users" and a daily active users chart | Open reports and pending experts are counted from the queues and change as the admin works. For a signed-in admin, "Total users" counts every account in `users`, "New this week" counts accounts created in the last 7 days (`createdAt`), and the chart shows new sign-ups on each day of this week. Sample-data runs show sample numbers | The app doesn't record when people open it, so active users can't be counted honestly; sign-ups come from data every account already has |
| Flagged groups (15.1) | "2 groups flagged" with an arrow | The arrow opens the flagged groups. For a signed-in admin they are the groups members reported; Remove deletes the group and Warn counts a warning on its host, who is told. Sample-data runs show sample groups | Members can report a group, so the admin needs to act on it |
| Reports source (15.2) | Reports from members | For a signed-in admin, the posts and chat messages members reported (`reports`), and new ones appear while the app is open. Remove Post deletes the post for everyone, and removing a message hides it in the chat. Sample-data runs show sample reports | — |
| Expert price tile (14.2) | Price shown as a stat | The tile is labelled "Price" instead of "Per session" | "Per session" wrapped to two lines and pushed the number out of line with the other tiles |
| Barcode lookup (7.3) | Scan a packaged food's barcode | Built in Sprint 1, then removed. Foods now come from the 44-food catalog, a search, or Add Your Own Food | The examiner advised that it was too advanced for the 1–3 weeks available, and it needs the camera of a real iPhone. The aim was a simpler feature that feels complete |
| Meal photo recognition (7.2) | AI recognises the dish in a meal photo | Gemini looks at the photo and suggests foods; Apple Vision on the phone suggests one if Gemini can't answer. The member confirms or changes each one before it is logged | A model can be wrong about a dish or a portion, so it only suggests and nothing is logged until the member taps Log Meal |
| AI plan drafting (8.3) | Haraka AI drafts a meal plan | The advisor builds each plan from the food catalog, with foods grouped by meal and servings they can change | The advisor stays in charge of what the client is told to eat |
| Feedback chips (8.2) | Quick-reply chips for meal feedback | A written feedback note | Keeps the feature small and complete in the time available; a note can say anything a chip could |
