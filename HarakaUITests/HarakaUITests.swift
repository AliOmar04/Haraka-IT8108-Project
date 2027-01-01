import XCTest

/// Smoke tests for the foundation: role picker → role tab bars → independent stacks →
/// Quick Log sheet → Switch role. Uses the stable accessibility identifiers set in the app.
final class HarakaUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        // Use the in-memory sample data, so the tests don't depend on the internet or the database.
        app.launchArguments += ["-sampleData"]
        app.launch()
    }

    // MARK: - Member

    /// The Quick Log `+` is on Home's main screen only: not on the other tabs, and not on a screen
    /// opened from Home. Every tab still opens.
    @MainActor
    func testQuickLogButtonShowsOnHomeOnly() throws {
        signIn(as: "member")

        // On Home it opens Quick Log over Home, and Home stays selected.
        let home = element("tab.member.home")
        element("quickLog.button").tap()
        let cancel = element("quickLog.cancel")
        cancel.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 5), "Quick Log should close")
        XCTAssertTrue(home.isSelected, "Home should still be selected after Quick Log")

        let quickLog = app.buttons["quickLog.button"]
        for tab in ["train", "nutrition", "community", "profile"] {
            let tabButton = element("tab.member.\(tab)")
            tabButton.tap()
            XCTAssertTrue(tabButton.isSelected, "\(tab) should be selected")
            XCTAssertTrue(quickLog.waitForNonExistence(timeout: 5), "No Quick Log button on \(tab)")
        }

        // Back on Home it returns, and a screen opened from Home hides it again.
        home.tap()
        XCTAssertTrue(quickLog.waitForExistence(timeout: 5), "Quick Log button is back on Home")
        element("home.wellnessScore").tap()
        XCTAssertTrue(element("wellness.range").exists)
        XCTAssertTrue(quickLog.waitForNonExistence(timeout: 5), "No Quick Log button on Wellness Score")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(quickLog.waitForExistence(timeout: 5), "Quick Log button is back after going back")
    }

    @MainActor
    func testQuickLogClosesWithSwipeDown() throws {
        signIn(as: "member")

        element("quickLog.button").tap()
        let body = element("quickLog.tile.water")

        // Drag the sheet down by its title bar, like a person swiping it away.
        let titleBar = app.navigationBars["Quick Log"]
        XCTAssertTrue(titleBar.exists)
        let start = titleBar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98))
        start.press(forDuration: 0.05, thenDragTo: end)

        XCTAssertTrue(body.waitForNonExistence(timeout: 5))
        XCTAssertTrue(element("tab.member.home").isSelected)
    }

    @MainActor
    func testTabsKeepIndependentNavigationStacks() throws {
        signIn(as: "member")

        // Push Wellness Score in Home, switch to Train and back: Wellness Score is still shown.
        element("home.wellnessScore").tap()
        XCTAssertTrue(element("wellness.range").exists)

        element("tab.member.train").tap()
        XCTAssertTrue(element("train.segment").waitForExistence(timeout: 5), "Train shows its own root")

        element("tab.member.home").tap()
        XCTAssertTrue(element("wellness.range").waitForExistence(timeout: 5), "Home kept Wellness Score pushed")
    }

    // MARK: - Habits, goals and achievements

    /// Water logged on Habits reaches the target, which unlocks the Hydrated badge; it is shared and
    /// then shown as earned on Achievements.
    @MainActor
    func testReachingTheWaterGoalUnlocksABadge() throws {
        signIn(as: "member")
        element("home.habits").tap()
        XCTAssertTrue(element("habits.streak").waitForExistence(timeout: 5))

        let addWater = element("habits.log.water")
        for glass in 6...8 {
            XCTAssertTrue(addWater.waitForExistence(timeout: 5))
            addWater.tap()
            if glass < 8 {
                let row = element("habits.row.water")
                expectation(for: NSPredicate(format: "label CONTAINS %@", "\(glass) of 8"), evaluatedWith: row)
                waitForExpectations(timeout: 5)
            }
        }

        XCTAssertTrue(element("badgeUnlocked.heading").waitForExistence(timeout: 5))
        XCTAssertEqual(element("badgeUnlocked.badge").label, "Hydrated")
        element("badgeUnlocked.share").tap()
        XCTAssertTrue(app.staticTexts["Shared"].waitForExistence(timeout: 5))
        element("badgeUnlocked.done").tap()
        XCTAssertTrue(isGone("badgeUnlocked.heading"))
        XCTAssertTrue(element("habits.done.water").exists)

        element("tab.member.profile").tap()
        element("profile.achievements").tap()
        let badge = element("achievements.badge.hydrated")
        XCTAssertTrue(badge.waitForExistence(timeout: 5))
        XCTAssertEqual(badge.value as? String, "Earned")
    }

    /// A goal that has a day off today is listed on its own, so it can be opened and deleted.
    @MainActor
    func testAGoalNotDueTodayCanStillBeOpened() throws {
        signIn(as: "member")
        element("home.habits").tap()
        element("habits.add").tap()
        element("newGoal.type.custom").tap()
        element("newGoal.name").tap()
        element("newGoal.name").typeText("Read a book\n")
        app.segmentedControls.buttons["Custom"].tap()
        element("newGoal.day.\(Calendar.current.component(.weekday, from: .now))").tap()
        element("newGoal.save").tap()

        let row = element("habits.notDue.custom")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["habits.row.custom"].exists)
        scroll(to: row)
        row.tap()

        let delete = element("habit.delete")
        scroll(to: delete)
        delete.tap()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(isGone("habits.notDue.custom"))
    }

    @MainActor
    func testAddingEditingPausingAndDeletingAGoal() throws {
        signIn(as: "member")
        element("home.habits").tap()
        element("habits.add").tap()

        // A second water goal is refused with a reason.
        element("newGoal.save").tap()
        XCTAssertTrue(element("newGoal.error").waitForExistence(timeout: 5))

        element("newGoal.type.custom").tap()
        element("newGoal.name").tap()
        element("newGoal.name").typeText("Read a book\n")
        element("newGoal.more").tap()
        XCTAssertEqual(element("newGoal.target").label, "2 times")
        element("newGoal.save").tap()

        let row = element("habits.row.custom")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Read a book"))
        row.tap()

        element("habit.edit").tap()
        element("newGoal.less").tap()
        element("newGoal.save").tap()
        XCTAssertTrue(isGone("newGoal.save"))

        let pause = element("habit.pause")
        scroll(to: pause)
        pause.tap()
        XCTAssertTrue(app.buttons["Start Again"].waitForExistence(timeout: 5))
        app.buttons["Start Again"].tap()
        XCTAssertTrue(app.buttons["Pause Goal"].waitForExistence(timeout: 5))

        let delete = element("habit.delete")
        scroll(to: delete)
        delete.tap()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(element("habits.streak").waitForExistence(timeout: 5))
        XCTAssertTrue(isGone("habits.row.custom"))
    }

    @MainActor
    func testMoodCheckInUndoNudgeAndWeightLog() throws {
        signIn(as: "member")
        element("home.habits").tap()

        let great = element("habits.mood.5")
        scroll(to: great)
        great.tap()
        XCTAssertTrue(element("habits.undo").waitForExistence(timeout: 5))
        XCTAssertTrue(great.isSelected)
        element("habits.undo").tap()
        XCTAssertTrue(isGone("habits.undo"))
        XCTAssertFalse(great.isSelected)

        let nudge = element("habits.nudge")
        scroll(to: nudge)
        nudge.tap()
        XCTAssertTrue(app.buttons["Sent"].waitForExistence(timeout: 5))

        element("habits.history").tap()
        let log = element("wellbeing.logWeight")
        scroll(to: log)
        log.tap()
        let field = element("weight.field")
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("9")
        element("weight.save").tap()
        XCTAssertTrue(element("weight.error").waitForExistence(timeout: 5))
        field.typeText("0")
        element("weight.save").tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        XCTAssertTrue(element("wellbeing.weightSummary").label.contains("90"))
    }

    @MainActor
    func testAchievementsSections() throws {
        signIn(as: "member")
        element("tab.member.profile").tap()
        XCTAssertTrue(element("profile.level").waitForExistence(timeout: 5))
        element("profile.achievements").tap()
        XCTAssertTrue(element("achievements.next").waitForExistence(timeout: 5))

        element("achievements.badge.zenMonth").tap()
        XCTAssertTrue(element("badge.requirement").waitForExistence(timeout: 5))
        element("badge.done").tap()
        XCTAssertTrue(isGone("badge.requirement"))

        app.buttons["Milestones"].tap()
        XCTAssertTrue(element("achievements.milestone.habits").waitForExistence(timeout: 5))
        app.buttons["Records"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH 'achievements.record.'")
        ).firstMatch.waitForExistence(timeout: 5))
    }

    /// `element(_:)` fails when nothing is there, so something that should have closed is checked here.
    @MainActor
    private func isGone(_ identifier: String) -> Bool {
        app.descendants(matching: .any)[identifier].firstMatch.waitForNonExistence(timeout: 5)
    }

    // MARK: - Sign in and onboarding (Feature 1)

    /// Sign In with the in-memory sample account opens the member's Home.
    @MainActor
    func testSignInWithEmail() throws {
        launchSignInFlow()

        type("naser@example.com", into: "signIn.email")
        type("Haraka123", into: "signIn.password")
        element("signIn.submit").tap()

        XCTAssertTrue(element("home.wellnessScore").exists, "Signed in to Home")
    }

    /// A wrong password shows an inline error and stays on Sign In.
    @MainActor
    func testWrongPasswordShowsAnError() throws {
        launchSignInFlow()

        type("naser@example.com", into: "signIn.email")
        type("not-my-password", into: "signIn.password")
        element("signIn.submit").tap()

        XCTAssertTrue(element("signIn.error").exists)
        XCTAssertTrue(element("signIn.submit").exists, "Still on Sign In")
    }

    /// Create Account → Goals → Quick Tour → Home, for a new member.
    @MainActor
    func testCreateAMemberAccountAndFinishOnboarding() throws {
        launchSignInFlow()
        element("signIn.createAccount").tap()

        type("Fatima K.", into: "createAccount.name")
        type("fatima@example.com", into: "createAccount.email")
        type("Runner2026", into: "createAccount.password")
        element("createAccount.gender.female").tap()
        element("createAccount.continue").tap()

        element("health.goal.sleepBetter").tap()
        XCTAssertTrue(element("health.goal.sleepBetter").isSelected)
        element("health.continue").tap()

        element("tour.next").tap()
        element("tour.next").tap()
        element("tour.done").tap()

        XCTAssertTrue(element("home.wellnessScore").exists, "Onboarding ends on Home")
    }

    /// An email that is already registered shows the error and a way back to Sign In.
    @MainActor
    func testRegisteredEmailCannotSignUpAgain() throws {
        launchSignInFlow()
        element("signIn.createAccount").tap()

        type("Naser", into: "createAccount.name")
        type("naser@example.com", into: "createAccount.email")
        type("Haraka2026", into: "createAccount.password")
        element("createAccount.gender.male").tap()
        element("createAccount.continue").tap()

        element("createAccount.signInInstead").tap()
        XCTAssertTrue(element("signIn.submit").exists, "Back on Sign In")
    }

    /// Coaches skip the member onboarding and land in the coach workspace.
    @MainActor
    func testCoachSignUpOpensTheCoachWorkspace() throws {
        launchSignInFlow()
        element("signIn.createAccount").tap()

        type("Reem A.", into: "createAccount.name")
        type("reem@example.com", into: "createAccount.email")
        type("Coaching2026", into: "createAccount.password")
        element("createAccount.gender.female").tap()
        element("createAccount.role.coach").tap()
        element("createAccount.continue").tap()

        XCTAssertTrue(element("tab.coach.clients").exists, "Coach tab bar")
    }

    /// Relaunches on the real Sign In, still with the in-memory sample accounts.
    @MainActor
    private func launchSignInFlow() {
        app.terminate()
        app.launchArguments = ["-sampleData", "-signInFlow"]
        app.launch()
    }

    /// Taps a text field and types into it.
    @MainActor
    private func type(_ text: String, into identifier: String) {
        let field = element(identifier)
        field.tap()
        field.typeText(text)
    }

    // MARK: - Haraka AI (Feature 2)

    /// Accepting the AI Weekly Plan puts today's part of it on Home.
    @MainActor
    func testAcceptTheWeeklyPlanShowsItOnHome() throws {
        signIn(as: "member")
        scrolledTo("home.askAI").tap()
        element("ai.weeklyPlan").tap()

        XCTAssertTrue(element("plan.day.7").exists, "The plan has seven days")
        XCTAssertTrue(
            app.descendants(matching: .any)["tab.member.home"].waitForNonExistence(timeout: 5),
            "The tab bar must not cover the plan's buttons"
        )
        element("plan.day.2").tap()
        element("plan.accept").tap()
        XCTAssertTrue(element("plan.accepted").exists)

        // Back to the chat, then Home.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(element("ai.input").exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(scrolledTo("aiPlan.today").exists)
    }

    /// Meals switched off in AI Coach Settings: the coach no longer answers from them.
    @MainActor
    func testTurnedOffDataIsNotUsedInTheChat() throws {
        signIn(as: "member")
        scrolledTo("home.askAI").tap()
        element("ai.settings").tap()
        // Every switch starts on, so this turns Meals off.
        turnOn("aiSettings.data.meals")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let field = element("ai.input")
        field.tap()
        field.typeText("How much water is left?")
        element("ai.send").tap()
        let answer = element("ai.message.1")
        XCTAssertTrue(answer.label.contains("turned off"), "The answer says \(answer.label)")
    }

    /// The element, scrolled up until it can be tapped (Home is longer than the screen).
    @MainActor
    private func scrolledTo(_ identifier: String) -> XCUIElement {
        let target = element(identifier)
        for _ in 0..<4 where !target.isHittable { app.swipeUp() }
        return target
    }

    // MARK: - Home, Wellness Score & Quick Log (Feature 3)

    /// Quick Log → Meal opens Meal Scan (Feature 7), and Cancel goes back to Quick Log.
    @MainActor
    func testQuickLogMealOpensMealScan() throws {
        signIn(as: "member")
        element("quickLog.button").tap()
        element("quickLog.tile.meal").tap()

        let slot = element("nutrition.slot")
        app.navigationBars["Log Meal"].buttons["Cancel"].tap()
        XCTAssertTrue(slot.waitForNonExistence(timeout: 5), "Cancel closes Meal Scan")
        XCTAssertTrue(element("quickLog.tile.meal").isHittable)
    }

    /// The bell on Home opens the notifications list.
    @MainActor
    func testHomeBellOpensNotifications() throws {
        signIn(as: "member")
        element("home.notifications").tap()
        XCTAssertTrue(element("notifications.markAll").exists)
    }

    /// Quick Log → Water: a toast confirms the glass, and Undo takes it back.
    @MainActor
    func testQuickLogWaterAndUndo() throws {
        signIn(as: "member")

        element("quickLog.button").tap()
        element("quickLog.tile.water").tap()

        let toast = element("quickLog.toast")
        XCTAssertTrue(toast.label.contains("6 of 8"), "Toast says \(toast.label)")

        element("quickLog.undo").tap()
        XCTAssertTrue(toast.waitForNonExistence(timeout: 5), "Undo hides the toast")

        // Logging a sentence works too.
        let field = element("quickLog.say")
        field.tap()
        field.typeText("slept 8 hours\n")
        XCTAssertTrue(element("quickLog.toast").label.contains("8h"), "Sleep was logged")
    }

    /// Sign out asks first, and Cancel keeps the person signed in.
    @MainActor
    func testSignOutAsksForConfirmation() throws {
        signIn(as: "member")
        element("tab.member.profile").tap()

        element("devLauncher.switchRole").tap()
        XCTAssertTrue(element("signOut.confirm").exists, "Sign out asks first")
        // The dialog opens beside the button; tapping outside it cancels, as anywhere in iOS.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
        XCTAssertTrue(app.descendants(matching: .any)["signOut.confirm"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(element("tab.member.profile").exists, "Cancelling keeps the member signed in")

        signOut()
        XCTAssertTrue(app.descendants(matching: .any)["tab.member.profile"].waitForNonExistence(timeout: 5), "Confirming signs out")
    }

    /// What one person logged is gone after signing out, so the next person starts clean.
    @MainActor
    func testSigningOutClearsWhatTheLastPersonLogged() throws {
        signIn(as: "member")
        element("quickLog.button").tap()
        element("quickLog.tile.water").tap()
        XCTAssertTrue(element("quickLog.toast").label.contains("6 of 8"))
        element("quickLog.cancel").tap()

        element("tab.member.profile").tap()
        signOut()
        signIn(as: "member")

        element("quickLog.button").tap()
        element("quickLog.tile.water").tap()
        let toast = element("quickLog.toast")
        XCTAssertTrue(toast.label.contains("6 of 8"), "The count starts again, but the toast says \(toast.label)")
    }

    /// Quick Log → Sleep: the wheel moves with a swipe, goes from 0 to 24 hours and logs what it shows.
    @MainActor
    func testQuickLogSleepWheel() throws {
        signIn(as: "member")
        element("quickLog.button").tap()

        element("quickLog.tile.sleep").tap()
        let wheel = app.pickerWheels.firstMatch
        XCTAssertTrue(wheel.waitForExistence(timeout: 5))
        XCTAssertEqual(wheel.value as? String, "6.5 hours", "Opens on the sample 6h 40m, to the closest half hour")

        wheel.swipeUp()
        XCTAssertNotEqual(wheel.value as? String, "6.5 hours", "A swipe moves the wheel")
        XCTAssertTrue(element("sleep.save").isHittable, "The swipe moved the wheel, not the sheet")

        wheel.adjust(toPickerWheelValue: "24 hours")
        // The wheel has no value while it spins, so wait for it to stop.
        wait(for: [expectation(for: NSPredicate(format: "value == %@", "24 hours"), evaluatedWith: wheel)], timeout: 5)
        wheel.adjust(toPickerWheelValue: "0 hours")
        wait(for: [expectation(for: NSPredicate(format: "value == %@", "0 hours"), evaluatedWith: wheel)], timeout: 5)
        app.navigationBars["Log Sleep"].buttons["Cancel"].tap()
        XCTAssertTrue(wheel.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["quickLog.toast"].exists, "Cancel logs nothing")

        for (choice, logged) in [("3 hours", "3h"), ("8 hours", "8h"), ("10 hours", "10h"), ("12.5 hours", "12h 30m")] {
            element("quickLog.tile.sleep").tap()
            XCTAssertTrue(wheel.waitForExistence(timeout: 5))
            wheel.adjust(toPickerWheelValue: choice)
            element("sleep.save").tap()
            XCTAssertTrue(wheel.waitForNonExistence(timeout: 5))
            let toast = element("quickLog.toast")
            XCTAssertTrue(toast.label.hasSuffix(logged), "Chose \(choice), but the toast says \(toast.label)")
        }

        // The wheel opens on what was saved.
        element("quickLog.tile.sleep").tap()
        XCTAssertTrue(wheel.waitForExistence(timeout: 5))
        XCTAssertEqual(wheel.value as? String, "12.5 hours")
    }

    /// Home's Start opens the Active Workout of today's program workout (Feature 4).
    @MainActor
    func testHomeStartsTodaysWorkout() throws {
        signIn(as: "member")

        element("home.today.start").tap()
        XCTAssertTrue(element("workout.timer").exists)
    }

    /// Wellness Score's Eat row sends the member to the Nutrition tab.
    @MainActor
    func testWellnessScorePillarOpensItsTab() throws {
        signIn(as: "member")

        element("home.wellnessScore").tap()
        element("wellness.range").buttons["Month"].tap()
        XCTAssertTrue(element("wellness.chart").exists)

        element("wellness.pillar.eat").tap()
        XCTAssertTrue(element("tab.member.nutrition").isSelected, "Eat opens the Nutrition tab")
    }

    @MainActor
    func testLogFoodAndUpdateDiaryCalories() {
        signIn(as: "member")
        element("tab.member.nutrition").tap()
        let search = element("nutrition.search")
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        if !search.isHittable { app.swipeUp() }
        search.tap()

        let foodSearch = app.textFields["nutrition.foodSearch"]
        XCTAssertTrue(foodSearch.waitForExistence(timeout: 5))
        foodSearch.tap()
        foodSearch.typeText("Machboos")
        element("nutrition.food.machboos").tap()
        element("nutrition.log").tap()

        let calories = app.staticTexts["nutrition.calories"]
        XCTAssertTrue(calories.waitForExistence(timeout: 5))
        XCTAssertEqual(calories.label, "520")

        // Tap the logged food and make it one and a quarter servings.
        let entry = element("nutrition.entry.machboos")
        scroll(to: entry)
        entry.tap()
        app.steppers["nutrition.edit.servings"].buttons.element(boundBy: 1).tap()
        element("nutrition.edit.save").tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "identifier == 'nutrition.calories' AND label == '650'"))
            .firstMatch.waitForExistence(timeout: 5), "520 × 1.25")
    }

    /// A food logged in the Nutrition Diary (Feature 7) changes the Eat score on Home (Feature 3).
    @MainActor
    func testLoggedFoodCountsInTheEatScore() {
        signIn(as: "member")
        let score = element("home.wellnessScore")
        XCTAssertTrue((score.value as? String ?? "").contains("Eat 78"), "Before the meal: \(score.value ?? "")")

        element("tab.member.nutrition").tap()
        let search = element("nutrition.search")
        if !search.isHittable { app.swipeUp() }
        search.tap()
        let foodSearch = app.textFields["nutrition.foodSearch"]
        XCTAssertTrue(foodSearch.waitForExistence(timeout: 5))
        foodSearch.tap()
        foodSearch.typeText("Machboos")
        element("nutrition.food.machboos").tap()
        element("nutrition.log").tap()
        XCTAssertTrue(app.staticTexts["nutrition.calories"].waitForExistence(timeout: 5))

        element("tab.member.home").tap()
        XCTAssertTrue((score.value as? String ?? "").contains("Eat 80"), "After the meal: \(score.value ?? "")")
    }

    /// Nutrition → Edit Targets → type a new calorie target → the diary counts down from it.
    @MainActor
    func testEditDailyTargets() {
        signIn(as: "member")
        element("tab.member.nutrition").tap()
        element("nutrition.editTargets").tap()

        let calories = element("nutrition.targets.calories")
        // Tap the right-hand end, so the cursor is after the number and delete clears it.
        calories.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        calories.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8) + "300")
        XCTAssertFalse(element("nutrition.targets.save").isEnabled, "300 kcal is too low")
        calories.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8) + "1800")
        element("nutrition.targets.save").tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '1,800 kcal remaining' OR label CONTAINS '1800 kcal remaining'"))
            .firstMatch.waitForExistence(timeout: 5))
    }

    /// Stop sharing with the sample advisor, then choose another one.
    @MainActor
    func testLeaveAndChooseANutritionAdvisor() {
        signIn(as: "member")
        element("tab.member.nutrition").tap()
        let updates = element("nutrition.advisorUpdates")
        scroll(to: updates)
        updates.tap()
        let stop = app.buttons["advisor.stopSharing"]
        scroll(to: stop)
        stop.tap()
        app.buttons["Stop Sharing"].firstMatch.tap()

        let choose = element("nutrition.chooseAdvisor")
        scroll(to: choose)
        choose.tap()
        element("advisor.choose.sample-advisor-yousef").tap()
        app.alerts.buttons["Share"].tap()
        XCTAssertTrue(element("nutrition.advisorUpdates").label.contains("Dr. Yousef N."))
    }

    /// Scrolls down until `element` can be tapped. On an iPhone it must also be clear of the floating tab
    /// bar: a button behind the bar counts as tappable, but the tap opens a tab instead.
    @MainActor
    private func scroll(to element: XCUIElement) {
        let tabBar = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'tab.'")).firstMatch
        let screen = app.windows.firstMatch.frame
        for _ in 0..<6 {
            // Some screens hide the tab bar, and then nothing is behind it.
            let isBarAtBottom = tabBar.exists && tabBar.isHittable && tabBar.frame.midY > screen.midY
            let limit = isBarAtBottom ? tabBar.frame.minY : screen.maxY
            if element.exists, element.isHittable, element.frame.midY < limit { return }
            app.swipeUp()
        }
    }

    // MARK: - Workout tracking (Feature 4)

    /// Train Hub → Start Workout → tick a set → End → Summary → Save → shown first in History.
    @MainActor
    func testStartProgramWorkoutAndSaveItToHistory() throws {
        signIn(as: "member")
        element("tab.member.train").tap()

        element("train.program.start").tap()
        XCTAssertTrue(element("workout.timer").exists)

        element("workout.set.0.check").tap()
        XCTAssertTrue(element("workout.restTimer").exists)

        element("workout.end").tap()
        // The dialog's button appears twice in the accessibility tree, so take the first.
        let endAndReview = app.buttons["End and Review"].firstMatch
        XCTAssertTrue(endAndReview.waitForExistence(timeout: 5))
        endAndReview.tap()

        XCTAssertTrue(app.staticTexts["Workout complete!"].waitForExistence(timeout: 5))
        element("summary.effort.4").tap()
        element("summary.save").tap()

        // Back on the Train Hub, the saved workout is the newest in History.
        let history = app.segmentedControls.buttons["History"]
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        history.tap()
        let newestRow = element("train.history.row")
        XCTAssertTrue(newestRow.label.contains("Upper Body A"), "Newest history row is \(newestRow.label)")
    }

    /// History → a saved workout → change the effort → delete it.
    @MainActor
    func testOpenEditAndDeleteASavedWorkout() throws {
        signIn(as: "member")
        element("tab.member.train").tap()
        app.segmentedControls.buttons["History"].tap()
        let rows = app.buttons.matching(identifier: "train.history.row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        let before = rows.count
        rows.firstMatch.tap()

        element("workoutDetail.edit").tap()
        element("summary.effort.2").tap()
        element("editWorkout.save").tap()
        // One element for VoiceOver: "Effort, 2 of 5".
        let newEffort = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '2 of 5'")).firstMatch
        XCTAssertTrue(newEffort.waitForExistence(timeout: 5), "The new effort is shown")

        element("workoutDetail.delete").tap()
        app.alerts.buttons["Delete"].tap()
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5), "Back on History")
        XCTAssertEqual(rows.count, before - 1)
    }

    /// Quick-start Outdoor Run is a timed session: no set table, Finish goes straight to the Summary.
    @MainActor
    func testQuickStartTimedSessionCanBeFinished() throws {
        signIn(as: "member")
        element("tab.member.train").tap()

        element("train.quickStart.outdoorRun").tap()
        XCTAssertTrue(element("workout.timer").exists)
        XCTAssertFalse(app.buttons["workout.set.0.check"].exists, "A timed session has no sets")

        element("workout.finish").tap()
        XCTAssertTrue(app.staticTexts["Workout complete!"].waitForExistence(timeout: 5))
    }

    /// With no internet the Summary says so, and the member can still leave it.
    @MainActor
    func testSummaryCanBeClosedWhenSavingFails() throws {
        app.terminate()
        app.launchArguments += ["-workoutsOffline"]
        app.launch()
        signIn(as: "member")
        element("tab.member.train").tap()
        element("train.quickStart.yoga").tap()
        element("workout.finish").tap()

        element("summary.save").tap()
        let alert = app.alerts["Couldn't save the workout"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Try Again"].tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "Still no internet")
        alert.buttons["Close Anyway"].tap()
        XCTAssertTrue(isGone("summary.save"))
        XCTAssertTrue(element("train.quickStart.yoga").exists, "Back on Train")
    }

    // MARK: - Group activities (Feature 5)

    /// Train Hub → Group activities map → filter → pin → preview → details → Join.
    @MainActor
    func testFindAndJoinAGroupActivity() throws {
        signIn(as: "member")
        element("tab.member.train").tap()
        element("train.groupActivities").tap()
        allowLocationIfAsked()

        // Filtering by Cycle hides the walks.
        element("activity.filter.cycle").tap()
        XCTAssertTrue(element("activity.pin.seef-morning-ride").exists)
        XCTAssertTrue(
            app.descendants(matching: .any)["activity.pin.sunset-walk-bahrain-bay"].waitForNonExistence(timeout: 5),
            "The Waterfront Walk pin should be hidden by the Cycle filter"
        )

        element("activity.filter.all").tap()
        element("activity.pin.sunset-walk-bahrain-bay").tap()
        element("activity.preview").tap()

        let participants = element("activity.participants")
        XCTAssertTrue(participants.label.contains("12 going"), "Before joining: \(participants.label)")

        element("activity.joinActivity").tap()
        XCTAssertTrue(element("activity.leave").exists, "Joining switches the button to Leave")
        XCTAssertTrue(participants.label.contains("13 going"), "After joining: \(participants.label)")
    }

    /// Join the Waterfront Walk → Join Live Session → pause, chat, SOS → End → Summary → Save.
    @MainActor
    func testJoinAndRunALiveGroupSession() throws {
        signIn(as: "member")
        element("tab.member.train").tap()
        element("train.groupActivities").tap()
        allowLocationIfAsked()
        element("activity.pin.sunset-walk-bahrain-bay").tap()
        element("activity.preview").tap()

        // The live session is only for members who joined.
        XCTAssertFalse(app.descendants(matching: .any)["activity.liveSession"].exists)
        element("activity.joinActivity").tap()
        element("activity.liveSession").tap()

        // Status pill, map, stats, leaderboard and message ticker are all there.
        XCTAssertTrue(element("live.status").label.contains("LIVE"))
        XCTAssertTrue(element("live.map").exists)
        XCTAssertTrue(element("live.distance").exists)
        XCTAssertTrue(element("live.leaderboard").exists)
        XCTAssertTrue(element("live.ticker").label.contains("Great pace"), element("live.ticker").label)

        // Pause stops tracking; Resume starts it again.
        element("live.pause").tap()
        XCTAssertTrue(element("live.status").label.contains("PAUSED"))
        element("live.resume").tap()
        XCTAssertTrue(element("live.status").label.contains("LIVE"))

        // Write to the group; the new message becomes the ticker.
        element("live.chat").tap()
        let field = element("live.chat.field")
        field.tap()
        field.typeText("On my way")
        element("live.chat.send").tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(element("live.ticker").label.contains("On my way"), element("live.ticker").label)

        // SOS asks first, then tells the group.
        element("live.sos").tap()
        app.buttons["Send SOS"].tap()
        XCTAssertTrue(app.alerts["SOS sent"].waitForExistence(timeout: 5))
        app.alerts["SOS sent"].buttons["OK"].tap()
        XCTAssertTrue(element("live.ticker").label.contains("needs help"), element("live.ticker").label)

        // End asks first, then opens the Summary, and Save closes the whole flow.
        element("live.end").tap()
        app.buttons["End Session"].tap()
        XCTAssertTrue(app.staticTexts["Workout complete!"].waitForExistence(timeout: 5))
        element("summary.save").tap()
        XCTAssertTrue(element("activity.leave").exists, "Back on Activity Details")
    }

    /// Location refused and no internet: the screen says so, and a failed SOS never says "sent".
    @MainActor
    func testLiveSessionSaysWhenLocationIsOffAndAnSOSFails() throws {
        app.terminate()
        app.launchArguments += ["-locationOff", "-liveSessionOffline"]
        app.launch()
        signIn(as: "member")
        element("tab.member.train").tap()
        element("train.groupActivities").tap()
        allowLocationIfAsked()
        element("activity.pin.sunset-walk-bahrain-bay").tap()
        element("activity.preview").tap()
        element("activity.joinActivity").tap()
        element("activity.liveSession").tap()

        XCTAssertTrue(element("location.off").exists)
        element("live.sos").tap()
        app.buttons["Send SOS"].tap()
        XCTAssertTrue(app.alerts["SOS not sent"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts["SOS sent"].exists)
        app.alerts["SOS not sent"].buttons["Try Again"].tap()
        XCTAssertTrue(app.alerts["SOS not sent"].waitForExistence(timeout: 5), "A second failure is shown too")
        app.alerts["SOS not sent"].buttons["Cancel"].tap()
        XCTAssertTrue(element("live.offline").exists)
    }

    /// Taps "Allow" on the location permission alert if iOS shows it.
    @MainActor
    private func allowLocationIfAsked() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for title in ["Allow While Using App", "Allow Once"] {
            let button = springboard.buttons[title]
            if button.waitForExistence(timeout: 3) {
                button.tap()
                return
            }
        }
    }

    // MARK: - Friend challenges (Feature 10)

    /// Community → Challenges → Steps Battle → the rank toast appears → send a cheer.
    @MainActor
    func testOpenALeaderboardAndSendACheer() throws {
        signIn(as: "member")
        openChallenges()

        element("challenge.card.weekly-steps-battle").tap()
        XCTAssertTrue(element("leaderboard.row.me").exists)
        // The sample score change arrives a few seconds after opening.
        XCTAssertTrue(app.descendants(matching: .any)["leaderboard.toast"].waitForExistence(timeout: 10))

        // The cheer button is at the end of the content, below the bottom bar until scrolled.
        app.scrollViews.firstMatch.swipeUp()
        element("leaderboard.cheer").tap()
        XCTAssertFalse(element("leaderboard.cheer").isEnabled, "One cheer per visit")
    }

    /// Community → Challenges → + → name and a friend → Create → listed under Active.
    @MainActor
    func testCreateAChallenge() throws {
        signIn(as: "member")
        openChallenges()

        element("challenges.create").tap()
        XCTAssertFalse(element("create.submit").isEnabled, "Needs a name and someone to invite")

        let name = element("create.name")
        name.tap()
        name.typeText("Office Walk\n")
        element("create.friend.khalid").tap()
        element("create.submit").tap()

        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Office Walk'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "The new challenge is listed")
    }

    /// Someone else's challenge → … → Leave Challenge → it leaves the list.
    @MainActor
    func testLeaveAChallenge() throws {
        signIn(as: "member")
        openChallenges()

        element("challenge.card.weekly-steps-battle").tap()
        element("leaderboard.menu").tap()
        element("leaderboard.leave").tap()
        // The menu's item is gone by now, so this is the confirmation's button.
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Leave Challenge' AND identifier != 'leaderboard.leave'")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()

        let card = app.descendants(matching: .any)["challenge.card.weekly-steps-battle"].firstMatch
        XCTAssertTrue(element("challenges.create").waitForExistence(timeout: 5), "Back on the list")
        XCTAssertTrue(card.waitForNonExistence(timeout: 5))
    }

    /// Community → Friends → accept a request → find someone else and add them.
    @MainActor
    func testAcceptARequestAndAddAFriend() throws {
        signIn(as: "member")
        element("tab.member.community").tap()
        element("community.friends").tap()

        element("friends.accept.sample-noor").tap()
        XCTAssertTrue(element("friends.menu.sample-noor").waitForExistence(timeout: 5), "Noor is a friend now")

        let search = element("friends.search")
        search.tap()
        search.typeText("om")
        element("friends.add.sample-omar").tap()
        XCTAssertTrue(element("friends.withdraw.sample-omar").waitForExistence(timeout: 5), "The request is sent")
    }

    /// Friends → the message button on a friend → the chat with them opens and a message is sent.
    @MainActor
    func testMessageAFriendFromTheFriendsList() throws {
        signIn(as: "member")
        element("tab.member.community").tap()
        element("community.friends").tap()

        element("friends.message.khalid").tap()
        element("chat.input").tap()
        element("chat.input").typeText("Walk today?")
        element("chat.send").tap()

        let sent = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Walk today?'")).firstMatch
        XCTAssertTrue(sent.waitForExistence(timeout: 5))
    }

    /// A habit challenge → "I Did It Today" → the button is used up for the day.
    @MainActor
    func testLogAHabitForToday() throws {
        signIn(as: "member")
        openChallenges()

        element("challenge.card.hydration-hero").tap()
        element("leaderboard.log").tap()

        XCTAssertFalse(element("leaderboard.log").isEnabled, "Once per day")
    }

    @MainActor
    private func openChallenges() {
        element("tab.member.community").tap()
        let challenges = app.segmentedControls.buttons["Challenges"]
        XCTAssertTrue(challenges.waitForExistence(timeout: 5))
        challenges.tap()
    }

    // MARK: - Community feed and groups (Feature 11)

    /// Community → Feed shows posts → like a post → the like button is selected.
    @MainActor
    func testLikeAPostInTheFeed() throws {
        signIn(as: "member")
        element("tab.member.community").tap()

        let like = element("post.like.fatima-first-10k")
        XCTAssertFalse(like.isSelected)
        like.tap()
        XCTAssertTrue(element("post.like.fatima-first-10k").isSelected, "The post is liked")
    }

    /// Open a post's comments → write one → it is listed.
    @MainActor
    func testCommentOnAPost() throws {
        signIn(as: "member")
        element("tab.member.community").tap()

        element("post.comment.fatima-first-10k").tap()
        let field = element("comments.field")
        field.tap()
        field.typeText("Well done Fatima")
        element("comments.send").tap()

        XCTAssertTrue(app.staticTexts["Well done Fatima"].waitForExistence(timeout: 5))
    }

    /// Tap a post's photo → it opens full screen → swipe to the next, zoom, and close.
    @MainActor
    func testPhotoOpensFullScreen() throws {
        app.terminate()
        app.launchArguments += ["-photoPosts"]
        app.launch()
        signIn(as: "member")
        element("tab.member.community").tap()

        // A photo that can't be read offers "Try Again", which must not open the viewer.
        let broken = app.descendants(matching: .any)["post.card.photo-1"].firstMatch
        let tryAgain = broken.buttons["Try Again"].firstMatch
        for _ in 0..<6 where !tryAgain.exists || !tryAgain.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(tryAgain.waitForExistence(timeout: 5))
        tryAgain.tap()
        XCTAssertFalse(app.descendants(matching: .any)["viewer.close"].firstMatch.waitForExistence(timeout: 2))

        // The next post has four photos.
        let card = app.descendants(matching: .any)["post.card.photo-2"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        let photo = card.descendants(matching: .any)["post.photo.0"].firstMatch
        for _ in 0..<6 where !photo.exists || !photo.isHittable { app.swipeUp(velocity: .slow) }
        photo.tap()

        let first = element("viewer.photo.0")
        XCTAssertTrue(first.isHittable)
        app.swipeLeft()
        let second = element("viewer.photo.1")
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        second.doubleTap()
        element("viewer.close").tap()
        XCTAssertTrue(second.waitForNonExistence(timeout: 5), "Back in the feed")
        XCTAssertTrue(card.exists)
    }

    /// Report another member's post → it leaves the feed.
    @MainActor
    func testReportAPostHidesIt() throws {
        signIn(as: "member")
        element("tab.member.community").tap()

        element("post.menu.fatima-first-10k").tap()
        element("post.report.fatima-first-10k").tap()
        let reason = app.buttons["Spam"]
        XCTAssertTrue(reason.waitForExistence(timeout: 5), "Asks for a reason")
        reason.tap()

        let card = app.descendants(matching: .any)["post.card.fatima-first-10k"].firstMatch
        XCTAssertTrue(card.waitForNonExistence(timeout: 5), "The reported post leaves the feed")
    }

    /// + → write a post → Post → it is first in the feed.
    @MainActor
    func testWriteAPost() throws {
        signIn(as: "member")
        element("tab.member.community").tap()

        element("feed.newPost").tap()
        // The last workout is attached automatically, which is already something to post.
        element("composer.removeWorkout").tap()
        // Nothing left to post: Post does nothing, so the composer stays open. (XCTest doesn't
        // report the disabled state of this toolbar button, so the test checks what happens.)
        element("composer.post").tap()
        XCTAssertTrue(element("composer.text").exists, "An empty post is not sent")
        let text = element("composer.text")
        text.tap()
        text.typeText("Leg day done")
        element("composer.post").tap()

        XCTAssertTrue(app.staticTexts["Leg day done"].waitForExistence(timeout: 5), "The new post is listed")
    }

    /// Cancel with text asks before discarding.
    @MainActor
    func testCancelingAPostAsksBeforeDiscarding() throws {
        signIn(as: "member")
        element("tab.member.community").tap()

        element("feed.newPost").tap()
        let text = element("composer.text")
        text.tap()
        text.typeText("Draft")
        element("composer.cancel").tap()

        let discard = app.buttons["Discard Post"]
        XCTAssertTrue(discard.waitForExistence(timeout: 5), "Asks before throwing the text away")
        discard.tap()
        XCTAssertTrue(element("feed.newPost").waitForExistence(timeout: 5), "The composer closed")
    }

    /// Groups → a group page → events → join the event.
    @MainActor
    func testJoinAGroupEvent() throws {
        signIn(as: "member")
        openGroups()

        element("group.row.morning-runners").tap()
        app.segmentedControls.buttons["Events"].tap()
        // Which event is first depends on today's date, so take the first one listed.
        let join = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'event.join.'")).firstMatch
        XCTAssertTrue(join.waitForExistence(timeout: 5))
        join.tap()

        let leave = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'event.leave.'")).firstMatch
        XCTAssertTrue(leave.waitForExistence(timeout: 5), "The member is going")
    }

    /// A group the member isn't in → Join Group → "Joined".
    @MainActor
    func testJoinAGroup() throws {
        signIn(as: "member")
        openGroups()

        element("group.row.riffa-walkers").tap()
        element("group.join").tap()

        XCTAssertTrue(element("group.joined").waitForExistence(timeout: 5))
    }

    /// Groups → + → name → Create → the group is listed and the member is its host.
    @MainActor
    func testCreateAGroup() throws {
        signIn(as: "member")
        openGroups()

        element("groups.create").tap()
        let name = element("createGroup.name")
        name.tap()
        name.typeText("Evening Walkers")
        element("createGroup.submit").tap()

        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Evening Walkers'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "The new group is listed")
        row.tap()
        XCTAssertTrue(element("group.host").waitForExistence(timeout: 5), "The member is its host")
    }

    @MainActor
    private func openGroups() {
        element("tab.member.community").tap()
        let groups = app.segmentedControls.buttons["Groups"]
        XCTAssertTrue(groups.waitForExistence(timeout: 5))
        groups.tap()
    }

    // MARK: - Coach programs & client feedback (Feature 13)

    @MainActor
    func testReviewAWorkoutAndSendFeedback() throws {
        signIn(as: "coach")
        XCTAssertTrue(element("coach.stats").exists)

        // Fatima's finished workout waits in "Needs attention".
        element("coach.attention.client-fatima").tap()
        XCTAssertTrue(element("review.summary").label.contains("Lower Body B"))
        XCTAssertTrue(element("review.heartRate").exists)
        XCTAssertFalse(app.descendants(matching: .any)["review.video"].exists, "Form videos are no longer sent")

        let send = element("review.send")
        XCTAssertFalse(send.isEnabled, "Feedback needs a cue or text")
        element("review.cue.kneesOut").tap()
        let feedback = element("review.feedback")
        feedback.tap()
        feedback.typeText("Push your knees out on the way up.")
        element("review.keyboardDone").tap() // the keyboard covers the buttons
        XCTAssertTrue(send.isEnabled)
        app.scrollViews.firstMatch.swipeUp() // bring the buttons fully into view
        send.tap()

        XCTAssertTrue(element("review.sent").exists, "The sent feedback replaces the form")

        // Back on the dashboard, Fatima's task is done.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.descendants(matching: .any)["coach.attention.client-fatima"].waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testNudgeAClientWhoMissedWorkouts() throws {
        signIn(as: "coach")

        let pill = element("coach.attention.client-omar")
        pill.tap()

        // The pill turns green and says "Nudged" for a moment (too short for a UI test to catch
        // reliably), then Omar's task folds away.
        XCTAssertTrue(app.descendants(matching: .any)["coach.attention.client-omar"].waitForNonExistence(timeout: 8))
    }

    @MainActor
    func testCreateAProgramAndSaveItAsADraft() throws {
        signIn(as: "coach")
        element("tab.coach.programs").tap()
        element("programs.new").tap()

        let save = element("builder.save")
        XCTAssertFalse(save.isEnabled, "A program needs a name and an exercise")

        let name = element("builder.name")
        name.tap()
        // Return closes the keyboard. On a smaller iPhone it pushes "Assign to Clients" over "Add exercise".
        name.typeText("Core Basics\n")
        element("builder.addExercise.1").tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Plank")
        element("exercisePicker.plank").tap()
        XCTAssertTrue(element("builder.exerciseMenu.plank").exists, "Plank is added to Day 1")

        XCTAssertTrue(save.isEnabled)
        save.tap()

        let card = element("programs.Core Basics")
        XCTAssertTrue(card.label.contains("Draft"), "A saved program stays a draft until it is assigned")
    }

    @MainActor
    func testAssignADraftProgramToAClient() throws {
        signIn(as: "coach")
        element("tab.coach.programs").tap()
        XCTAssertTrue(element("programs.Mobility Reset").label.contains("Draft"))

        element("programs.Mobility Reset").tap()
        element("builder.assign").tap()
        element("assign.client-maryam").tap()
        element("assign.confirm").tap()

        let card = element("programs.Mobility Reset")
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertFalse(card.label.contains("Draft"))
        XCTAssertTrue(card.label.contains("1 client enrolled"))
    }

    @MainActor
    func testCoachRemovesAClientFromAProgram() throws {
        signIn(as: "coach")
        element("tab.coach.programs").tap()
        element("programs.4-Week Beginner Strength").tap()
        element("builder.enrolled").tap()

        XCTAssertTrue(element("enrolled.row.client-fatima").waitForExistence(timeout: 5))
        element("enrolled.remove.client-fatima").tap()
        app.buttons["Remove Fatima K."].tap()
        XCTAssertTrue(app.descendants(matching: .any)["enrolled.row.client-fatima"].waitForNonExistence(timeout: 5), "The client is off the program")
        XCTAssertTrue(element("enrolled.row.client-layla").exists, "Other clients stay enrolled")
    }

    // MARK: - Find & book an expert (Feature 14)

    @MainActor
    func testFindAnExpertByKindAndFilter() throws {
        signIn(as: "member")
        element("tab.member.train").tap()
        openFindAnExpert()

        let kind = element("findExpert.kind")
        XCTAssertTrue(kind.waitForExistence(timeout: 5))
        XCTAssertTrue(element("findExpert.row.expert-lina").waitForExistence(timeout: 5), "Fitness coaches are shown first")

        // Switch to nutrition advisors: only Dr. Yousef N. is listed.
        kind.buttons["Nutrition Advisors"].tap()
        XCTAssertTrue(element("findExpert.row.expert-yousef").waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["findExpert.row.expert-lina"].waitForNonExistence(timeout: 5))

        // Back to coaches, then keep only female coaches who speak Arabic.
        kind.buttons["Fitness Coaches"].tap()
        element("findExpert.filter.female").tap()
        element("findExpert.filter.arabic").tap()
        XCTAssertTrue(element("findExpert.row.expert-lina").waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["findExpert.row.expert-jassim"].waitForNonExistence(timeout: 5), "Jassim is not female")
    }

    @MainActor
    func testBookASessionWithAnExpert() throws {
        signIn(as: "member")
        element("tab.member.train").tap()
        openFindAnExpert()

        element("findExpert.row.expert-lina").tap()
        let book = element("expert.book")
        XCTAssertTrue(book.waitForExistence(timeout: 5))
        book.tap()

        // Tomorrow at 15:00 is free for Lina (she is busy at 12:00, 13:00 and 18:00).
        element("book.day.1").tap()
        let slot = element("book.slot.15")
        XCTAssertTrue(slot.waitForExistence(timeout: 5))
        slot.tap()
        XCTAssertTrue(element("book.summary").label.contains("Total: 12 BD"))
        element("book.confirm").tap()

        // An animated confirmation card shows for about a second, then closes the sheet by itself.

        XCTAssertTrue(element("expert.nextBooking").waitForExistence(timeout: 5), "The profile shows the booked session")
    }

    // MARK: - Group chat (Feature 12)

    /// Community → Messages shows the sample chats; a filter hides the others.
    @MainActor
    func testMessagesListsChatsAndFilters() throws {
        openMessages()

        XCTAssertTrue(element("messages.row.challenge_weekly-steps-battle").exists)
        XCTAssertTrue(element("messages.row.group_morning-runners").exists)

        element("messages.filter.coaches").tap()
        XCTAssertTrue(app.descendants(matching: .any)["messages.row.challenge_weekly-steps-battle"].firstMatch.waitForNonExistence(timeout: 5))

        let friendRow = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'messages.row.' AND label CONTAINS 'Fatima K.'")).firstMatch
        XCTAssertFalse(friendRow.exists, "A friend isn't a coach")

        element("messages.filter.friends").tap()
        XCTAssertTrue(friendRow.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["messages.row.group_morning-runners"].firstMatch.exists)

        element("messages.filter.groups").tap()
        XCTAssertTrue(element("messages.row.group_morning-runners").exists)
    }

    /// Messages → Steps Battle → write a message → it appears in the chat.
    @MainActor
    func testSendAMessageInAChat() throws {
        openMessages()
        element("messages.row.challenge_weekly-steps-battle").tap()

        XCTAssertTrue(element("chat.pinned").exists, "The pinned announcement shows")
        XCTAssertFalse(element("chat.send").isEnabled, "Send waits for some text")

        element("chat.input").tap()
        element("chat.input").typeText("Hello team")
        XCTAssertTrue(element("chat.send").isEnabled)
        element("chat.send").tap()

        let sent = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Hello team'")).firstMatch
        XCTAssertTrue(sent.waitForExistence(timeout: 5))
    }

    /// Steps Battle → + → Poll → question and answers → Send → vote for an answer.
    @MainActor
    func testCreateAPollAndVote() throws {
        openMessages()
        element("messages.row.challenge_weekly-steps-battle").tap()

        element("chat.attach").tap()
        // Menu items are found by their title.
        let pollItem = app.buttons["Poll"]
        XCTAssertTrue(pollItem.waitForExistence(timeout: 5))
        pollItem.tap()

        let send = element("poll.send")
        XCTAssertFalse(send.isEnabled, "A poll needs a question and two answers")
        element("poll.question").tap()
        element("poll.question").typeText("Where?")
        element("poll.answer.0").tap()
        element("poll.answer.0").typeText("Park")
        let secondAnswer = element("poll.answer.1")
        XCTAssertTrue(secondAnswer.isHittable, "The sheet leaves the second answer reachable")
        secondAnswer.tap()
        secondAnswer.typeText("Beach")
        XCTAssertTrue(send.isEnabled)
        send.tap()

        // The new poll's second answer (the sample poll above it has other answers).
        let option = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Beach'")).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        option.tap()
        // The chosen answer is marked as selected.
        expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: option)
        waitForExpectations(timeout: 5)
    }

    /// Book a session, go back to Find an Expert, cancel it from "Your upcoming sessions".
    @MainActor
    func testCancelABookedSession() throws {
        signIn(as: "member")
        element("tab.member.train").tap()
        openFindAnExpert()

        element("findExpert.row.expert-lina").tap()
        element("expert.book").tap()
        element("book.day.1").tap()
        element("book.slot.15").tap()
        element("book.confirm").tap()
        XCTAssertTrue(element("expert.nextBooking").waitForExistence(timeout: 5))

        // Back on Find an Expert, the session is listed with the booking count.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(element("sessions.count").label.contains("1 upcoming"))
        element("sessions.cancel.0").tap()
        app.buttons["Cancel Session"].firstMatch.tap()

        // "Cancelled" shows in the pill for about a second, then the row folds away.
        XCTAssertTrue(element("sessions.row.0").waitForNonExistence(timeout: 8), "The cancelled session leaves the list")
    }

    /// One session per day with the same expert: after booking 15:00, the rest of that day is greyed out
    /// and the sheet says why. The booked hour itself is no longer offered.
    @MainActor
    func testSecondSessionOnTheSameDayIsRefused() throws {
        signIn(as: "member")
        element("tab.member.train").tap()
        openFindAnExpert()

        element("findExpert.row.expert-lina").tap()
        element("expert.book").tap()
        element("book.day.1").tap()
        element("book.slot.15").tap()
        element("book.confirm").tap()
        XCTAssertTrue(element("expert.nextBooking").waitForExistence(timeout: 5))

        element("expert.book").tap()
        element("book.day.1").tap()
        XCTAssertTrue(element("book.dayLimit").waitForExistence(timeout: 5), "The sheet explains the rule")
        XCTAssertFalse(app.buttons["book.slot.15"].exists, "A booked hour is not offered")
        XCTAssertFalse(element("book.slot.16").isEnabled, "Another hour that day is closed")
        element("book.day.2").tap()
        XCTAssertTrue(element("book.slot.16").waitForExistence(timeout: 5))
        XCTAssertTrue(element("book.slot.16").isEnabled, "The next day is open")
    }

    // MARK: - Coach feedback, member side (Feature 13)

    @MainActor
    func testMemberSendsAWorkoutToTheCoach() throws {
        signIn(as: "member")
        element("tab.member.train").tap()
        element("train.coachFeedback").tap()

        let send = element("memberFeedback.send")
        XCTAssertTrue(element("memberFeedback.workout").exists, "The member picks a workout")
        XCTAssertTrue(element("memberFeedback.pickVideo").exists, "A form video is optional")
        XCTAssertTrue(element("memberFeedback.empty").exists, "No feedback has been sent yet")
        XCTAssertTrue(send.isEnabled)
        send.tap()
        XCTAssertTrue(app.staticTexts["Sent"].waitForExistence(timeout: 5), "The button confirms it was sent")
    }

    @MainActor
    func testCoachEditsTheirExpertProfile() throws {
        signIn(as: "coach")
        element("tab.coach.profile").tap()
        element("profile.editExpert").tap()
        let field = element("expertDetails.specialties")
        field.tap()
        field.typeText("Boxing")
        element("expertDetails.save").tap()

        let saved = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Boxing'")).firstMatch
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "The form closes")
        XCTAssertTrue(saved.waitForExistence(timeout: 5), "The profile shows the new specialty")
    }

    @MainActor
    func testCoachAcceptsAMembersBookingRequest() throws {
        signIn(as: "member")
        element("tab.member.train").tap()
        openFindAnExpert()
        element("findExpert.row.expert-lina").tap()
        element("expert.book").tap()
        element("book.day.1").tap()
        element("book.slot.15").tap()
        element("book.confirm").tap()
        XCTAssertTrue(element("expert.nextBooking").waitForExistence(timeout: 5))

        element("tab.member.profile").tap()
        signOut()
        signIn(as: "coach")
        element("tab.coach.schedule").tap()

        XCTAssertTrue(element("schedule.request.0").waitForExistence(timeout: 5), "The request is waiting")
        element("schedule.accept.0").tap()
        XCTAssertTrue(element("schedule.session.0").waitForExistence(timeout: 5), "The accepted session is listed")
        XCTAssertTrue(element("schedule.noRequests").waitForExistence(timeout: 5), "The request folds away")
    }

    @MainActor
    func testBookedHourIsLockedAndCoachCancelFreesIt() throws {
        signIn(as: "member")
        element("tab.member.train").tap()
        openFindAnExpert()
        element("findExpert.row.expert-lina").tap()
        element("expert.book").tap()
        element("book.day.1").tap()
        element("book.slot.15").tap()
        element("book.confirm").tap()
        XCTAssertTrue(element("expert.nextBooking").waitForExistence(timeout: 5))

        element("tab.member.profile").tap()
        signOut()
        signIn(as: "coach")
        element("tab.coach.schedule").tap()
        element("schedule.accept.0").tap()
        XCTAssertTrue(element("schedule.session.0").waitForExistence(timeout: 5))
        scrollTo("schedule.hour.15")
        XCTAssertFalse(element("schedule.hour.15").isEnabled, "An hour with a session is locked")

        // Back to the top of the page, where the session's Cancel button is.
        for _ in 0..<4 { app.swipeDown() }
        element("schedule.cancel.0").tap()
        element("schedule.confirmCancel").tap()
        XCTAssertTrue(app.descendants(matching: .any)["schedule.session.0"].waitForNonExistence(timeout: 5))
        scrollTo("schedule.hour.15")
        XCTAssertTrue(element("schedule.hour.15").isEnabled, "The hour opens up again")
    }

    @MainActor
    func testReviewFromSeeAllOpensTheWorkout() throws {
        signIn(as: "coach")
        element("coach.seeAll").tap()
        element("coach.attention.client-fatima").tap()
        XCTAssertTrue(element("review.summary").waitForExistence(timeout: 5), "Review opens the workout, not the list again")
    }

    @MainActor
    func testClosingAnHourStopsMembersBookingIt() throws {
        signIn(as: "coach")
        element("tab.coach.schedule").tap()
        // 3 PM and 4 PM are open on every weekday; the gym opens at 2 PM on Fridays.
        scrollTo("schedule.hour.15")
        let hour = element("schedule.hour.15")
        hour.tap()

        element("tab.coach.profile").tap()
        signOut()
        signIn(as: "member")
        element("tab.member.train").tap()
        openFindAnExpert()
        element("findExpert.row.expert-lina").tap()
        element("expert.book").tap()
        element("book.day.1").tap()

        XCTAssertTrue(element("book.slot.16").isEnabled, "Other hours stay open")
        XCTAssertFalse(app.buttons["book.slot.15"].exists, "The closed hour is not offered")
    }

    @MainActor
    func testMemberReschedulesASessionToAnotherHour() throws {
        signIn(as: "member")
        element("tab.member.train").tap()
        openFindAnExpert()
        element("findExpert.row.expert-lina").tap()
        element("expert.book").tap()
        element("book.day.1").tap()
        element("book.slot.15").tap()
        element("book.confirm").tap()
        XCTAssertTrue(element("expert.nextBooking").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Awaiting confirmation"].waitForExistence(timeout: 5), "A new booking waits for the expert")

        element("sessions.reschedule.0").tap()
        // Pick tomorrow first: the sheet opens on today when hours are still left today.
        element("book.day.1").tap()
        XCTAssertFalse(app.buttons["book.slot.15"].exists, "The session's own hour is not offered")
        element("book.slot.16").tap()
        element("book.confirm").tap()

        XCTAssertTrue(element("sessions.row.0").waitForExistence(timeout: 5))
        let movedTime = app.staticTexts.containing(NSPredicate(format: "label CONTAINS '4:00'")).firstMatch
        XCTAssertTrue(movedTime.waitForExistence(timeout: 5), "The session moved to 4 PM")
    }

    @MainActor
    func testMemberIsToldWhenAnExpertDeclines() throws {
        signIn(as: "member")
        element("tab.member.train").tap()
        openFindAnExpert()
        element("findExpert.row.expert-lina").tap()
        element("expert.book").tap()
        element("book.day.1").tap()
        element("book.slot.15").tap()
        element("book.confirm").tap()
        XCTAssertTrue(element("expert.nextBooking").waitForExistence(timeout: 5))

        element("tab.member.profile").tap()
        signOut()
        signIn(as: "coach")
        element("tab.coach.schedule").tap()
        element("schedule.decline.0").tap()
        XCTAssertTrue(element("schedule.noRequests").waitForExistence(timeout: 5))

        element("tab.coach.profile").tap()
        signOut()
        signIn(as: "member")
        element("tab.member.train").tap()
        openFindAnExpert()
        XCTAssertTrue(element("sessions.declined").waitForExistence(timeout: 5), "The member sees the decline")
        element("sessions.dismissDeclined").tap()
        XCTAssertTrue(app.descendants(matching: .any)["sessions.declined"].waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testMemberReviewsAFinishedSession() throws {
        signIn(as: "member")
        element("tab.member.train").tap()
        openFindAnExpert()

        XCTAssertTrue(element("pastSessions").waitForExistence(timeout: 5), "Finished sessions are listed")
        element("pastSessions.review.0").tap()
        XCTAssertFalse(element("review.submit").isEnabled, "A rating is needed first")
        element("review.star.4").tap()
        XCTAssertTrue(element("review.submit").isEnabled)
        element("review.submit").tap()

        XCTAssertTrue(element("pastSessions.rated.0").waitForExistence(timeout: 8), "The session shows the stars given")
    }

    // MARK: - Admin moderation & expert verification (Feature 15)

    @MainActor
    func testReviewAndRemoveAReportedPost() throws {
        signIn(as: "admin")
        XCTAssertTrue(element("admin.stats").exists)

        element("tab.admin.reports").tap()
        // The most reported one is first in the queue; open #2041 (5 reporters).
        element("reports.row.2041").tap()
        XCTAssertTrue(element("report.content").label.contains("Lose 10 kg"))
        element("report.remove").tap()

        // Removing asks for the reason the author will be sent, because it affects another member.
        XCTAssertTrue(element("report.reason.misinformation").waitForExistence(timeout: 5))
        element("report.reason.misinformation").tap()
        element("report.reason.confirm").tap()

        // Back in the queue, the report is gone.
        XCTAssertTrue(app.descendants(matching: .any)["reports.row.2041"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(element("reports.row.2040").exists)
    }

    /// Warn asks first, then sends the warning; the report is settled and leaves the queue.
    @MainActor
    func testAdminWarnsTheAuthorOfAReportedPost() throws {
        signIn(as: "admin")
        element("tab.admin.reports").tap()
        element("reports.row.2041").tap()
        // Warn and Suspend act on the author, so they are in the More menu.
        element("report.more").tap()
        element("report.warn").tap()

        let send = app.buttons["Send Warning"]
        XCTAssertTrue(send.waitForExistence(timeout: 5), "Warning asks first")
        send.tap()

        XCTAssertTrue(app.descendants(matching: .any)["reports.row.2041"].waitForNonExistence(timeout: 8), "The report leaves the queue")
        XCTAssertTrue(element("reports.row.2040").exists)
    }

    /// Dismiss needs no confirmation: the content stays and the report leaves the queue.
    @MainActor
    func testAdminDismissesAReport() throws {
        signIn(as: "admin")
        element("tab.admin.reports").tap()
        element("reports.row.2041").tap()
        element("report.dismiss").tap()

        XCTAssertTrue(app.descendants(matching: .any)["reports.row.2041"].waitForNonExistence(timeout: 8), "The report leaves the queue")
        XCTAssertTrue(element("reports.row.2040").exists)
    }

    /// The admin closes a gym day and reopens it; the day shows "Closed" in between.
    @MainActor
    func testAdminCanCloseAndReopenAGymDay() throws {
        signIn(as: "admin")
        scrollTo("admin.gymHours")
        element("admin.gymHours").tap()

        let day = element("gym.gym-fitzone.open.1")
        XCTAssertTrue(element("gym.gym-fitzone.from.1").exists, "An open day shows its hours")
        // The switch sits at the right end of the row; tapping the label does nothing.
        let switchSpot = day.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5))
        switchSpot.tap()
        XCTAssertTrue(app.staticTexts["Closed"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["gym.gym-fitzone.from.1"].exists)
        switchSpot.tap()
        XCTAssertTrue(element("gym.gym-fitzone.from.1").waitForExistence(timeout: 5))
    }

    @MainActor
    func testAdminSuspendsTheAuthorOfAReportedPost() throws {
        signIn(as: "admin")
        element("tab.admin.reports").tap()
        element("reports.row.2041").tap()
        element("report.more").tap()
        element("report.sanction").tap()

        XCTAssertFalse(element("sanction.save").isEnabled, "A reason has to be chosen first")
        element("sanction.reason.spam").tap()
        XCTAssertTrue(element("sanction.save").isEnabled)
        element("sanction.save").tap()

        // Suspending the author settles the report, so it leaves the queue.
        XCTAssertTrue(app.descendants(matching: .any)["reports.row.2041"].waitForNonExistence(timeout: 8))
        XCTAssertTrue(element("reports.row.2040").exists)
    }

    @MainActor
    func testAdminBansAUserOnlyAfterConfirming() throws {
        signIn(as: "admin")
        element("tab.admin.reports").tap()
        element("reports.row.2041").tap()
        element("report.more").tap()
        element("report.sanction").tap()
        element("sanction.kind").buttons["Ban"].tap()
        element("sanction.reason.dangerousAdvice").tap()
        element("sanction.save").tap()
        XCTAssertTrue(element("sanction.confirmBan").waitForExistence(timeout: 5), "A ban asks first")
        element("sanction.confirmBan").tap()

        XCTAssertTrue(app.descendants(matching: .any)["reports.row.2041"].waitForNonExistence(timeout: 8), "The report leaves the queue")
    }

    @MainActor
    func testAdminLiftsASuspensionFromTheUsersTab() throws {
        signIn(as: "admin")
        element("tab.admin.users").tap()
        let filter = app.segmentedControls["users.filter"]
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        filter.buttons["Suspended"].tap()
        XCTAssertTrue(element("users.row.user_spamking").waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["users.row.user_fakecoach"].exists, "A banned user isn't suspended")

        element("users.lift.user_spamking").tap()
        element("users.confirmLift").tap()
        XCTAssertTrue(app.descendants(matching: .any)["users.row.user_spamking"].waitForNonExistence(timeout: 5),
                      "No longer suspended")

        filter.buttons["Banned"].tap()
        XCTAssertTrue(element("users.row.user_fakecoach").waitForExistence(timeout: 5), "The ban stays")
    }

    @MainActor
    func testAdminFindsAUserAndSuspendsThem() throws {
        signIn(as: "admin")
        element("tab.admin.users").tap()
        XCTAssertTrue(element("users.row.user_boost77").waitForExistence(timeout: 5), "Every account is listed")

        let search = app.searchFields.firstMatch
        if !search.waitForExistence(timeout: 3) {
            // The search field hides until the list is pulled down.
            app.swipeDown()
        }
        search.tap()
        search.typeText("sara")
        XCTAssertTrue(element("users.row.user_saram").waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["users.row.user_boost77"].exists, "Search narrows the list")

        element("users.sanction.user_saram").tap()
        XCTAssertTrue(element("sanction.reason.spam").waitForExistence(timeout: 5))
        element("sanction.reason.spam").tap()
        element("sanction.save").tap()

        XCTAssertTrue(element("users.lift.user_saram").waitForExistence(timeout: 8), "Now suspended, so it can be lifted")
    }

    @MainActor
    func testAdminHandlesFlaggedGroups() throws {
        signIn(as: "admin")
        element("admin.action.groups").tap()
        XCTAssertTrue(element("groups.row.group-deals").waitForExistence(timeout: 5))

        element("groups.warn.group-deals").tap()
        XCTAssertTrue(app.descendants(matching: .any)["groups.row.group-deals"].waitForNonExistence(timeout: 5), "A warned group leaves the list")

        element("groups.remove.group-quickfix").tap()
        element("groups.confirmRemove").tap()
        XCTAssertTrue(element("groups.empty").waitForExistence(timeout: 8), "Nothing is left to decide")
    }

    @MainActor
    func testApproveAnExpertApplicationAfterTheChecklist() throws {
        signIn(as: "admin")
        element("tab.admin.verify").tap()
        element("verify.row.application-reem").tap()

        let approve = element("verify.approve")
        XCTAssertFalse(approve.isEnabled, "Approving needs every check")
        for check in ["certificateValid", "nameMatchesID", "profileAppropriate"] {
            turnOn("verify.check.\(check)")
        }
        XCTAssertTrue(approve.isEnabled)
        approve.tap()

        // An animated confirmation card shows for about a second, then closes the screen by itself.
        // The card is gone before a UI test can reliably catch it, so the test checks what happens
        // after it: the screen closes without anyone tapping an OK button.

        XCTAssertTrue(app.descendants(matching: .any)["verify.row.application-reem"].waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testRejectingAnApplicationNeedsANote() throws {
        signIn(as: "admin")
        element("tab.admin.verify").tap()
        element("verify.row.application-omar").tap()

        let reject = element("verify.reject")
        XCTAssertFalse(reject.isEnabled, "Rejecting needs a note")
        let note = element("verify.note")
        // On a small screen the note sits under the bottom buttons, so bring it up first.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
        note.tap()
        note.typeText("Please upload a clearer profile photo.")
        element("verify.keyboardDone").tap() // the keyboard covers the buttons
        XCTAssertTrue(reject.isEnabled)
        reject.tap()

        // An animated confirmation card shows for about a second, then closes the screen by itself.
        // The card is gone before a UI test can reliably catch it, so the test checks what happens
        // after it: the screen closes without anyone tapping an OK button.
        XCTAssertTrue(app.descendants(matching: .any)["verify.row.application-omar"].waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testAnApprovedExpertAppearsInFindAnExpert() throws {
        // Dana R. is a nutrition advisor who is not verified yet, so members can't find her.
        signIn(as: "admin")
        element("tab.admin.verify").tap()
        element("verify.row.application-dana").tap()
        for check in ["certificateValid", "nameMatchesID", "profileAppropriate"] {
            turnOn("verify.check.\(check)")
        }
        element("verify.approve").tap()
        // The confirmation card closes the screen by itself; wait for the application to leave the queue.
        XCTAssertTrue(app.descendants(matching: .any)["verify.row.application-dana"].waitForNonExistence(timeout: 8))

        // Same app run: switch to a Member and look under Nutrition Advisors.
        element("tab.admin.settings").tap()
        signOut()
        signIn(as: "member")
        element("tab.member.train").tap()
        openFindAnExpert()
        element("findExpert.kind").buttons["Nutrition Advisors"].tap()
        XCTAssertTrue(element("findExpert.row.expert-dana").waitForExistence(timeout: 5), "The approved expert is now listed")
    }

    /// Turns a switch on. The identifier is on the row, so look for the switch inside it first.
    @MainActor
    private func turnOn(_ identifier: String) {
        let row = element(identifier)
        let toggle = row.switches.firstMatch
        (toggle.exists ? toggle : row).tap()
    }

    // MARK: - Other roles

    @MainActor
    func testCoachTabsExistAndSwitchRoleReturnsToPicker() throws {
        signIn(as: "coach")

        for tab in ["clients", "programs", "messages", "schedule", "profile"] {
            XCTAssertTrue(element("tab.coach.\(tab)").exists, "Coach tab \(tab) is missing")
        }
        XCTAssertFalse(app.buttons["quickLog.button"].exists, "Only Members have Quick Log")

        element("tab.coach.profile").tap()
        signOut()

        XCTAssertTrue(element("devLauncher.coach").waitForExistence(timeout: 5))
    }

    @MainActor
    func testAdvisorAndAdminTabsExist() throws {
        signIn(as: "advisor")
        for tab in ["clients", "mealPlans", "messages", "schedule", "profile"] {
            XCTAssertTrue(element("tab.advisor.\(tab)").exists, "Advisor tab \(tab) is missing")
        }
        element("tab.advisor.profile").tap()
        signOut()

        signIn(as: "admin")
        for tab in ["overview", "reports", "verify", "users", "settings"] {
            XCTAssertTrue(element("tab.admin.\(tab)").exists, "Admin tab \(tab) is missing")
        }
    }

    // MARK: - Account Settings & Notifications

    @MainActor
    private func openAccountSettings() {
        signIn(as: "member")
        element("tab.member.profile").tap()
        element("profile.accountSettings").tap()
    }

    @MainActor
    func testEditingTheProfileShowsSavedAndCloses() throws {
        openAccountSettings()
        element("settings.editProfile").tap()
        let name = element("editProfile.name")
        name.tap()
        name.typeText("x")
        element("editProfile.save").tap()
        XCTAssertTrue(app.buttons["Saved"].waitForExistence(timeout: 5), "The Save button turns green and says Saved")
        XCTAssertTrue(element("settings.header", timeout: 6).exists, "The screen closes back to Account Settings")
    }

    @MainActor
    func testWrongCurrentPasswordIsRejected() throws {
        openAccountSettings()
        element("settings.password").tap()
        type("Wrongpass1", into: "password.current")
        type("NewPassword1", into: "password.new")
        type("NewPassword1", into: "password.confirm")
        element("password.save").tap()
        XCTAssertTrue(app.staticTexts["That isn't your current password."].waitForExistence(timeout: 5))
    }

    @MainActor
    func testDeletingTheAccountNeedsTheWordAndSignsOut() throws {
        openAccountSettings()
        element("settings.deleteAccount").tap()
        XCTAssertFalse(element("deleteAccount.confirm").isEnabled, "Locked until DELETE is typed")
        type("DELETE", into: "deleteAccount.field")
        XCTAssertTrue(element("deleteAccount.confirm").isEnabled)
        element("deleteAccount.confirm").tap()
        XCTAssertTrue(element("devLauncher.member", timeout: 10).exists, "Signed out, back to the start")
    }

    @MainActor
    func testMarkAllReadClearsTheBell() throws {
        signIn(as: "member")
        element("tab.member.profile").tap()
        element("bell").tap()
        let markAll = element("notifications.markAll")
        XCTAssertTrue(markAll.isEnabled, "Sample data has unread notifications")
        markAll.tap()
        let disabled = NSPredicate(format: "isEnabled == false")
        expectation(for: disabled, evaluatedWith: markAll)
        waitForExpectations(timeout: 5)
    }

    /// Coach, Advisor and Admin each have a real Profile: who they are, facts for their role, Account settings.
    @MainActor
    func testEveryRoleHasARealProfile() throws {
        let roles: [(role: String, tab: String, card: String)] = [
            ("coach", "tab.coach.profile", "profile.expert"),
            ("advisor", "tab.advisor.profile", "profile.expert"),
            ("admin", "tab.admin.settings", "profile.platform"),
        ]
        for entry in roles {
            signIn(as: entry.role)
            element(entry.tab).tap()
            XCTAssertTrue(element("profile.header").exists, "\(entry.role) sees who is signed in")
            XCTAssertTrue(element(entry.card).exists, "\(entry.role) sees their role details")
            XCTAssertFalse(app.staticTexts["Push test detail"].exists)
            element("profile.accountSettings").tap()
            XCTAssertTrue(element("settings.editProfile").exists)
            XCTAssertFalse(app.descendants(matching: .any)["settings.privacy"].exists, "Privacy is a member setting")
            app.navigationBars.buttons.firstMatch.tap()
            signOut()
            XCTAssertTrue(element("devLauncher.member", timeout: 10).exists, "Signed out, back to the start")
        }
    }

    /// The member Profile is one scroll view: Account settings moves with everything else.
    @MainActor
    func testMemberProfileScrollsAsOneScreen() throws {
        signIn(as: "member")
        element("tab.member.profile").tap()
        let row = element("profile.accountSettings")
        let before = row.frame.minY
        element("profile.header").swipeUp()
        XCTAssertNotEqual(row.frame.minY, before, "Account settings scrolls with the screen")
    }

    @MainActor
    func testAdvisorAssignsAndUnassignsMealPlan() {
        signIn(as: "advisor")
        element("tab.advisor.mealPlans").tap()
        element("New Meal Plan").tap()
        let name = app.textFields["advisor.plan.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        // Return closes the keyboard, which covers half of a small iPhone and stops the swipes below.
        name.typeText("Training Meals\n")
        let weeks = app.steppers["advisor.plan.weeks"]
        weeks.buttons.element(boundBy: 1).tap()
        let addFood = app.buttons["Add to Day"]
        scroll(to: addFood)
        addFood.tap()

        let client = app.descendants(matching: .any)["advisor.plan.client"].firstMatch
        scroll(to: client)
        client.tap()
        element("Naser").tap()
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Naser"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["2 weeks"].exists)

        element("tab.advisor.profile").tap()
        signOut()
        signIn(as: "member")
        element("tab.member.nutrition").tap()
        let updates = element("nutrition.advisorUpdates")
        scroll(to: updates)
        updates.tap()
        // Section headers can be shown in capitals, so match the day header without caring about case.
        let dayHeader = app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "Training Meals · Day 1")).firstMatch
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Week 1 of 2'"))
            .firstMatch.waitForExistence(timeout: 5))
        scroll(to: dayHeader)
        XCTAssertTrue(dayHeader.exists)

        element("tab.member.profile").tap()
        signOut()
        signIn(as: "advisor")
        element("tab.advisor.mealPlans").tap()
        element("Training Meals").tap()
        let duplicate = app.buttons["Duplicate Plan"]
        scroll(to: duplicate)
        duplicate.tap()
        XCTAssertTrue(app.staticTexts["Training Meals (Copy)"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Draft"].exists, "The copy isn't assigned")
        XCTAssertTrue(app.staticTexts["Naser"].exists, "The original still is")
        deletePlan("Training Meals (Copy)")

        element("Training Meals").tap()
        let unassign = app.buttons["Unassign Plan"]
        scroll(to: unassign)
        unassign.tap()
        XCTAssertTrue(app.staticTexts["Draft"].waitForExistence(timeout: 5))

        deletePlan("Training Meals")
        XCTAssertTrue(app.staticTexts["No saved plans"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func deletePlan(_ name: String) {
        element(name).tap()
        let delete = app.buttons["Delete Plan"]
        scroll(to: delete)
        delete.tap()
        element("advisor.plan.confirmDelete").tap()
        XCTAssertTrue(app.staticTexts[name].waitForNonExistence(timeout: 5))
    }

    // MARK: - Helpers

    @MainActor
    private func signIn(as role: String) {
        // The role picker is the first screen after launch. Launches are slower while the whole
        // suite runs, so allow more time here than for elements inside the app.
        element("devLauncher.\(role)", timeout: 15).tap()
    }

    /// New Chat doesn't list everyone: it shows recent chats, and a search finds the rest.
    @MainActor
    func testNewChatFindsPeopleBySearch() throws {
        openMessages()
        element("messages.newChat").tap()

        // Recent chats first: Coach Sara has a chat already.
        XCTAssertTrue(element("newChat.person.sample-sara").exists)
        // Everyone else is hidden until a search finds them.
        XCTAssertFalse(app.descendants(matching: .any)["newChat.person.sample-ali"].firstMatch.exists)

        // Friends are listed without searching.
        XCTAssertTrue(element("newChat.person.khalid").exists)

        // New Chat's own search field (the Messages list behind it has a different prompt).
        let search = app.searchFields["Search by name"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("al")
        XCTAssertTrue(element("newChat.person.sample-ali").exists)

        element("newChat.person.sample-ali").tap()
        element("newChat.start").tap()
        // The new chat opens, with the message bar.
        XCTAssertTrue(element("chat.input", timeout: 8).exists)
    }

    /// Signs in as a member and opens Community → Messages.
    @MainActor
    private func openMessages() {
        signIn(as: "member")
        element("tab.member.community").tap()
        element("community.messages").tap()
    }

    /// Finds an element by accessibility identifier, waiting for it to appear.
    @MainActor
    /// Scrolls the current screen up in small steps until the element is on screen (the schedule is a
    /// long page, and a big swipe can jump past lazily built rows).
    /// Opens Find an Expert from the Train tab. On a small screen (iPhone 17e) the entry sits just above
    /// the floating tab bar, so a plain tap lands on the tab bar. Scroll it clear of the bar first.
    private func openFindAnExpert() {
        let entry = element("train.findExpert")
        let limit = app.windows.firstMatch.frame.maxY - 160
        var steps = 0
        while entry.frame.midY > limit && steps < 6 {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)))
            steps += 1
        }
        entry.tap()
    }

    private func scrollTo(_ identifier: String) {
        let target = app.descendants(matching: .any)[identifier].firstMatch
        // A locked (disabled) element is never "hittable", so check that it is on screen instead.
        let screen = app.windows.firstMatch.frame
        var steps = 0
        while !(target.exists && screen.contains(CGPoint(x: target.frame.midX, y: target.frame.midY))) && steps < 25 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
            from.press(forDuration: 0.05, thenDragTo: to)
            steps += 1
        }
    }

    /// Taps Sign out on Profile and confirms it.
    private func signOut(file: StaticString = #filePath, line: UInt = #line) {
        element("devLauncher.switchRole", file: file, line: line).tap()
        element("signOut.confirm", file: file, line: line).tap()
    }

    private func element(
        _ identifier: String, timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIElement {
        let element = app.descendants(matching: .any)[identifier].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Missing element \(identifier)", file: file, line: line)
        return element
    }
}
