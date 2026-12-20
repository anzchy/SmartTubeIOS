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

// MARK: - AccessibilityAuditUITests (#14)
//
// `performAccessibilityAudit()` (iOS 17+) on each main screen at the default text size and at the largest
// accessibility size (AX-XXXL). Every issue is either a defect in our UI (the test fails) or a documented
// system/third-party issue or a listed known defect (see `classify`); there is no blanket ignore.

#if os(iOS)
final class AccessibilityAuditUITests: XCTestCase {

    /// While true the audit only records issues (attached as text) and never fails; used to collect a triage list.
    private static let reportOnly = false

    private static let axSize = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    private static let nativePlayer = [
        "--uitesting-disable-tos-player-on-ios", "--uitesting-deeplink-video=dQw4w9WgXcQ", "--uitesting-show-controls",
    ]

    private var app: XCUIApplication!
    private var report = ""

    override func setUpWithError() throws {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
        let attachment = XCTAttachment(string: report)
        attachment.name = "audit-issues"
        attachment.lifetime = .keepAlways
        add(attachment)
        app?.terminate()
        app = nil
    }

    // MARK: Helpers

    private func launch(_ extra: [String], ax: Bool) {
        app?.terminate()
        app = XCUIApplication()
        app.launchArguments += ["--uitesting", "--uitesting-reset-settings", "--uitesting-sign-out"] + extra
        if ax { app.launchArguments += Self.axSize }
        app.launch()
    }

    /// The player shows the video id until metadata arrives; audit the loaded layout when the network allows.
    private func waitForPlayerMetadata() {
        let title = app.staticTexts["player.titleLabel"].firstMatch
        let loaded = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label != 'dQw4w9WgXcQ' AND label != ''"), object: title)
        if XCTWaiter().wait(for: [loaded], timeout: 20) != .completed {
            report += "[player] metadata did not load in 20 s; audited the loading layout\n"
        }
    }

    private func audit(_ screen: String, ax: Bool) throws {
        let size = ax ? "AX" : "default"
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "\(screen)-\(size)"
        shot.lifetime = .keepAlways
        add(shot)
        let window = app.windows.firstMatch.frame
        let tabBar = app.tabBars.firstMatch.exists ? app.tabBars.firstMatch.frame : .zero
        try app.performAccessibilityAudit(for: .all) { [self] issue in
            let el = issue.element
            let verdict = Self.classify(issue, screen: screen, ax: ax, window: window, tabBar: tabBar)
            report +=
                "[\(screen) \(size)] \(verdict.map { "\($0.rawValue)" } ?? "DEFECT") type=\(issue.auditType.rawValue) "
                + "\(issue.compactDescription) | id=\(el?.identifier ?? "-") label=\(el?.label ?? "-") "
                + "frame=\(el?.frame ?? .zero)\n"
            return verdict != nil || Self.reportOnly
        }
    }

    enum Verdict: String {
        /// System or third-party content we cannot change; see the rule in `classify`.
        case nonDefect = "NON-DEFECT"
        /// A defect in our UI that is not fixed yet; listed in docs/verification/ios-sim-verification.md.
        case knownDefect = "KNOWN-DEFECT"
    }

