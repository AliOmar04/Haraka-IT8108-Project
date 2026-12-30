import XCTest

/// Walks through the app with the sample data and takes a picture of each screen. Temporary: not for develop.
/// A missing button is reported and skipped, so one problem doesn't stop the recording.
@MainActor
class TourCase: XCTestCase {
    var app: XCUIApplication!

    func start(_ role: String? = nil, extra: [String] = []) {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-sampleData"] + extra
        app.launch()
        if let role {
            let button = find("devLauncher.\(role)")
            _ = button.waitForExistence(timeout: 30)
            button.tap()
        }
    }

    func find(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 1.5)
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
        Thread.sleep(forTimeInterval: 0.5)
    }

    /// The screen, then what is further down.
    func page(_ name: String, more: Int = 0) {
        shot(name)
        for part in 0..<more {
            app.swipeUp(velocity: .slow)
            shot("\(name) (scrolled \(part + 1))")
        }
    }

    @discardableResult
    func tap(_ target: XCUIElement, _ label: String, wait: TimeInterval = 6) -> Bool {
        guard target.waitForExistence(timeout: wait) else { print("MISS \(label)"); return false }
        let screen = app.windows.firstMatch.frame
        var tries = 0
        while tries < 8, !(target.isHittable && target.frame.midY < screen.maxY - 110), !label.hasPrefix("tab.") {
            let before = target.frame.midY
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)))
            tries += 1
            if target.isHittable, abs(target.frame.midY - before) < 2 { break }
        }
        guard target.isHittable else { print("MISS (hidden) \(label)"); return false }
        target.tap()
        return true
    }

    @discardableResult
    func go(_ id: String, wait: TimeInterval = 6) -> Bool { tap(find(id), id, wait: wait) }

    @discardableResult
    func button(_ title: String) -> Bool { tap(app.buttons[title].firstMatch, title) }

    func first(_ prefix: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
    }

    func type(_ text: String, into id: String) {
        if go(id) { find(id).typeText(text) }
    }

    func back() {
        let button = app.navigationBars.buttons.element(boundBy: 0)
        if button.waitForExistence(timeout: 3), button.isHittable { button.tap() } else { print("MISS back") }
        Thread.sleep(forTimeInterval: 0.6)
    }

    func allowLocation() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons["Allow While Using App"]
        if allow.waitForExistence(timeout: 4) { allow.tap() }
    }
}

final class TourA: TourCase {
    func test01SignUp() {
        start(extra: ["-signInFlow"])
        _ = find("signIn.email").waitForExistence(timeout: 30)
        shot("Sign In")
        go("signIn.createAccount")
        shot("Create Account")
        type("Fatima K.", into: "createAccount.name")
        type("fatima@example.com", into: "createAccount.email")
        type("Runner2026", into: "createAccount.password")
        shot("Create Account filled in")
        go("createAccount.continue")
        go("health.goal.sleepBetter")
        page("Goals and health profile", more: 1)
        go("health.continue")
        shot("Quick Tour 1")
        go("tour.next"); shot("Quick Tour 2")
        go("tour.next"); shot("Quick Tour 3")
        go("tour.done"); shot("First time on Home")
    }

    func test02Home() {
        start("member")
        page("Home", more: 2)
        go("tab.member.home")
        app.swipeDown(); app.swipeDown()
        go("home.wellnessScore")
        page("Wellness Score", more: 2)
        back()
        app.swipeDown()
        go("home.notifications")
        shot("Notifications")
        back()
        go("home.habits")
        page("Habits and mood", more: 2)
        go("habits.add")
        page("New Goal", more: 1)
        go("newGoal.cancel")
        go("habits.history")
        page("Mood and weight history", more: 1)
    }

