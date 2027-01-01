import XCTest

final class WordPassUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func snapshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func launch(_ arguments: String...) -> (app: XCUIApplication, passphrase: XCUIElement) {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        let passphrase = app.descendants(matching: .any)["passphrase"].firstMatch
        XCTAssertTrue(passphrase.waitForExistence(timeout: 20))
        return (app, passphrase)
    }

    @MainActor
    func testGenerateAndSave() {
        let (app, passphrase) = launch()
        let first = passphrase.label
        snapshot("1-generate", app)
        app.buttons["new"].tap()
        let changed = expectation(for: NSPredicate(format: "label != %@", first), evaluatedWith: passphrase)
        wait(for: [changed], timeout: 10)
        app.buttons["copy"].tap()

        let chosen = passphrase.label
        let name = "Test \(Int(Date().timeIntervalSince1970))"
        app.buttons["save"].tap()
        let field = app.textFields["saveName"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(name)
        snapshot("2-save", app)
        app.buttons["confirmSave"].tap()
        app.tabBars.buttons["Saved"].tap()
        let row = app.staticTexts[name]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        app.buttons["Show"].tap()
        XCTAssertEqual(app.staticTexts["savedPassword"].label, chosen)
        snapshot("3-saved", app)
        app.buttons["Delete"].tap()
        app.alerts.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["Nothing saved yet"].waitForExistence(timeout: 5))

        app.tabBars.buttons["History"].tap()
        app.buttons["See WordPass Pro"].tap()
        XCTAssertTrue(app.staticTexts["WordPass Pro"].waitForExistence(timeout: 5))
        snapshot("4-pro", app)
    }

    /// The widget's link makes and copies a passphrase, which history records.
    @MainActor
    func testWidgetLinkAndHistory() {
        let (app, passphrase) = launch("-debugPro")
        let before = passphrase.label
        app.open(URL(string: "wordpass://copy")!)
        let changed = expectation(for: NSPredicate(format: "label != %@", before), evaluatedWith: passphrase)
        wait(for: [changed], timeout: 10)
        let copied = passphrase.label
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.descendants(matching: .any)[copied].firstMatch.waitForExistence(timeout: 5))
        snapshot("5-history", app)
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.staticTexts["WordPass Pro is unlocked"].waitForExistence(timeout: 5))
        snapshot("6-settings", app)
    }

    /// Leaving the app covers it, and coming back uncovers it.
    @MainActor
    func testCoverComesAndGoes() {
        let (app, passphrase) = launch()
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10) || app.state == .runningBackgroundSuspended)
        app.activate()
        XCTAssertTrue(app.buttons["copy"].waitForExistence(timeout: 10))
        XCTAssertTrue(passphrase.isHittable)
    }

    /// With the lock on, nothing is reachable until it's unlocked.
    @MainActor
    func testLockHidesEverything() {
        let app = XCUIApplication()
        app.launchArguments = ["-requireUnlock", "YES"]
        app.launch()
        XCTAssertTrue(app.staticTexts["WordPass is locked"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.descendants(matching: .any)["passphrase"].firstMatch.isHittable)
        snapshot("7-locked", app)
    }

    /// The tabs are along the bottom on iPhone and the top on iPad.
    @MainActor
    private func open(_ tab: String, in app: XCUIApplication) {
        let bar = app.tabBars.buttons[tab]
        (bar.exists ? bar : app.buttons[tab].firstMatch).tap()
    }

    /// Takes the App Store screenshots. Skipped unless
    /// TEST_RUNNER_STORE_SCREENSHOTS=1 is set; use a fresh simulator.
    @MainActor
    func testStoreScreenshots() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["STORE_SCREENSHOTS"] == "1")
        let (app, passphrase) = launch("-debugPro")
        for name in ["Home Wi-Fi", "Laptop", "Work email"] {
            app.buttons["new"].tap()
            app.buttons["copy"].tap()
            app.buttons["save"].tap()
            let field = app.textFields["saveName"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText(name)
            app.buttons["confirmSave"].tap()
            XCTAssertTrue(passphrase.waitForExistence(timeout: 5))
        }
        sleep(4)
        snapshot("store-1-generate", app)
        open("Saved", in: app)
        XCTAssertTrue(app.staticTexts["Home Wi-Fi"].waitForExistence(timeout: 5))
        snapshot("store-2-saved", app)
        open("History", in: app)
        sleep(1)
        snapshot("store-3-history", app)
        open("Settings", in: app)
        sleep(1)
        snapshot("store-4-settings", app)
    }

    /// The purchase screen App Review asks for, with the price from Apple.
    @MainActor
    func testStorePurchaseScreenshot() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["STORE_SCREENSHOTS"] == "1")
        let (app, _) = launch()
        open("History", in: app)
        app.buttons["See WordPass Pro"].tap()
        _ = app.buttons["buy"].waitForExistence(timeout: 30)
        snapshot("store-5-pro", app)
    }
}