    /// Triage of one audit issue; `nil` means a new, untriaged defect and fails the test. Every rule is narrow
    /// (a screen, an element or an audit type) and justified in docs/verification/ios-sim-verification.md.
    private static func classify(
        _ issue: XCUIAccessibilityAuditIssue, screen: String, ax: Bool, window: CGRect, tabBar: CGRect
    ) -> Verdict? {
        let type = issue.auditType
        let el = issue.element
        let frame = el?.frame ?? .zero
        let id = el?.identifier ?? ""
        let label = el?.label ?? ""
        // N1. YouTube embed DOM: the iframe's own controls and captions are third-party web content.
        if el?.elementType == .webView { return .nonDefect }
        // N2. Content scrolled beneath the system floating tab bar (Liquid Glass): the audit samples the glass.
        if type == .contrast, !tabBar.isEmpty, frame.intersects(tabBar) { return .nonDefect }
        // N3. Contrast or clipping reported without an element (status bar, tab bar glass, system chrome): there is
        // nothing to locate or fix; the screenshot is reviewed manually.
        if el == nil || (frame == .zero && id.isEmpty && label.isEmpty), type == .contrast || type == .textClipped {
            return .nonDefect
        }
        // N3b. Section headers of the grouped Settings form are system styled (secondary label on grouped background).
        if screen == "settings-root", type == .contrast, el?.elementType == .staticText, frame.width == 370 {
            return .nonDefect
        }
        // N4. The audit's Dynamic Type probe reports false positives for text-style fonts at the default size;
        // the AX-XXXL run of the same screen is unfiltered and proves the text scales.
        if type == .dynamicType, !ax { return .nonDefect }
        // N5. Single-line UITextField in the search bar: the audit flags every UITextField; at AX-XXXL it grows to 64 pt.
        if type == .textClipped, id == "search.bar" { return .nonDefect }
        // N6. Chip partly under the trailing fade mask of the Home chip bar (it extends beyond the screen edge).
        if type == .contrast, frame.maxX > window.maxX { return .nonDefect }
        // N7. Primary pill: white on near-black by design token (AppColor), the audit misreads the pill background.
        if type == .contrast, id == "emptyState.findChannels" { return .nonDefect }
        // N8. Landscape title and channel name are capped at xxxLarge and single line by design (OptionalTextSizeCap, #13).
        if screen == "native-landscape", id == "player.titleLabel" || id == "player.channelName",
            type == .dynamicType || type == .textClipped
        {
            return .nonDefect
        }
        // N9. The channel name is a plain button that is disabled (dimmed by the system) when the deep-linked video
        // has no channel id; disabled controls are exempt from the contrast requirement.
        if type == .contrast, id == "player.channelName" { return .nonDefect }
        // K1. tosPlayer.stateLabel is an invisible (clear) test hook that VoiceOver still reads.
        if id == "tosPlayer.stateLabel" { return .knownDefect }
        // K2. Native player at AX-XXXL: quick-access chips truncate to an ellipsis and run off the screen, the
        // landscape rail overflows; the player does not scroll.
        if screen.hasPrefix("native-"), ax, type == .textClipped || type == .contrast { return .knownDefect }
        // N10. Dimmed inactive controls (CC without caption tracks, Auto quality while the stream loads): WCAG 1.4.3
        // exempts inactive components.
        if type == .contrast, screen.hasPrefix("native-") || screen.hasPrefix("tos-"), label == "Auto" || label == "CC"
        {
            return .nonDefect
        }
        // K3. Fixed-height single-line pills and labels in the native player truncate at larger sizes.
        if screen.hasPrefix("native-"), type == .textClipped { return .knownDefect }
        // K4. Contrast of the grey play glyph on a placeholder thumbnail and of secondary labels.
        if type == .contrast,
            screen == "home" || screen == "channel" || screen == "settings-layout" || screen == "library"
        {
            return .knownDefect
        }
        return nil
    }

    // MARK: Tests

    func testHome() throws {
        for ax in [false, true] {
            launch([], ax: ax)
            _ = app.scrollViews["home.chipBar"].waitForExistence(timeout: 10)
            _ = app.otherElements["emptyState"].firstMatch.waitForExistence(timeout: 10)
            try audit("home", ax: ax)
        }
    }

    func testSearchEmptyAndResults() throws {
        for ax in [false, true] {
            launch([], ax: ax)
            UITestHelpers.tapTab(named: "Search", in: app)
            XCTAssertTrue(app.textFields["search.bar"].waitForExistence(timeout: 10))
            try audit("search-empty", ax: ax)
            let field = app.textFields["search.bar"]
            field.tap()
            field.typeText("swift programming\n")
            if UITestHelpers.waitForVideoCards(in: app, timeout: 25) != nil {
                try audit("search-results", ax: ax)
            } else {
                report += "[search-results] SKIPPED: no results (network)\n"
            }
        }
    }