    func test03QuickLog() {
        start("member")
        go("quickLog.button")
        shot("Quick Log")
        go("quickLog.tile.water"); shot("Quick Log water saved")
        go("quickLog.tile.mood"); shot("Quick Log mood")
        app.buttons["Great"].firstMatch.exists ? app.buttons["Great"].firstMatch.tap() : app.swipeDown()
        go("quickLog.tile.meal"); shot("Quick Log Meal Scan")
        app.navigationBars["Log Meal"].buttons["Cancel"].tap()
    }

    func test04AI() {
        start("member")
        go("home.askAI")
        shot("AI Coach")
        type("How did I sleep last night?", into: "ai.input")
        go("ai.send")
        Thread.sleep(forTimeInterval: 4)
        shot("AI Coach answer")
        go("ai.settings"); page("AI Coach Settings", more: 1); back()
        go("ai.weeklyPlan")
        _ = find("plan.day.1").waitForExistence(timeout: 20)
        page("AI Weekly Plan", more: 3)
        if go("plan.accept") { shot("AI Weekly Plan accepted") }
    }

    func test05Profile() {
        start("member")
        go("tab.member.profile")
        page("Profile", more: 1)
        go("profile.achievements")
        page("Achievements", more: 1)
        app.swipeDown(); app.swipeDown()
        button("Milestones"); shot("Milestones")
        button("Records"); shot("Personal records")
        back()
        go("profile.accountSettings")
        shot("Account Settings")
        go("settings.editProfile"); page("Edit Profile", more: 1); back()
        go("settings.privacy"); shot("Privacy"); back()
        go("settings.password"); shot("Change Password"); back()
        go("settings.deleteAccount"); shot("Delete Account")
    }
}

final class TourB: TourCase {
    func test01Train() {
        start("member")
        go("tab.member.train")
        page("Train", more: 2)
        app.swipeDown(); app.swipeDown(); app.swipeDown()
        go("train.program.start")
        shot("Active Workout")
        go("workout.set.0.check"); shot("Rest timer")
        go("workout.end"); shot("End workout")
        button("End and Review")
        page("Workout Summary", more: 1)
        go("summary.save")
        button("History"); shot("Workout History")
    }

    func test02GroupActivity() {
        start("member")
        go("tab.member.train")
        go("train.groupActivities")
        allowLocation()
        shot("Group activities map")
        go("activity.pin.sunset-walk-bahrain-bay"); shot("Activity preview")
        go("activity.preview"); page("Activity Details", more: 1)
        go("activity.joinActivity"); shot("Joined activity")
        go("activity.liveSession")
        Thread.sleep(forTimeInterval: 3)
        shot("Live Group Session")
        go("live.chat")
        type("On my way", into: "live.chat.field")
        go("live.chat.send"); shot("Live session messages")
        button("Done")
        go("live.sos"); shot("SOS question")
        button("Send SOS"); shot("SOS sent")
        button("OK")
        Thread.sleep(forTimeInterval: 3)
        shot("Live session after a while")
        go("live.end"); button("End Session"); shot("Session Summary")
    }

    func test03Experts() {
        start("member")
        go("tab.member.train")
        go("train.findExpert")
        page("Find an Expert", more: 1)
        app.swipeDown(); app.swipeDown()
        go("findExpert.row.expert-lina"); page("Expert Profile", more: 2)
        app.swipeDown(); app.swipeDown(); app.swipeDown()
        go("expert.book"); go("book.day.1"); go("book.slot.15"); page("Book Session", more: 1)
        go("book.confirm")
        Thread.sleep(forTimeInterval: 3)
        shot("Session booked")
        back(); back()
        go("train.coachFeedback"); shot("Coach Feedback for the member")
    }

    func test04Nutrition() {
        start("member")
        go("tab.member.nutrition")
        page("Nutrition Diary", more: 2)
        app.swipeDown(); app.swipeDown(); app.swipeDown()
        go("nutrition.search")
        type("Machboos", into: "nutrition.foodSearch"); shot("Food search")
        go("nutrition.food.machboos"); shot("Food chosen")
        go("nutrition.log"); shot("Food logged")
        go("nutrition.editTargets"); page("Nutrition targets", more: 1)
        if app.buttons["Cancel"].firstMatch.exists { button("Cancel") } else { back() }
        go("nutrition.advisorUpdates"); page("Advisor Updates", more: 1)
    }

