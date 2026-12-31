import SwiftUI
import UserNotifications

@main struct HarakaApp: App {
    /// Passes the phone's push token to Firebase Cloud Messaging (PushNotifications.swift).
    @UIApplicationDelegateAdaptor(HarakaAppDelegate.self) private var appDelegate
    @State private var appState = AppState()
    /// Workout program, templates and history (Feature 4), shared by every Member tab.
    @State private var workoutStore = WorkoutStore()
    /// Group activities and the member's joins (Feature 5), shared by the map and details screens.
    @State private var groupActivityStore = GroupActivityStore()
    /// The member's friends and friend requests (Features 10 and 11).
    @State private var friendStore = FriendStore()
    /// Friend challenges (Feature 10), shared by the list and the leaderboard.
    @State private var challengeStore = ChallengeStore()
    /// Posts, groups and events (Feature 11), shared by the feed, the group pages and the composer.
    @State private var communityStore = CommunityStore()
    /// Chats (Feature 12), shared by Messages and every chat screen.
    @State private var chatStore = ChatStore()
    /// Clients, programs, workouts to review and sessions (Feature 13), shared by the coach's tabs.
    @State private var coachStore: CoachStore
    /// Verified experts, search and bookings (Feature 14), shared by Find an Expert, the profile and booking.
    @State private var expertStore = ExpertStore(
        // Two finished sample sessions let the demo show "Review"; reminders are real notifications
        // except in sample-data runs (UI tests), which must not ask for permission.
        service: MockExpertService(includesPastSessions: true),
        reminders: FirebaseSetup.usesSampleData ? NoSessionReminders() : LocalSessionReminders()
    )
    /// Moderation reports, expert applications and platform numbers (Feature 15), shared by the Admin tabs.
    @State private var adminStore = AdminStore()
    @State private var accountSettingsStore = AccountSettingsStore()
    @State private var notificationStore: NotificationStore
    /// Daily wellness data, the Wellness Score and Quick Log entries (Feature 3), shared by Home,
    /// the Wellness Score screen and the Quick Log sheet.
    @State private var wellnessStore = WellnessStore()
    /// Goals, habits and the accountability buddy, shared by Home, Habits and Achievements.
    @State private var habitStore: HabitStore
    /// XP, level and badges, shared by Profile, Achievements and the Badge Unlocked celebration.
    @State private var achievementStore: AchievementStore
    /// The member's nutrition diary (Feature 7), shared by the diary and the Log Meal sheet.
    @State private var nutritionStore: NutritionStore
    /// The member's nutrition advisor and what they sent (Feature 8, member side).
    @State private var memberAdvisorStore: MemberAdvisorStore
    /// Clients, meal plans and feedback (Feature 8), shared by the advisor's tabs.
    @State private var advisorHubStore: AdvisorHubStore

    /// Haraka AI's chat, weekly plan and settings (Feature 2), shared by Home, Train and its own screens.
    @State private var aiStore = HarakaAIStore()

    /// Make a new, empty feed and challenge list (at launch, and after someone signs out).
    private let makeCommunityStore: () -> CommunityStore
    private let makeChallengeStore: () -> ChallengeStore
    private let makeFriendStore: () -> FriendStore
    /// Account settings read and save the signed-in account (Firebase), or the sample member in sample-data runs.
    private let makeAccountSettingsStore: () -> AccountSettingsStore
    /// The bell's list: the account's Firestore inbox for real accounts, the sample list otherwise.
    private let makeNotificationStore: () -> NotificationStore
    /// Daily wellness data: Firestore for real accounts, the sample month in sample-data runs.
    private let makeWellnessStore: () -> WellnessStore
    /// Habits and badges belong to the signed-in account (Firebase), or the sample member in sample-data runs.
    private let makeHabitStore: () -> HabitStore
    private let makeAchievementStore: () -> AchievementStore
    /// Diaries, advisors and meal plans. The services stay for the whole app run: in sample-data runs they
    /// hold the data in memory, so what the member logs is there after switching to the advisor.
    private let nutritionService: any NutritionService
    private let advisorService: any AdvisorService
    /// The coach's clients, programs and feedback: Firestore for real accounts, the sample coach otherwise.
    private let coachService: any CoachService

