import XCTest

// MARK: - SettingsUITests
//
// All tests except testSignInButtonVisibleWhenSignedOut have moved to
// HomeFeedAndSettingsUITests.swift (combined with HomeFeedNoDuplicatesUITests
// for a single shared app launch).
//
// testSignInButtonVisibleWhenSignedOut is kept here because it deliberately
// terminates and re-launches the app with --uitesting-sign-out and cannot
// share state with other tests.

final class SettingsUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += ["--uitesting", "--uitesting-reset-settings"]
        app.launch()
    }

    override func tearDownWithError() throws {
        app = nil
    }

    func testSignInButtonVisibleWhenSignedOut() throws {
        app.terminate()
        app = XCUIApplication()
        app.launchArguments = ["--uitesting", "--uitesting-reset-settings", "--uitesting-sign-out"]
        app.launch()
        UITestHelpers.tapTab(named: "Settings", in: app)
        let signInPredicate = NSPredicate(
            format: "identifier == 'settings.signInButton' OR label == 'Sign in with Google'")
        let signInEl = app.descendants(matching: .any).matching(signInPredicate).firstMatch
        XCTAssertTrue(
            signInEl.waitForExistence(timeout: 5),
            "'Sign in with Google' button must be visible when the session is cleared via --uitesting-sign-out")
    }
}
// MARK: - PINKeypadUITests (#10)