    func testLibrary() throws {
        for ax in [false, true] {
            launch([], ax: ax)
            UITestHelpers.tapTab(named: "Library", in: app)
            XCTAssertTrue(app.buttons["emptyState.findChannels"].waitForExistence(timeout: 10))
            try audit("library", ax: ax)
        }
    }

    func testChannel() throws {
        for ax in [false, true] {
            launch(["--uitesting-deeplink-channel=UCBcRF18a7Qf58cCRy5xuWwQ"], ax: ax)
            let header = app.descendants(matching: .any)["channel.header"].firstMatch
            guard header.waitForExistence(timeout: 30) else {
                report += "[channel] SKIPPED: channel did not load (network)\n"
                try captureAndSkip("Channel did not load", in: app)
            }
            try audit("channel", ax: ax)
        }
    }

    func testSettingsRootAndSubPage() throws {
        for ax in [false, true] {
            launch([], ax: ax)
            UITestHelpers.tapTab(named: "Settings", in: app)
            XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
            try audit("settings-root", ax: ax)
            let link = app.buttons["settings.layoutLink"].firstMatch
            UITestHelpers.scrollUntilVisible(link, in: app.collectionViews.firstMatch)
            link.tap()
            XCTAssertTrue(app.navigationBars["Layout"].waitForExistence(timeout: 5))
            try audit("settings-layout", ax: ax)
        }
    }

    func testNativePlayerPortrait() throws {
        for ax in [false, true] {
            launch(Self.nativePlayer, ax: ax)
            guard app.buttons["player.moreButton"].firstMatch.waitForExistence(timeout: 30) else {
                try captureAndSkip("Native player did not open (network)", in: app)
            }
            waitForPlayerMetadata()
            try audit("native-portrait", ax: ax)
        }
    }

    func testNativePlayerLandscape() throws {
        for ax in [false, true] {
            launch(Self.nativePlayer, ax: ax)
            guard app.buttons["player.orientationButton"].firstMatch.waitForExistence(timeout: 30) else {
                try captureAndSkip("Native player did not open (network)", in: app)
            }
            app.buttons["player.orientationButton"].firstMatch.tap()
            XCTAssertTrue(app.buttons["player.returnToListButton"].firstMatch.waitForExistence(timeout: 15))
            waitForPlayerMetadata()
            try audit("native-landscape", ax: ax)
        }
    }

    func testTOSPlayerPortrait() throws {
        for ax in [false, true] {
            launch(
                [
                    "--uitesting-enable-tos-player-on-ios", "--uitesting-deeplink-video=dQw4w9WgXcQ",
                    "--uitesting-show-controls",
                ],
                ax: ax)
            guard app.buttons["tosPlayer.backButton"].firstMatch.waitForExistence(timeout: 30) else {
                try captureAndSkip("TOS player did not open (network)", in: app)
            }
            _ = app.webViews.firstMatch.waitForExistence(timeout: 10)
            try audit("tos-portrait", ax: ax)
        }
    }
}

// MARK: - TabBarHitMapUITests (#12)
//
// Taps a grid of points across the tab bar (and the mini player when shown) and records which tab each point
// selects. Every tab's selecting region must be at least 44 pt wide and tall, with no dead or wrong-tab zones.

final class TabBarHitMapUITests: XCTestCase {

    private var app: XCUIApplication!
    private var sweepLog = ""

    override func setUpWithError() throws {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launchArguments += ["--uitesting", "--uitesting-reset-settings", "--uitesting-sign-out"]
    }

    override func tearDownWithError() throws {
        let log = XCTAttachment(string: sweepLog)
        log.name = "sweep-log"
        log.lifetime = .keepAlways
        add(log)
        app?.terminate()
        app = nil
    }

    private struct Sample {
        let x: CGFloat
        let y: CGFloat
        let expected: String
        let baseline: String
        let selected: String?
    }

    private var tabNames: [String] { app.tabBars.firstMatch.buttons.allElementsBoundByIndex.map(\.label) }

    private func abbreviation(_ name: String?) -> String { name.map { String($0.prefix(2)) } ?? "??" }

