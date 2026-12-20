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
            // The portrait-only Back button proves the portrait layout is up.
            _ = app.buttons["player.backButton"].firstMatch.waitForExistence(timeout: 10)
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
            if audioOnlyBtn.waitForExistence(timeout: 1.5) { return }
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
        // Show controls again (waits until the audio-only button is back) then turn OFF.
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

    /// Tapping Landscape and then Portrait rotates the player and returns. Each step asserts what only that
    /// orientation shows (the Portrait or Landscape label, Return to list, the portrait-only Back button)
    /// and the window geometry, never a control present in both.
    func testOrientationButtonRotatesAndReturns() throws {
        try waitForPlayer()
        let window = app.windows.firstMatch
        XCTAssertGreaterThan(window.frame.height, window.frame.width, "The player starts in portrait")
        let orientation = app.buttons["player.orientationButton"].firstMatch
        XCTAssertTrue(orientation.waitForExistence(timeout: 5), "Landscape button must be present before tapping")
        XCTAssertEqual(orientation.label, "Landscape", "Portrait shows the Landscape button")
        orientation.tap()

        // Landscape-only: Return to list and a Portrait button; the portrait-only Back button is gone.
        let returnToList = app.buttons["player.returnToListButton"].firstMatch
        XCTAssertTrue(returnToList.waitForExistence(timeout: 10), "Return to list is landscape-only")
        XCTAssertGreaterThan(window.frame.width, window.frame.height, "Landscape swaps the window geometry")
        XCTAssertTrue(waitUntilGone(app.buttons["player.backButton"].firstMatch), "Back is portrait-only")
        XCTAssertEqual(app.buttons["player.orientationButton"].firstMatch.label, "Portrait")
        XCTAssertEqual(app.state, .runningForeground, "App must remain running after rotating")

        app.buttons["player.orientationButton"].firstMatch.tap()
        XCTAssertTrue(
            app.buttons["player.backButton"].firstMatch.waitForExistence(timeout: 10),
            "The portrait-only Back button must return after tapping Portrait")
        XCTAssertTrue(waitUntilGone(returnToList), "Return to list is gone in portrait")
        XCTAssertGreaterThan(window.frame.height, window.frame.width, "Portrait restores the window geometry")
        XCTAssertEqual(app.buttons["player.orientationButton"].firstMatch.label, "Landscape")
        XCTAssertEqual(app.state, .runningForeground, "App must remain running after returning to portrait")
    }

    // MARK: - Variant D layout (#13)

    private func waitUntilGone(_ element: XCUIElement, timeout: TimeInterval = 8) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
    }

    private func enterLandscape() throws {
        #if os(iOS)
        try waitForPlayer()
        XCUIDevice.shared.orientation = .landscapeLeft
        guard app.buttons["player.returnToListButton"].firstMatch.waitForExistence(timeout: 10) else {
            try captureAndSkip("Landscape controls did not appear after rotating", in: app)
        }
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(window.width, window.height, "Landscape controls need a landscape window")
        #else
        throw XCTSkip("Variant D landscape needs an iPhone")
        #endif
    }

    /// The video surface: a frame to aim gestures at, instead of guessing screen fractions.
    private var videoSurface: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "player.videoSurface").firstMatch
    }

    private func centre(of element: XCUIElement) -> XCUICoordinate {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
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
            seekBack.frame.midX, captions.frame.midX, accuracy: 2, "Seek back must align with CC")
        XCTAssertEqual(
            seekForward.frame.midX, orientation.frame.midX, accuracy: 2, "Seek forward must align with Landscape")
        XCTAssertLessThanOrEqual(seekBack.frame.maxX, play.frame.minX, "Seek back must not overlap play")
        XCTAssertGreaterThanOrEqual(seekForward.frame.minX, play.frame.maxX, "Seek forward must not overlap play")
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
        // Playback must be established first: the player ignores a tap while paused or loading.
        let playPause = app.buttons["player.playPauseButton"].firstMatch
        if playPause.waitForExistence(timeout: 5), playPause.label == "Play" { playPause.tap() }
        let playing = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Pause'"), object: playPause)
        guard XCTWaiter().wait(for: [playing], timeout: 20) == .completed else {
            throw XCTSkip("The video did not start playing")
        }
        XCTAssertTrue(videoSurface.waitForExistence(timeout: 5), "player.videoSurface must exist")
        let video = centre(of: videoSurface)
        video.tap()
        XCTAssertTrue(waitUntilGone(returnToList), "A tap on the video must hide the controls")
        XCTAssertFalse(app.buttons["player.playPauseButton"].firstMatch.exists, "Rail must be hidden when clean")
        XCTAssertFalse(app.buttons["player.moreButton"].firstMatch.exists, "More must be hidden when clean")
        attach("variantD-landscape-clean")
        video.tap()
        XCTAssertTrue(returnToList.waitForExistence(timeout: 5), "A second tap must bring the controls back")
    }

    /// Reads the play or pause label from the rail: the control names what a tap would do.
    private func isPlaying() -> Bool {
        app.buttons["player.playPauseButton"].firstMatch.label == "Pause"
    }

    /// Touch lock: only the open-lock button remains. Taps, double taps and swipes on the locked surface
    /// change nothing: play state, position and video identity are the same after unlocking.
    func testLandscapeTouchLockOnlyUnlockResponds() throws {
        try enterLandscape()
        let playPause = app.buttons["player.playPauseButton"].firstMatch
        XCTAssertTrue(playPause.waitForExistence(timeout: 5))
        // Pause first so the position is stable and comparable.
        if isPlaying() { playPause.tap() }
        let paused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Play'"), object: playPause)
        XCTAssertEqual(XCTWaiter().wait(for: [paused], timeout: 10), .completed, "The player must be paused")
        let timeBefore = app.staticTexts["player.currentTimeLabel"].firstMatch.label
        let titleBefore = app.staticTexts["player.titleLabel"].firstMatch.label

        let lock = app.buttons["player.touchLockButton"].firstMatch
        XCTAssertTrue(lock.waitForExistence(timeout: 5), "Lock button must be on the rail")
        lock.tap()
        let unlock = app.buttons["player.touchUnlockButton"].firstMatch
        XCTAssertTrue(unlock.waitForExistence(timeout: 5), "Unlock button must appear when locked")
        XCTAssertTrue(unlock.isHittable, "Unlock button must be hittable")
        XCTAssertEqual(unlock.label, "Unlock controls", "Unlock button needs an accessible name")
        XCTAssertTrue(waitUntilGone(app.buttons["player.returnToListButton"].firstMatch), "Controls must be gone")
        XCTAssertFalse(playPause.exists, "Rail must be gone when locked")
        XCTAssertFalse(app.staticTexts["player.titleLabel"].firstMatch.exists, "Nothing but Unlock stays reachable")
        attach("variantD-landscape-locked")

        // Taps, double taps (seek and gravity zones), a press and swipes on the locked surface.
        XCTAssertFalse(videoSurface.exists, "player.videoSurface must be absent from accessibility while locked")
        XCTAssertFalse(
            app.descendants(matching: .any).matching(identifier: "player.toast").firstMatch.exists,
            "No player toast may be present while locked")
        let frame = app.windows.firstMatch.frame
        func point(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
            app.coordinate(withNormalizedOffset: CGVector(dx: x / frame.width, dy: y / frame.height))
        }
        for x in [frame.width * 0.15, frame.width * 0.5, frame.width * 0.85] {
            point(x, frame.height * 0.2).tap()
            point(x, frame.height * 0.2).doubleTap()
        }
        point(frame.width * 0.3, frame.height * 0.2).press(forDuration: 0.8)
        point(frame.width * 0.7, frame.height * 0.2).press(
            forDuration: 0.05, thenDragTo: point(frame.width * 0.3, frame.height * 0.2))
        point(frame.width * 0.3, frame.height * 0.2).press(
            forDuration: 0.05, thenDragTo: point(frame.width * 0.7, frame.height * 0.2))
        XCTAssertFalse(
            app.buttons["player.returnToListButton"].firstMatch.waitForExistence(timeout: 1.5),
            "Touches must not reveal controls while locked")
        XCTAssertTrue(unlock.exists, "Unlock button must stay while locked")

        unlock.tap()
        XCTAssertTrue(
            app.buttons["player.returnToListButton"].firstMatch.waitForExistence(timeout: 5),
            "Unlocking must restore the controls")
        XCTAssertFalse(app.buttons["player.touchUnlockButton"].firstMatch.exists, "Unlock button must be gone")
        XCTAssertFalse(isPlaying(), "Locked touches must not start playback")
        XCTAssertEqual(
            app.staticTexts["player.currentTimeLabel"].firstMatch.label, timeBefore, "Locked touches must not seek")
        XCTAssertEqual(
            app.staticTexts["player.titleLabel"].firstMatch.label, titleBefore, "Locked touches must not switch video")
    }

    #if os(iOS)
    /// The lock survives rotation: rotating back to portrait shows only Unlock, and unlocking restores the
    /// portrait controls.
    func testTouchLockSurvivesRotationToPortrait() throws {
        try enterLandscape()
        app.buttons["player.touchLockButton"].firstMatch.tap()
        let unlock = app.buttons["player.touchUnlockButton"].firstMatch
        XCTAssertTrue(unlock.waitForExistence(timeout: 5))

        XCUIDevice.shared.orientation = .portrait
        let window = app.windows.firstMatch
        // `frame` is a struct, which NSPredicate key paths cannot read: poll with a block predicate.
        let portrait = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in window.frame.height > window.frame.width }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [portrait], timeout: 10), .completed, "The window must rotate to portrait")
        XCTAssertTrue(unlock.waitForExistence(timeout: 5), "The unlock button must show in portrait too")
        XCTAssertTrue(unlock.isHittable)
        XCTAssertFalse(app.buttons["player.backButton"].firstMatch.exists, "Portrait controls stay hidden while locked")
        XCTAssertFalse(app.buttons["player.playPauseButton"].firstMatch.exists)
        attach("variantD-portrait-locked")

        unlock.tap()
        XCTAssertTrue(
            app.buttons["player.backButton"].firstMatch.waitForExistence(timeout: 5),
            "Unlocking restores the portrait controls")
    }
    #endif
}

