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

    /// #11: opening a Settings sub-page and coming back keeps the visit unlocked; leaving the tab locks it.
    func testSubPagesKeepTheVisitUnlocked() {
        UITestHelpers.tapTab(named: "Settings", in: app)
        let setPIN = form.buttons["settings.setPINButton"]
        UITestHelpers.scrollUntilVisible(setPIN, in: form)
        tapWhenReady(setPIN)
        enter("1234")
        XCTAssertTrue(app.staticTexts["Confirm New PIN"].waitForExistence(timeout: 5))
        enter("1234")
        XCTAssertTrue(app.navigationBars["Set PIN"].waitForNonExistence(timeout: 5))

        let lock = app.descendants(matching: .any)["settingsPINLock"].firstMatch
        var swipes = 0
        let layout = form.buttons["settings.layoutLink"]
        while !layout.isHittable && swipes < 8 {
            form.swipeDown()
            swipes += 1
        }
        tapWhenReady(layout)
        XCTAssertTrue(app.navigationBars["Layout"].waitForExistence(timeout: 5))
        app.navigationBars["Layout"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        XCTAssertFalse(lock.exists, "Coming back from a sub-page does not ask for the PIN again")

        // Leave the tab while a sub-page is open: coming back shows the lock, not the sub-page.
        tapWhenReady(layout)
        XCTAssertTrue(app.navigationBars["Layout"].waitForExistence(timeout: 5))
        UITestHelpers.tapTab(named: "Home", in: app)
        UITestHelpers.tapTab(named: "Settings", in: app)
        XCTAssertTrue(lock.waitForExistence(timeout: 5), "Leaving the Settings tab locks it, open sub-page included")
        XCTAssertFalse(app.collectionViews.switches.firstMatch.exists, "No Settings control is reachable")
        enter("1234")
        XCTAssertTrue(lock.waitForNonExistence(timeout: 5), "The PIN unlocks the visit")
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

// MARK: - Settings restructure (#11)

final class SettingsRestructureUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        // Guest, default settings.
        app.launchArguments += ["--uitesting", "--uitesting-reset-settings", "--uitesting-sign-out"]
        app.launch()
        UITestHelpers.tapTab(named: "Settings", in: app)
    }

    override func tearDownWithError() throws {
        app = nil
    }

    private var form: XCUIElement { app.collectionViews.firstMatch }

    private func open(_ identifier: String, title: String) {
        let link = form.buttons[identifier]
        UITestHelpers.scrollUntilVisible(link, in: form)
        XCTAssertTrue(link.waitForExistence(timeout: 5), identifier)
        link.tap()
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5), "\(title) page")
    }

    func testRootIsGrouped() {
        for header in ["Account", "Appearance", "Feed", "SponsorBlock", "Privacy", "About", "Danger Zone"] {
            let text = form.staticTexts[header].firstMatch
            UITestHelpers.scrollUntilVisible(text, in: form)
            XCTAssertTrue(text.waitForExistence(timeout: 5), "\(header) group")
        }
        // Category pickers moved to the SponsorBlock page.
        XCTAssertFalse(form.buttons["settings.sponsorBlock.sponsor"].exists)
    }

    func testAccentColorIsAPushedListWithACheckmark() {
        open("settings.accentColorLink", title: "Accent Color")
        let system = app.buttons["settings.accent.system"]
        XCTAssertTrue(system.waitForExistence(timeout: 5))
        // The list is lazy: scroll to the last option rather than counting rows.
        let pink = app.buttons["settings.accent.pink"]
        UITestHelpers.scrollUntilVisible(pink, in: app.collectionViews.firstMatch)
        XCTAssertTrue(pink.waitForExistence(timeout: 5), "Every accent option is listed, through Pink")
        var swipes = 0
        while !system.isHittable && swipes < 4 {
            app.collectionViews.firstMatch.swipeDown()
            swipes += 1
        }
        XCTAssertTrue(system.isSelected, "Default is selected after a reset")
        XCTAssertEqual(system.label, "Default")

        let yellow = app.buttons["settings.accent.yellow"]
        UITestHelpers.scrollUntilVisible(yellow, in: app.collectionViews.firstMatch)
        XCTAssertTrue(yellow.waitForExistence(timeout: 5))
        yellow.tap()
        XCTAssertTrue(yellow.isSelected)
        XCTAssertFalse(system.isSelected)

        app.navigationBars["Accent Color"].buttons.firstMatch.tap()
        let link = form.buttons["settings.accentColorLink"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        XCTAssertTrue(link.label.contains("Yellow"), "The root row shows the choice: \(link.label)")
    }

    func testSponsorBlockPageRenamesActions() {
        let segments = form.buttons["settings.sponsorBlockSegmentsLink"]
        UITestHelpers.scrollUntilVisible(segments, in: form)
        XCTAssertTrue(segments.waitForExistence(timeout: 5))
        XCTAssertTrue(segments.label.contains("2 skipped, 4 with a skip button"), segments.label)
        segments.tap()
        XCTAssertTrue(app.navigationBars["SponsorBlock"].waitForExistence(timeout: 5))
        let intro = app.buttons["settings.sponsorBlock.intro"].firstMatch
        XCTAssertTrue(intro.waitForExistence(timeout: 5))
        XCTAssertTrue(intro.label.contains("Show skip button"), intro.label)
        let outro = app.buttons["settings.sponsorBlock.outro"].firstMatch
        XCTAssertTrue(outro.label.contains("Play through"), outro.label)
    }

    /// Guests: Recommended is listed as visible and locked; hiding History removes its Home chip.
    func testVisibleSectionsMatchHomeForGuests() {
        open("settings.visibleSectionsLink", title: "Visible Sections")
        let recommended = app.descendants(matching: .any)["sections.visible.recommended"].firstMatch
        XCTAssertTrue(recommended.waitForExistence(timeout: 5), "Recommended is listed as visible, as on Home")
        XCTAssertFalse(app.buttons["sections.hide.recommended"].exists, "Guests cannot hide Recommended")
        XCTAssertTrue(app.staticTexts["Always shown while signed out"].exists)

        let hideHistory = app.buttons["sections.hide.history"]
        XCTAssertTrue(hideHistory.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(hideHistory.frame.width, 44)
        XCTAssertGreaterThanOrEqual(hideHistory.frame.height, 44)
        hideHistory.tap()
        XCTAssertTrue(app.buttons["sections.show.history"].waitForExistence(timeout: 5))

        // Edit shows drag handles; Done ends editing.
        let edit = app.buttons["sections.editButton"]
        XCTAssertEqual(edit.label, "Edit")
        edit.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["sections.hide.subscriptions"].exists, "Editing hides the remove buttons")
        app.buttons["sections.editButton"].tap()

        UITestHelpers.tapTab(named: "Home", in: app)
        let chipBar = app.scrollViews["home.chipBar"].firstMatch
        XCTAssertTrue(chipBar.waitForExistence(timeout: 10), "Home chip bar")
        XCTAssertTrue(chipBar.buttons["Recommended"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(chipBar.buttons["History"].exists, "A hidden section has no Home chip")
    }
}