    /// The selected tab, waiting briefly for the selection to settle after a tap.
    private func selectedTab() -> String? {
        let selected = app.tabBars.firstMatch.buttons.matching(NSPredicate(format: "isSelected == true")).firstMatch
        return selected.waitForExistence(timeout: 1) ? selected.label : nil
    }

    private func tap(x: CGFloat, y: CGFloat) {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)).tap()
    }

    /// Runs the grid inside the tab buttons' vertical span, returning the samples and attaching a text map.
    private func measure(label: String) -> [Sample] {
        let bar = app.tabBars.firstMatch
        let buttons = bar.buttons.allElementsBoundByIndex.map { (name: $0.label, frame: $0.frame) }
        let barFrame = bar.frame
        let top = buttons.map(\.frame.minY).min() ?? barFrame.minY
        let bottom = buttons.map(\.frame.maxY).max() ?? barFrame.maxY
        var samples: [Sample] = []
        let step: CGFloat = 12
        let ys: [CGFloat] = [0.15, 0.5, 0.85].map { top + (bottom - top) * $0 }
        for y in ys {
            var x = (buttons.map(\.frame.minX).min() ?? 0) + 1
            let end = (buttons.map(\.frame.maxX).max() ?? barFrame.maxX) - 1
            while x < end {
                // Overlapping frames: the tab whose centre is nearest owns the point.
                let owner = buttons.min(by: { abs($0.frame.midX - x) < abs($1.frame.midX - x) })?.name ?? "none"
                // Start from a tab other than the expected one so a dead zone cannot look like a hit.
                let start = buttons.first(where: { $0.name != owner })?.name ?? ""
                app.tabBars.buttons[start].firstMatch.tap()
                tap(x: x, y: y)
                samples.append(Sample(x: x, y: y, expected: owner, baseline: start, selected: selectedTab()))
                x += step
            }
        }
        var text = "tab bar \(label) frame=\(barFrame) buttons=\(buttons.map { "\($0.name)=\($0.frame)" })\n"
        text += "x: " + (samples.filter { $0.y == ys[0] }).map { String(Int($0.x)) }.joined(separator: " ") + "\n"
        for y in ys {
            let row = samples.filter { $0.y == y }
            text += String(format: "y=%.0f: ", y)
            text += row.map { abbreviation($0.selected) + ($0.selected == $0.expected ? "" : "!") }.joined(
                separator: " ")
            text += "\n"
        }
        let attachment = XCTAttachment(string: text)
        attachment.name = "hitmap-\(label)"
        attachment.lifetime = .keepAlways
        add(attachment)
        NSLog("HITMAP %@", text)
        return samples
    }

    /// Vertical sweep through the tab's centre, from the top of its button to just below the capsule, 4 pt apart.
    /// Starts at the button's top edge: a tap above the bar would land on the feed behind it.
    private func verticalExtent(of name: String) -> (CGFloat, CGFloat) {
        let buttons = app.tabBars.firstMatch.buttons.allElementsBoundByIndex.map { (name: $0.label, frame: $0.frame) }
        guard let target = buttons.first(where: { $0.name == name }),
            let other = buttons.first(where: { $0.name != name })
        else { return (0, 0) }
        var hits: [CGFloat] = []
        var y = target.frame.minY
        while y <= target.frame.maxY + 2 {
            app.tabBars.buttons[other.name].firstMatch.tap()
            tap(x: target.frame.midX, y: y)
            let now = selectedTab()
            sweepLog += "\(name) y=\(Int(y)): \(now ?? "none")\n"
            if now == name { hits.append(y) }
            y += 4
        }
        return (hits.min() ?? 0, hits.max() ?? 0)
    }

    /// Widths from the grid; a point that leaves the baseline tab selected is a dead point.
    private func assertRegions(_ samples: [Sample]) {
        for name in tabNames {
            let hits = samples.filter { $0.selected == name && $0.baseline != name }
            guard let minX = hits.map(\.x).min(), let maxX = hits.map(\.x).max() else {
                XCTFail("\(name) has no hit region")
                continue
            }
            // Samples sit on a 12 pt grid; widen by one step for the sampling resolution.
            XCTAssertGreaterThanOrEqual(maxX - minX + 12, 44, "\(name) hit region is narrower than 44 pt")
            let attachment = XCTAttachment(string: "\(name): x \(minX)...\(maxX)")
            attachment.name = "hitregion-\(name)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        // A point that selects a tab whose accessibility frame does not contain it (and not the starting tab) is a
        // wrong-tab zone. Neighbouring frames overlap by about 13 pt, so either neighbour is right there.
        let frames = Dictionary(
            uniqueKeysWithValues: app.tabBars.firstMatch.buttons.allElementsBoundByIndex.map { ($0.label, $0.frame) })
        let wrong = samples.filter {
            guard let selected = $0.selected, selected != $0.baseline else { return false }
            return !(frames[selected]?.insetBy(dx: -1, dy: 0).contains(CGPoint(x: $0.x, y: $0.y)) ?? false)
        }
        XCTAssertTrue(
            wrong.isEmpty,
            "Wrong-tab points: "
                + wrong.map { "(\(Int($0.x)),\(Int($0.y)) -> \($0.selected ?? "none"))" }.joined(separator: " "))
        // Dead points (nothing selected: the starting tab stayed). Inside the capsule these are the #12 finding; see
        // docs/verification/ios-sim-verification.md. Non-strict, so the test starts passing silently once fixed.
        let dead = samples.filter { $0.selected == $0.baseline && $0.expected != $0.baseline }
        XCTExpectFailure("#12: dead zones inside the tab bar capsule (see the verification report)", strict: false) {
            XCTAssertTrue(
                dead.isEmpty, "Dead points: " + dead.map { "(\(Int($0.x)),\(Int($0.y)))" }.joined(separator: " "))
        }
    }

    func testTabBarHitMapWithoutMiniPlayer() throws {
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 15))
        assertRegions(measure(label: "no-miniplayer"))
    }

    /// Vertical extent of each tab's hit region, swept through the centre of its button.
    func testTabBarVerticalHitExtent() throws {
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 15))
        for name in tabNames {
            let (lo, hi) = verticalExtent(of: name)
            let attachment = XCTAttachment(string: "\(name): y \(lo)...\(hi) (height \(hi - lo + 4))")
            attachment.name = "hitregion-vertical-\(name)"
            attachment.lifetime = .keepAlways
            add(attachment)
            XCTExpectFailure(
                "#12: Search and Library lose their bottom strip (see the verification report)", strict: false
            ) {
                XCTAssertGreaterThanOrEqual(hi - lo + 4, 44, "\(name) hit region is shorter than 44 pt (\(lo)...\(hi))")
            }
        }
    }

    func testTabBarHitMapWithMiniPlayer() throws {
        app.launchArguments += ["--uitesting-disable-tos-player-on-ios", "--uitesting-deeplink-video=dQw4w9WgXcQ"]
        app.launch()
        let back = app.buttons["player.backButton"].firstMatch
        guard back.waitForExistence(timeout: 30) else {
            try captureAndSkip("Native player did not open (network)", in: app)
        }
        back.tap()
        guard app.otherElements["miniPlayer.bar"].firstMatch.waitForExistence(timeout: 10) else {
            try captureAndSkip("Mini player did not appear", in: app)
        }
        let mini = app.otherElements["miniPlayer.bar"].firstMatch.frame
        let buttonsTop = app.tabBars.firstMatch.buttons.allElementsBoundByIndex.map(\.frame.minY).min() ?? 0
        XCTAssertLessThanOrEqual(mini.maxY, buttonsTop + 1, "The mini player must sit above the tab buttons")
        let attachment = XCTAttachment(string: "miniPlayer.bar frame=\(mini) tab buttons top=\(buttonsTop)")
        attachment.name = "hitregion-miniplayer"
        attachment.lifetime = .keepAlways
        add(attachment)
        assertRegions(measure(label: "miniplayer"))
    }
}
#endif