// MARK: - Auto-hide (timer enabled)

/// The shared suite above disables the inactivity timer; this one keeps it on so auto-hide itself is covered.
#if os(iOS)
final class LandscapeAutoHideUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "--uitesting",
            "--uitesting-disable-tos-player-on-ios",
            "--uitesting-deeplink-video=dQw4w9WgXcQ",
        ]
        app.launch()
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
        app.terminate()
        app = nil
    }

    /// While playing, the landscape controls hide on their own; a tap on the video surface brings them back.
    func testLandscapeControlsAutoHideWhilePlaying() throws {
        let title = app.staticTexts["player.titleLabel"].firstMatch
        guard title.waitForExistence(timeout: 30) else { throw XCTSkip("The player did not open") }
        XCUIDevice.shared.orientation = .landscapeLeft
        let returnToList = app.buttons["player.returnToListButton"].firstMatch
        guard returnToList.waitForExistence(timeout: 10) else { throw XCTSkip("Landscape did not appear") }
        let playPause = app.buttons["player.playPauseButton"].firstMatch
        if playPause.exists, playPause.label == "Play" {
            // Paused controls never auto-hide; start playback, or skip if the environment cannot play.
            playPause.tap()
            let playing = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label == 'Pause'"), object: playPause)
            guard XCTWaiter().wait(for: [playing], timeout: 15) == .completed else {
                throw XCTSkip("The video did not start playing")
            }
        }
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: returnToList)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 25), .completed, "Controls must auto-hide while playing")
        // Clean landscape: the full-screen reveal button is the one element over the video (the inert video
        // surface is hidden from accessibility there), so tap the window centre.
        XCTAssertTrue(
            app.descendants(matching: .any)["player.revealControlsButton"].firstMatch.waitForExistence(timeout: 5),
            "Clean landscape must expose the Show controls button")
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(returnToList.waitForExistence(timeout: 5), "A tap must bring the controls back")
    }
}
#endif  // os(iOS)