    func test05Community() {
        start("member")
        go("tab.member.community")
        page("Community Feed", more: 2)
        app.swipeDown(); app.swipeDown(); app.swipeDown()
        go("feed.newPost"); shot("New Post"); go("composer.cancel")
        button("Challenges"); page("Challenges", more: 1)
        app.swipeDown()
        go("challenge.card.weekly-steps-battle")
        Thread.sleep(forTimeInterval: 4)
        page("Challenge Leaderboard", more: 1)
        back()
        go("challenges.create"); page("New Challenge", more: 1); go("create.cancel")
        button("Groups"); shot("Community Groups")
        go("group.row.morning-runners"); page("Group Page", more: 1)
        app.swipeDown()
        button("Events"); shot("Group Events")
    }

    func test06Chat() {
        start("member")
        go("tab.member.community")
        go("community.messages"); shot("Messages")
        go("messages.row.challenge_weekly-steps-battle"); shot("Group Chat")
        type("Hello team", into: "chat.input")
        go("chat.send"); shot("Group Chat message sent")
        go("chat.attach"); shot("Attach menu")
        go("chat.attach.poll"); shot("New Poll"); go("poll.cancel")
        back()
        go("messages.newChat"); shot("New Chat")
    }
}

final class TourC: TourCase {
    func test01Coach() {
        start("coach")
        page("Coach Dashboard", more: 2)
        app.swipeDown(); app.swipeDown(); app.swipeDown()
        go("coach.attention.client-fatima"); page("Client Workout Review", more: 2)
        back()
        go("tab.coach.programs"); shot("Coach Programs")
        go("programs.4-Week Beginner Strength"); page("Program Builder", more: 1)
        if find("builder.cancel").exists { go("builder.cancel") } else { back() }
        go("tab.coach.messages"); shot("Coach Messages")
        go("tab.coach.schedule"); page("Coach Schedule", more: 2)
        go("tab.coach.profile"); page("Coach Profile", more: 1)
    }

    func test02Advisor() {
        start("advisor")
        shot("Advisor Clients")
        let client = app.staticTexts["Naser"].firstMatch
        if tap(client, "Naser") { page("Client diary for the advisor", more: 2); back() }
        go("tab.advisor.mealPlans"); shot("Meal Plans")
        go("New Meal Plan"); page("Meal Plan Builder", more: 2)
        if app.buttons["Cancel"].firstMatch.exists { button("Cancel") } else { back() }
        go("tab.advisor.schedule"); page("Advisor Schedule", more: 1)
        go("tab.advisor.profile"); shot("Advisor Profile")
    }

    func test03Admin() {
        start("admin")
        page("Admin Overview", more: 2)
        app.swipeDown(); app.swipeDown(); app.swipeDown()
        go("admin.action.groups"); shot("Flagged groups"); back()
        go("admin.gymHours"); shot("Gym hours"); back()
        go("tab.admin.reports"); shot("Reports")
        go("reports.row.2041"); page("Review Report", more: 1)
        go("report.sanction"); shot("Suspend or ban"); go("sanction.cancel")
        back()
        go("tab.admin.verify"); shot("Expert applications")
        go("verify.row.application-reem"); page("Expert Verification", more: 1)
        for check in ["certificateValid", "nameMatchesID", "profileAppropriate"] {
            let toggle = app.switches["verify.check.\(check)"].firstMatch
            if toggle.exists { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap() }
        }
        shot("Checklist complete")
        go("verify.approve")
        Thread.sleep(forTimeInterval: 2)
        shot("After approving")
        go("tab.admin.users"); shot("Suspended and banned users")
        go("tab.admin.settings"); shot("Admin Settings")
    }
}
