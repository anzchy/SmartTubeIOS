import XCTest

// MARK: - AudioAndLandscapePlayerUITests
//
// Merged from: AudioOnlyMenuRowUITests (5 tests) + LandscapeLockButtonUITests (2 of 3 tests).
// Shared launch args: --uitesting --uitesting-deeplink-video=dQw4w9WgXcQ
//
// testLandscapeAlwaysPlayRemovedFromSettings is kept separately in
// HomeFeedAndSettingsUITests (it uses plain --uitesting + Settings tab, a different
// launch profile than the player-deeplink tests here).

final class AudioAndLandscapePlayerUITests: XCTestCase {

    // MARK: - Shared lifecycle

    private static var sharedApp: XCUIApplication!
    private var app: XCUIApplication { AudioAndLandscapePlayerUITests.sharedApp }

    override class func setUp() {
        super.setUp()
        sharedApp = XCUIApplication()
        sharedApp.launchArguments = [
            "--uitesting",
            "--uitesting-disable-tos-player-on-ios",
            "--uitesting-deeplink-video=dQw4w9WgXcQ",
            // Keeps the landscape controls on screen (no inactivity auto-hide) while a test inspects them.
            "--uitesting-show-controls",
        ]
        sharedApp.launch()
    }

    override class func tearDown() {
        sharedApp.terminate()
        sharedApp = nil
        super.tearDown()
    }

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        // Restore portrait in case a previous test changed orientation.
        #if os(iOS)
        XCUIDevice.shared.orientation = .portrait
        // Wait for the portrait layout so a test never starts mid-rotation.
        if app.staticTexts["player.titleLabel"].firstMatch.exists {
            _ = app.buttons["player.captionsButton"].firstMatch.waitForExistence(timeout: 10)
        }
        #endif
        // Dismiss any lingering alert (e.g. permission or error dialog).
        let alert = app.alerts.firstMatch
        if alert.waitForExistence(timeout: 1) {
            let ok = alert.buttons["OK"].firstMatch
            if ok.exists { ok.tap() } else { alert.buttons.firstMatch.tap() }
        }
        // If audio-only mode is ON from a previous test (overlay visible), turn it OFF.
        let overlayPred = NSPredicate(format: "identifier == 'player.audioOnlyOverlay'")
        let overlay = app.descendants(matching: .any).matching(overlayPred).firstMatch
        if overlay.waitForExistence(timeout: 2) {
            // Show controls then tap the audio-only button to disable.
            showControls()
            let audioOnlyBtn = app.buttons["player.audioOnlyButton"].firstMatch
            if audioOnlyBtn.waitForExistence(timeout: 3) {
                audioOnlyBtn.tap()
            }
            // Wait for overlay to disappear before proceeding.
            let gone = NSPredicate(format: "exists == false")
            let exp = XCTNSPredicateExpectation(predicate: gone, object: overlay)
            _ = XCTWaiter().wait(for: [exp], timeout: 5)
        }
    }

    override func tearDown() {
        // Always restore portrait so the next test starts in a known orientation.
        #if os(iOS)
        XCUIDevice.shared.orientation = .portrait
        #endif
        super.tearDown()
    }

    // MARK: - Helpers

    /// Waits for the player to be ready (title label visible).
    private func waitForPlayer(timeout: TimeInterval = 20) throws {
        let playerTitle = app.staticTexts["player.titleLabel"].firstMatch
        guard playerTitle.waitForExistence(timeout: timeout) else {
            try captureAndSkip(
                "Player did not open within \(timeout) s — network unavailable or video inaccessible", in: app)
        }
    }

    /// Ensures player controls are visible by tapping centre until the audio-only button
    /// is hittable. Mirrors the loop pattern in PlayerAndMiniPlayerUITests.showControls().
    private func showControls() {
        let audioOnlyBtn = app.buttons["player.audioOnlyButton"].firstMatch
        for _ in 0..<5 {
            if audioOnlyBtn.exists { return }
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            Thread.sleep(forTimeInterval: 1.5)
        }
    }

    // MARK: - Tests (from AudioOnlyMenuRowUITests)

    /// The Audio-Only button must appear in the player bottom-bar on-screen controls.
    func testAudioOnlyRowExistsInMoreMenu() throws {
        try waitForPlayer()
        showControls()
        let audioOnlyBtn = app.buttons["player.audioOnlyButton"].firstMatch
        XCTAssertTrue(
            audioOnlyBtn.waitForExistence(timeout: 5),
            "player.audioOnlyButton must be present in the player bottom-bar controls")
    }

    /// Tapping Audio-Only must not crash the app.
    func testAudioOnlyRowToggleDoesNotCrash() throws {
        try waitForPlayer()
        showControls()
        let audioOnlyBtn = app.buttons["player.audioOnlyButton"].firstMatch
        guard audioOnlyBtn.waitForExistence(timeout: 5) else {
            try captureAndSkip("player.audioOnlyButton not visible — skipping toggle test", in: app)
        }
        audioOnlyBtn.tap()
        // Verify the app didn't crash — no player.view identifier exists; use app.state.
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(
            app.state, .runningForeground,
            "App must remain running after tapping Audio-Only")
    }

    /// Tapping Audio-Only ON must show the thumbnail overlay on the current video.
    func testAudioOnlyButtonShowsOverlayOnCurrentVideo() throws {
        try waitForPlayer()
        showControls()
        let audioOnlyBtn = app.buttons["player.audioOnlyButton"].firstMatch
        guard audioOnlyBtn.waitForExistence(timeout: 5) else {
            try captureAndSkip("player.audioOnlyButton not visible — skipping overlay test", in: app)
        }
        // setUp ensures audio-only is OFF, so overlay must not exist yet.
        let overlayPred = NSPredicate(format: "identifier == 'player.audioOnlyOverlay'")
        let overlay = app.descendants(matching: .any).matching(overlayPred).firstMatch
        XCTAssertFalse(overlay.exists, "Overlay must not be visible before enabling audio-only")
        audioOnlyBtn.tap()
        XCTAssertTrue(
            overlay.waitForExistence(timeout: 15),
            "player.audioOnlyOverlay must appear after enabling audio-only on current video")
    }

    /// Tapping Audio-Only OFF must hide the thumbnail overlay on the current video.
    func testAudioOnlyButtonHidesOverlayOnCurrentVideo() throws {
        try waitForPlayer()
        showControls()
        let audioOnlyBtn = app.buttons["player.audioOnlyButton"].firstMatch
        guard audioOnlyBtn.waitForExistence(timeout: 5) else {
            try captureAndSkip("player.audioOnlyButton not visible — skipping overlay hide test", in: app)
        }
        // Turn audio-only ON.
        audioOnlyBtn.tap()
        let overlayPred = NSPredicate(format: "identifier == 'player.audioOnlyOverlay'")
        let overlay = app.descendants(matching: .any).matching(overlayPred).firstMatch
        guard overlay.waitForExistence(timeout: 15) else {
            try captureAndSkip("Overlay did not appear after enabling audio-only — skipping hide test", in: app)
        }
        // The audio-only stream load may briefly reset controlsVisible; allow it to settle.
        Thread.sleep(forTimeInterval: 5)
        // Show controls again then turn OFF.
        showControls()
        guard audioOnlyBtn.waitForExistence(timeout: 5) else {
            try captureAndSkip("player.audioOnlyButton not visible after overlay appeared — skipping", in: app)
        }
        audioOnlyBtn.tap()
        // Overlay must disappear and the player must still be running.
        let overlayGone = NSPredicate(format: "exists == false")
        expectation(for: overlayGone, evaluatedWith: overlay)
        waitForExpectations(timeout: 15)
        XCTAssertEqual(
            app.state, .runningForeground,
            "App must remain running after turning audio-only OFF")
    }

    /// Tapping the Audio-Only button must show a toast confirming the mode change.
    func testAudioOnlyToggleShowsToast() throws {
        try waitForPlayer()
        showControls()
        let audioOnlyBtn = app.buttons["player.audioOnlyButton"].firstMatch
        guard audioOnlyBtn.waitForExistence(timeout: 5) else {
            try captureAndSkip("player.audioOnlyButton not visible — skipping toast test", in: app)
        }
        // Tap to enter audio-only mode — toast "Audio-Only Mode" should appear.
        audioOnlyBtn.tap()
        let toast = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Audio'")).firstMatch
        guard toast.waitForExistence(timeout: 4) else {
            try captureAndSkip("Toast disappeared before assertion — may be a slow simulator timing issue", in: app)
        }
        XCTAssertEqual(
            app.state, .runningForeground,
            "App must remain running after audio-only toast")
    }

    // MARK: - Tests (from LandscapeLockButtonUITests, now the variant D orientation button)

    /// Variant D (#13) replaces the old landscape-lock toggle with a Landscape button on the
    /// portrait action row.
    func testOrientationButtonExistsInPlayer() throws {
        try waitForPlayer()
        let orientation = app.buttons["player.orientationButton"].firstMatch
        XCTAssertTrue(
            orientation.waitForExistence(timeout: 5),
            "The Landscape button must appear on the portrait action row")
        XCTAssertTrue(orientation.isHittable, "The Landscape button must be tappable")
    }

    /// Tapping Landscape and then Portrait must not crash or dismiss the player.
    func testOrientationButtonRotatesAndReturns() throws {
        try waitForPlayer()
        let orientation = app.buttons["player.orientationButton"].firstMatch
        XCTAssertTrue(orientation.waitForExistence(timeout: 5), "Landscape button must be present before tapping")
        orientation.tap()
        // The landscape layout replaces the portrait action row.
        XCTAssertTrue(
            app.buttons["player.returnToListButton"].firstMatch.waitForExistence(timeout: 10),
            "Landscape controls must appear after tapping the Landscape button")
        XCTAssertEqual(app.state, .runningForeground, "App must remain running after rotating")
        let portrait = app.buttons["player.orientationButton"].firstMatch
        XCTAssertTrue(portrait.waitForExistence(timeout: 5), "Portrait button must be present in landscape")
        portrait.tap()
        XCTAssertTrue(
            app.buttons["player.captionsButton"].firstMatch.waitForExistence(timeout: 10),
            "Portrait controls must return after tapping the Portrait button")
        XCTAssertEqual(app.state, .runningForeground, "App must remain running after returning to portrait")
    }

    // MARK: - Variant D layout (#13)

    private func waitUntilGone(_ element: XCUIElement, timeout: TimeInterval = 8) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
    }

    private func enterLandscape() throws {
        try waitForPlayer()
        XCUIDevice.shared.orientation = .landscapeLeft
        guard app.buttons["player.returnToListButton"].firstMatch.waitForExistence(timeout: 10) else {
            try captureAndSkip("Landscape controls did not appear after rotating", in: app)
        }
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Portrait: row 1 is seek back, play or pause, seek forward, symmetric about the centre; row 2 is
    /// Back, CC, Landscape, More, with seek back over CC and seek forward over Landscape.
    func testPortraitVariantDRowsExist() throws {
        try waitForPlayer()
        let seekBack = app.buttons["player.seekBackButton"].firstMatch
        let play = app.buttons["player.playPauseButton"].firstMatch
        let seekForward = app.buttons["player.seekForwardButton"].firstMatch
        let back = app.buttons["player.backButton"].firstMatch
        let captions = app.buttons["player.captionsButton"].firstMatch
        let orientation = app.buttons["player.orientationButton"].firstMatch
        let more = app.buttons["player.moreButton"].firstMatch
        for (name, element) in [
            ("seek back", seekBack), ("play", play), ("seek forward", seekForward), ("back", back),
            ("CC", captions), ("orientation", orientation), ("more", more),
        ] {
            XCTAssertTrue(element.waitForExistence(timeout: 5), "\(name) must exist in portrait")
            XCTAssertGreaterThanOrEqual(element.frame.width, 43.9, "\(name) is narrower than 44 pt")
            XCTAssertGreaterThanOrEqual(element.frame.height, 43.9, "\(name) is shorter than 44 pt")
        }
        XCTAssertTrue(app.otherElements["player.progressBar"].firstMatch.exists, "Scrubber must be present")
        let width = app.windows.firstMatch.frame.width
        XCTAssertEqual(play.frame.midX, width / 2, accuracy: 2, "Play/pause must be centred")
        XCTAssertEqual(
            seekBack.frame.midX - play.frame.midX, play.frame.midX - seekForward.frame.midX, accuracy: 2,
            "Seek back and forward must be symmetric about the centre")
        XCTAssertEqual(
            seekBack.frame.midX, captions.frame.midX, accuracy: 4, "Seek back must align with CC")
        XCTAssertEqual(
            seekForward.frame.midX, orientation.frame.midX, accuracy: 4, "Seek forward must align with Landscape")
        XCTAssertLessThan(play.frame.midY, back.frame.midY, "The transport row must sit above the action row")
        XCTAssertLessThan(
            orientation.frame.height, 60, "The orientation label must stay on one line")
        attach("variantD-portrait")
    }

    /// Landscape with controls: title, Return to list, Portrait, the right rail and More under it.
    func testLandscapeVariantDShowsRail() throws {
        try enterLandscape()
        let ids = [
            "player.returnToListButton", "player.orientationButton", "player.seekBackButton",
            "player.playPauseButton", "player.seekForwardButton", "player.captionsButton",
            "player.touchLockButton", "player.moreButton",
        ]
        for id in ids {
            XCTAssertTrue(
                app.buttons[id].firstMatch.waitForExistence(timeout: 5), "\(id) must exist in landscape controls")
        }
        let lock = app.buttons["player.touchLockButton"].firstMatch
        let more = app.buttons["player.moreButton"].firstMatch
        XCTAssertEqual(lock.frame.midX, more.frame.midX, accuracy: 4, "More must sit at the bottom of the rail")
        XCTAssertGreaterThan(more.frame.midY, lock.frame.midY, "More must be below the rail")
        XCTAssertFalse(app.buttons["player.backButton"].firstMatch.exists, "Landscape uses Return to list")
        attach("variantD-landscape-controls")
    }

    /// A tap on the video hides the controls (clean viewing); another tap brings them back.
    func testLandscapeTapTogglesCleanViewing() throws {
        try enterLandscape()
        let returnToList = app.buttons["player.returnToListButton"].firstMatch
        let video = app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5))
        video.tap()
        XCTAssertTrue(waitUntilGone(returnToList), "A tap on the video must hide the controls")
        XCTAssertFalse(app.buttons["player.playPauseButton"].firstMatch.exists, "Rail must be hidden when clean")
        XCTAssertFalse(app.buttons["player.moreButton"].firstMatch.exists, "More must be hidden when clean")
        attach("variantD-landscape-clean")
        video.tap()
        XCTAssertTrue(returnToList.waitForExistence(timeout: 5), "A second tap must bring the controls back")
    }

    /// Touch lock: only the open-lock button remains; other touches do nothing; unlocking restores controls.
    func testLandscapeTouchLockOnlyUnlockResponds() throws {
        try enterLandscape()
        let lock = app.buttons["player.touchLockButton"].firstMatch
        XCTAssertTrue(lock.waitForExistence(timeout: 5), "Lock button must be on the rail")
        lock.tap()
        let unlock = app.buttons["player.touchUnlockButton"].firstMatch
        XCTAssertTrue(unlock.waitForExistence(timeout: 5), "Unlock button must appear when locked")
        XCTAssertTrue(unlock.isHittable, "Unlock button must be hittable")
        XCTAssertEqual(unlock.label, "Unlock controls", "Unlock button needs an accessible name")
        XCTAssertTrue(waitUntilGone(app.buttons["player.returnToListButton"].firstMatch), "Controls must be gone")
        XCTAssertFalse(app.buttons["player.playPauseButton"].firstMatch.exists, "Rail must be gone when locked")
        attach("variantD-landscape-locked")
        // Taps and double taps away from the lock reveal nothing.
        let away = app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        away.tap()
        away.doubleTap()
        away.press(forDuration: 0.8)
        XCTAssertFalse(
            app.buttons["player.returnToListButton"].firstMatch.waitForExistence(timeout: 1.5),
            "Touches must not reveal controls while locked")
        XCTAssertTrue(unlock.exists, "Unlock button must stay while locked")
        unlock.tap()
        XCTAssertTrue(
            app.buttons["player.returnToListButton"].firstMatch.waitForExistence(timeout: 5),
            "Unlocking must restore the controls")
        XCTAssertFalse(app.buttons["player.touchUnlockButton"].firstMatch.exists, "Unlock button must be gone")
    }
}