    init() {
        // Reads GoogleService-Info.plist and connects the app to the team's Firebase project.
        FirebaseSetup.configure()

        // UI tests start the app with `-sampleData`, so they use the in-memory sample services and
        // don't depend on the internet or on what is saved in the database.
        if FirebaseSetup.usesSampleData {
            let appState = AppState()
            _appState = State(initialValue: appState)
            let userID = { appState.currentUser?.id ?? "" }
            nutritionService = MockNutritionService(memberID: userID)
            advisorService = MockAdvisorService(userID: userID)
            coachService = MockCoachService()
            // `-photoPosts` fills the feed with large photos, to test how it copes.
            makeCommunityStore = {
                CommunityStore(service: MockCommunityService(showsPhotoPosts: CommandLine.arguments.contains("-photoPosts")))
            }
            makeChallengeStore = { ChallengeStore() }
            makeFriendStore = { FriendStore() }
            makeAccountSettingsStore = { AccountSettingsStore() }
            makeNotificationStore = { NotificationStore() }
            makeWellnessStore = { WellnessStore() }
            makeHabitStore = { HabitStore() }
            makeAchievementStore = { AchievementStore() }
            // The failure cases can be shown without a real phone: `-locationOff` acts as if location
            // was refused, `-liveSessionOffline` as if the group can't be reached, and `-workoutsOffline`
            // as if a finished workout can't be saved.
            _workoutStore = State(initialValue: WorkoutStore(
                service: MockWorkoutService(isOffline: CommandLine.arguments.contains("-workoutsOffline"))
            ))
            _groupActivityStore = State(initialValue: GroupActivityStore(
                liveService: MockLiveSessionService(isOffline: CommandLine.arguments.contains("-liveSessionOffline")),
                positionSource: CommandLine.arguments.contains("-locationOff")
                    ? DeniedPositionSource() : SimulatedPositionSource.sample
            ))
        } else {
            // Real accounts (Feature 1): Firebase Authentication and the `users` collection.
            let appState = AppState(session: FirebaseSessionService())
            _appState = State(initialValue: appState)
            // The signed-in account's id. The Debug role picker signs in as a "mock-" sample user that
            // every phone shares, so it falls back to this phone's own id and two phones stay two people.
            let accountID = {
                let id = appState.currentUser?.id ?? ""
                return id.isEmpty || id.hasPrefix("mock-") ? DeviceMemberID.current() : id
            }
            let accountName = { appState.currentUser?.name ?? "Member" }
            // Chats belong to the signed-in account, so two phones signed in as different people
            // can talk to each other. Until someone is signed in the chat has no member.
            _chatStore = State(initialValue: ChatStore(
                service: FirestoreChatService(
                    memberID: accountID,
                    memberName: accountName
                )
            ))
            // Finished workouts, joined activities and live sessions belong to the signed-in account,
            // so they follow the member to another phone.
            _workoutStore = State(initialValue: WorkoutStore(service: FirestoreWorkoutService(memberID: accountID)))
            _groupActivityStore = State(initialValue: GroupActivityStore(
                service: FirestoreGroupActivityService(memberID: accountID),
                // The live session shares positions through the database, and uses the phone's GPS.
                liveService: FirestoreLiveSessionService(memberID: accountID),
                positionSource: GPSPositionSource()
            ))
            // Friends are pairs of accounts. The feed and the challenges ask who the member's friends are.
            let friendService = FirestoreFriendService(memberID: accountID, memberName: accountName)
            makeFriendStore = { FriendStore(service: friendService) }
            // The feed and the groups are shared by everyone. Posts, likes, joined groups and challenges
            // belong to the signed-in account, so two people using one phone stay two people.
            makeCommunityStore = {
                CommunityStore(service: FirestoreCommunityService(
                    memberID: accountID, memberName: accountName,
                    friendIDs: { Set(try await friendService.friends().map(\.id)) }
                ))
            }
            makeChallengeStore = {
                ChallengeStore(service: FirestoreChallengeService(
                    memberID: accountID, memberName: accountName, friends: { try await friendService.friends() }
                ))
            }
            makeAccountSettingsStore = {
                AccountSettingsStore(service: FirebaseAccountSettingsService())
            }
            // The expert a coach or advisor account is: itself, or the sample one with the role picker.
            let expertID: () -> Expert.ID? = { ExpertStore.expertID(for: appState.currentUser) }
            // Bookings are in Firestore, so a member's request reaches the expert's phone and the answer
            // comes back, each with a notification (Feature 14).
            _expertStore = State(initialValue: ExpertStore(
                service: FirestoreExpertService(accountID: accountID, accountName: accountName, expertID: expertID),
                reminders: LocalSessionReminders()
            ))
            // The bell reads the account's inbox, the expert's inbox for a coach or advisor, and the
            // admins' inbox for an admin. New notifications show as banners (see NotificationInbox.swift).
            UNUserNotificationCenter.current().delegate = NotificationBannerDelegate.shared
            let inboxIDs = {
                var inboxes = [accountID()]
                // A real expert's inbox is the account's own, which is already in the list.
                if let expert = expertID(), !inboxes.contains(expert) { inboxes.append(expert) }
                if appState.currentUser?.role == .admin { inboxes.append(NotificationRecipient.admins.inboxID) }
                return inboxes
            }
            makeNotificationStore = {
                NotificationStore(service: FirestoreNotificationService(inboxIDs: inboxIDs), banners: LocalNotificationBanners())
            }
            // The same inboxes reach the phone as push notifications when the app is closed.
            PushNotifications.shared.inboxIDs = inboxIDs
            // Quick Log entries and the Wellness Score belong to the signed-in account.
            makeWellnessStore = { WellnessStore(service: FirestoreWellnessService(memberID: accountID)) }
            // Haraka AI: Gemini, the on-device model or the offline coach, saved on this phone.
            let ai = HarakaAI()
            _aiStore = State(initialValue: HarakaAIStore(
                service: ai, engine: ai.engine, storage: DefaultsSnapshotService(), reminder: LocalCheckInReminder()
            ))
            // Habits, weigh-ins, the buddy and badges belong to the signed-in account.
            makeHabitStore = {
                HabitStore(service: FirestoreHabitService(memberID: accountID), reminders: LocalHabitReminders())
            }
            makeAchievementStore = {
                AchievementStore(service: FirestoreAchievementService(memberID: accountID))
            }
            // The diary belongs to the signed-in member. Their advisor reads it from the same place.
            nutritionService = FirestoreNutritionService(memberID: accountID)
            advisorService = FirestoreAdvisorService(userID: accountID, userName: accountName)
            // A workout a member sends reaches their coach, and the coach's feedback comes back (Feature 13).
            coachService = FirestoreCoachService(
                accountID: accountID,
                accountName: accountName,
                coachID: { appState.currentUser?.role == .coach ? expertID() : nil }
            )
            // Reports members send, and suspensions and bans, are in Firestore.
            _adminStore = State(initialValue: AdminStore(service: FirebaseAdminService()))
        }
        _coachStore = State(initialValue: CoachStore(service: coachService))
        _communityStore = State(initialValue: makeCommunityStore())
        _challengeStore = State(initialValue: makeChallengeStore())
        _friendStore = State(initialValue: makeFriendStore())
        _accountSettingsStore = State(initialValue: makeAccountSettingsStore())
        _notificationStore = State(initialValue: makeNotificationStore())
        _wellnessStore = State(initialValue: makeWellnessStore())
        _habitStore = State(initialValue: makeHabitStore())
        _achievementStore = State(initialValue: makeAchievementStore())
        _nutritionStore = State(initialValue: NutritionStore(service: nutritionService))
        _memberAdvisorStore = State(initialValue: MemberAdvisorStore(service: advisorService))
        _advisorHubStore = State(initialValue: AdvisorHubStore(service: advisorService, nutrition: nutritionService))
    }

