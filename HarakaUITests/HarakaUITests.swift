import XCTest

/// Smoke tests for the foundation: role picker → role tab bars → independent stacks →
/// Quick Log sheet → Switch role. Uses the stable accessibility identifiers set in the app.
final class HarakaUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    // MARK: - Member

    @MainActor
    func testMemberTabsAndQuickLogFromEveryTab() throws {
        signIn(as: "member")

        for tab in ["home", "train", "nutrition", "community", "profile"] {
            let tabButton = element("tab.member.\(tab)")
            tabButton.tap()
            XCTAssertTrue(tabButton.isSelected, "\(tab) should be selected")

            // Open Quick Log over this tab and cancel it.
            element("quickLog.button").tap()
            let cancel = element("quickLog.cancel")
            cancel.tap()
            XCTAssertTrue(cancel.waitForNonExistence(timeout: 5), "Quick Log should close from \(tab)")

            // The underlying tab is unchanged.
            XCTAssertTrue(tabButton.isSelected, "\(tab) should still be selected after Quick Log")
        }
    }

    @MainActor
    func testQuickLogClosesWithSwipeDown() throws {
        signIn(as: "member")

        element("quickLog.button").tap()
        let body = element("quickLog.body")
        XCTAssertEqual(body.label, "Quick Log — Screen 3.3 · Feature 3 · Owner: Naser")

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

        // Push a detail in Home, switch to Train and back: the detail is still shown.
        element("placeholder.pushDetail").tap()
        XCTAssertTrue(element("placeholder.detail").exists)

        element("tab.member.train").tap()
        XCTAssertTrue(element("placeholder.pushDetail").waitForExistence(timeout: 5), "Train shows its own root")

        element("tab.member.home").tap()
        XCTAssertTrue(element("placeholder.detail").waitForExistence(timeout: 5), "Home kept its pushed detail")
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
        element("devLauncher.switchRole").tap()

        XCTAssertTrue(element("devLauncher.coach").waitForExistence(timeout: 5))
    }

    @MainActor
    func testAdvisorAndAdminTabsExist() throws {
        signIn(as: "advisor")
        for tab in ["clients", "mealPlans", "messages", "schedule", "profile"] {
            XCTAssertTrue(element("tab.advisor.\(tab)").exists, "Advisor tab \(tab) is missing")
        }
        element("tab.advisor.profile").tap()
        element("devLauncher.switchRole").tap()

        signIn(as: "admin")
        for tab in ["overview", "reports", "verify", "users", "settings"] {
            XCTAssertTrue(element("tab.admin.\(tab)").exists, "Admin tab \(tab) is missing")
        }
    }

    // MARK: - Helpers

    @MainActor
    private func signIn(as role: String) {
        element("devLauncher.\(role)").tap()
    }

    /// Finds an element by accessibility identifier, waiting for it to appear.
    @MainActor
    private func element(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let element = app.descendants(matching: .any)[identifier].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 5), "Missing element \(identifier)", file: file, line: line)
        return element
    }
}