/// The PIN sheet's title, steps and keys, and the #3 regression: Reset All Settings restores general preferences
/// while the existing PIN keeps locking Settings.
final class PINKeypadUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        // Reset settings, so every run starts with no PIN.
        app.launchArguments += ["--uitesting", "--uitesting-reset-settings"]
        app.launch()
    }

    override func tearDownWithError() throws {
        // These tests set a PIN; relaunching with the reset flag removes the stored settings, so no later suite is
        // locked.
        app?.terminate()
        let cleanup = XCUIApplication()
        cleanup.launchArguments += ["--uitesting", "--uitesting-reset-settings"]
        cleanup.launch()
        _ = cleanup.tabBars.firstMatch.waitForExistence(timeout: 10)
        cleanup.terminate()
        app = nil
    }

    private var form: XCUIElement { app.collectionViews.firstMatch }

    private func tapWhenReady(
        _ element: XCUIElement,
        _ message: String = "",
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard element.waitForExistence(timeout: 5) else {
            XCTFail("Not found: \(message)", file: file, line: line)
            return
        }
        element.tap()
    }

    private func enter(_ pin: String) {
        for digit in pin {
            tapWhenReady(app.buttons["pinKeypad.digit\(digit)"].firstMatch, "Key \(digit)")
        }
    }

    private func stepLabel() -> String {
        let step = app.staticTexts["pinKeypad.step"].firstMatch
        XCTAssertTrue(step.waitForExistence(timeout: 5), "Step label")
        return step.label
    }

    func testSetPINStepsKeysAndResetKeepsTheLock() {
        UITestHelpers.tapTab(named: "Settings", in: app)
        let setPIN = form.buttons["settings.setPINButton"]
        UITestHelpers.scrollUntilVisible(setPIN, in: form)
        XCTAssertTrue(setPIN.waitForExistence(timeout: 5), "No PIN after a settings reset")
        setPIN.tap()

        // Sheet title, step 1, keys.
        XCTAssertTrue(app.navigationBars["Set PIN"].waitForExistence(timeout: 5), "The sheet is titled Set PIN")
        XCTAssertEqual(stepLabel(), "Step 1 of 2")
        let five = app.buttons["pinKeypad.digit5"].firstMatch
        XCTAssertTrue(five.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(five.frame.width, 72)
        XCTAssertGreaterThanOrEqual(five.frame.height, 72)
        let delete = app.buttons["pinKeypad.delete"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        XCTAssertEqual(delete.label, "Delete")

        enter("1234")
        XCTAssertTrue(app.staticTexts["Confirm New PIN"].waitForExistence(timeout: 5))
        XCTAssertEqual(stepLabel(), "Step 2 of 2")
        enter("1234")
        XCTAssertTrue(app.navigationBars["Set PIN"].waitForNonExistence(timeout: 5), "The sheet closes")

        // A general preference to reset.
        let hideShorts = form.switches["settings.hideShortsToggle"]
        var swipes = 0
        while !hideShorts.isHittable && swipes < 12 {
            form.swipeDown()
            swipes += 1
        }
        XCTAssertTrue(hideShorts.waitForExistence(timeout: 5))
        if hideShorts.value as? String == "0" {
            hideShorts.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
        }
        XCTAssertEqual(hideShorts.value as? String, "1")

        // Reset All Settings.
        let reset = form.buttons["settings.resetAllButton"]
        UITestHelpers.scrollUntilVisible(reset, in: form)
        tapWhenReady(reset)
        tapWhenReady(app.buttons["settings.resetAllConfirmButton"].firstMatch)

        // The PIN stays: Change PIN is still offered.
        let changePIN = form.buttons["settings.changePINButton"]
        UITestHelpers.scrollUntilVisible(changePIN, in: form)
        XCTAssertTrue(changePIN.waitForExistence(timeout: 5), "Reset keeps the PIN")

        // And it still locks Settings on the next visit.
        UITestHelpers.tapTab(named: "Home", in: app)
        UITestHelpers.tapTab(named: "Settings", in: app)
        let lock = app.descendants(matching: .any)["settingsPINLock"].firstMatch
        XCTAssertTrue(lock.waitForExistence(timeout: 5), "The PIN still governs Settings after a reset")
        XCTAssertFalse(app.staticTexts["pinKeypad.step"].exists, "Unlocking is one screen, so no step label")
        // Two wrong attempts in a row (the same error both times), then the right PIN: the keypad clears each time.
        enter("0000")
        XCTAssertTrue(app.staticTexts["pinKeypad.errorMessage"].waitForExistence(timeout: 5))
        enter("0000")
        enter("1234")
        XCTAssertTrue(lock.waitForNonExistence(timeout: 5), "The PIN unlocks Settings")

        // The general preference went back to its default.
        swipes = 0
        while !hideShorts.exists && swipes < 12 {
            form.swipeDown()
            swipes += 1
        }
        UITestHelpers.scrollUntilVisible(hideShorts, in: form)
        XCTAssertEqual(hideShorts.value as? String, "0", "Reset restored Hide Shorts' default")
    }

    func testChangePINShowsThreeSteps() {
        UITestHelpers.tapTab(named: "Settings", in: app)
        let setPIN = form.buttons["settings.setPINButton"]
        UITestHelpers.scrollUntilVisible(setPIN, in: form)
        tapWhenReady(setPIN)
        enter("1234")
        XCTAssertTrue(app.staticTexts["Confirm New PIN"].waitForExistence(timeout: 5))
        enter("1234")
        XCTAssertTrue(app.navigationBars["Set PIN"].waitForNonExistence(timeout: 5))

        let changePIN = form.buttons["settings.changePINButton"]
        UITestHelpers.scrollUntilVisible(changePIN, in: form)
        tapWhenReady(changePIN)
        XCTAssertTrue(app.navigationBars["Change PIN"].waitForExistence(timeout: 5))
        XCTAssertEqual(stepLabel(), "Step 1 of 3")
        enter("1234")
        XCTAssertTrue(app.staticTexts["Enter New PIN"].waitForExistence(timeout: 5))
        XCTAssertEqual(stepLabel(), "Step 2 of 3")
        enter("5678")
        XCTAssertTrue(app.staticTexts["Confirm New PIN"].waitForExistence(timeout: 5))
        XCTAssertEqual(stepLabel(), "Step 3 of 3")
        tapWhenReady(app.navigationBars["Change PIN"].buttons["Cancel"])
        XCTAssertTrue(app.navigationBars["Change PIN"].waitForNonExistence(timeout: 5))
    }
}