    /// Signed out: the next account must not see the last one's personal data.
    ///
    /// Bookings and admin data stay on purpose. A member's booking has to be there when the
    /// expert signs in on the same phone, and until those features use the database it is only in memory.
    /// Coach data stays in sample-data runs for the same reason; real accounts load their own.
    private func clearPersonalData() {
        workoutStore.reset()
        groupActivityStore.reset()
        // New stores instead of a reset: their sample services keep what was saved, too.
        communityStore = makeCommunityStore()
        challengeStore = makeChallengeStore()
        friendStore = makeFriendStore()
        wellnessStore = makeWellnessStore()
        aiStore.close()
        Task { [habitStore] in await habitStore.cancelReminders() }
        habitStore = makeHabitStore()
        achievementStore = makeAchievementStore()
        accountSettingsStore = makeAccountSettingsStore()
        notificationStore = makeNotificationStore()
        expertStore.signedOut()
        nutritionStore = NutritionStore(service: nutritionService)
        memberAdvisorStore = MemberAdvisorStore(service: advisorService)
        advisorHubStore = AdvisorHubStore(service: advisorService, nutrition: nutritionService)
        if !FirebaseSetup.usesSampleData { coachStore = CoachStore(service: coachService) }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .environment(workoutStore)
                .environment(groupActivityStore)
                .environment(friendStore)
                .environment(challengeStore)
                .environment(communityStore)
                .environment(chatStore)
                .environment(coachStore)
                .environment(expertStore)
                .environment(adminStore)
                .environment(accountSettingsStore)
                .environment(notificationStore)
                .environment(wellnessStore)
                .environment(aiStore)
                .environment(habitStore)
                .environment(achievementStore)
                .environment(nutritionStore)
                .environment(memberAdvisorStore)
                .environment(advisorHubStore)
                .onChange(of: appState.currentUser?.id) { _, id in
                    if let id { aiStore.open(memberID: id) } else { clearPersonalData() }
                }
                // Bookings and the inbox follow the database while a real account is signed in, so a
                // booking request, the expert's answer or a new report arrives without reopening a screen.
                .task(id: appState.currentUser?.id) { await expertStore.listen() }
                .task(id: appState.currentUser?.id) { await notificationStore.listen() }
                .task(id: appState.currentUser?.id) {
                    // Real accounts only: sample-data runs (UI tests) never register for push.
                    guard !FirebaseSetup.usesSampleData else { return }
                    if appState.currentUser == nil {
                        await PushNotifications.shared.signedOut()
                    } else {
                        PushNotifications.shared.start()
                        await PushNotifications.shared.saveToken()
                    }
                }
                // Accepting an AI plan changes the nutrition targets of the Wellness Score.
                .onChange(of: aiStore.targets) { _, targets in
                    wellnessStore.use(targets)
                }
        }
    }
}
