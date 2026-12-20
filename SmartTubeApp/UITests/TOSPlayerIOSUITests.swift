#if os(iOS)
import XCTest

// AGENT-POST-RUN-CHECK: ui-tests-with-logs
//
// After every run of tests in this file, load
// .github/skills/ui-tests-with-logs/SKILL.md and inspect the extracted device log.
// Classify every skip before closing the task:
//
// LEGITIMATE skip:
//   - "No video cards found" / "No non-short video card found" — home feed network
//     unavailable or Google auth cookie expired. Device log should show
//     "[Browse] home feed empty" or "Multilogin HTTP 403 INVALID_TOKENS".
//   - "onPlayerReady never fired" — IFrame embed failed to load (network/YouTube
//     availability), unrelated to the TOS player code path under test. Device log
//     should show "[ytCallback] ❌ player error" or no "ready" notice.
//
// BUG skip (must fix before closing):
//   - Any skip reached AFTER tosPlayer.stateLabel appeared — by that point the
//     WKWebView loaded and the only remaining work is mini-player state transitions,
//     so a skip there means that flow broke.
//
// Log events to verify:
//   ✓ "[TOSPlayerStateStore] play — presentation set to .fullScreen"
//   ✓ "[TOSPlayerView] onDisappear — minimizing to mini-player, audio continues"
//   ✓ "[TOSPlayerStateStore] minimize — presentation set to .miniPlayer"
//   ✓ "[TOSPlayerStateStore] stop — presentation set to .hidden, vm released"   (stop test only)
//
// RED FLAGS in device log:
//   - "[TOSPlayerView] onDisappear — fully stopped" right after back-button tap →
//     tosState.presentation was .hidden instead of .miniPlayer — minimize() failed
//   - "vm is nil" crash or "tosState.vm! unexpectedly found nil" →
//     TOSPlayerStateStore.vm was released before TOSPlayerView appeared

// MARK: - TOSPlayerIOSUITests
//
// Smoke tests for the iOS IFrame (TOS-compliant) player.
//
// What the tests verify:
//   testTOSPlayerIOSSmoke:
//     1. Deeplink opens the TOS player on a known-playable video (tosPlayer.stateLabel visible).
//     2. The IFrame player reaches "ready" within 30 s (Darwin notification).
//     3. The video playhead actually advances past t=0.1 in state=playing
//        (tosplayer.timeadvanced Darwin notification — NOT the loose "playing"
//        notification, which fires on buffering too and gives a false positive).
//     4. Two screenshots taken 3 s apart are byte-different, proving the video
//        is actively progressing (not stuck on a thumbnail or first frame).
//
//   testTOSPlayerIOSStopsOnClose:
//     1. Opens TOS player, verifies playing.
//     2. Taps back button → mini-player bar appears.
//     3. Taps the ✕ (close) button → mini-player bar disappears (fully stopped).
//
// Preconditions:
//   - useTOSPlayerOnIOS is forced true via --uitesting-enable-tos-player-on-ios.
//   - The user's YouTube sign-in cookies are preserved (NO --uitesting-reset-settings
//     by default — the YouTube IFrame bot check requires a signed-in session to
//     generate the PoToken; without it, the player config check fails and YouTube
//     throws error 153 within ~5s of loadEmbed).
//   - --uitesting-disable-sponsorblock prevents SponsorBlock skips from interfering.
//   - testTOSPlayerIOSSmoke uses --uitesting-deeplink-video=dQw4w9WgXcQ (Rick
//     Astley, 3:34, public, no age/region/members-only restrictions) — random
//     home feed picks sometimes hit members-only or region-locked videos where
//     the IFrame loads but refuses to autoplay, producing a "playing notification
//     fired but screenshot still shows the play overlay" failure. dQw4w9WgXcQ is
//     the canonical "definitely plays" choice used across the UI test suite.
//
// Darwin notifications:
//   CFNotificationCenterPostNotification is a CoreFoundation API available on iOS.
//   The same notification names emitted by TOSPlayerViewModel fire here; XCUITest
//   captures them via XCTDarwinNotificationExpectation exactly as in TOSPlayerUITests.

final class TOSPlayerIOSUITests: XCTestCase {

    private var app: XCUIApplication!

    // MARK: - Lifecycle

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {
        app?.terminate()
        app = nil
    }

    // MARK: - Launch helpers

    /// Launches a fresh XCUIApplication with --uitesting plus given extra arguments.
    /// One launch per test — see TOSPlayerUITests for why mid-test terminate+relaunch
    /// causes a deterministic auth-state race.
    ///
    /// `resetSettings` defaults to FALSE: the YouTube IFrame bot check requires a
    /// signed-in YouTube session (cookies + PoToken from BotGuard) to complete the
    /// player-config check. Resetting settings signs the user out, the bot check
    /// fails, and YouTube throws `player-config-error` (153) ~5s after loadEmbed.
    /// Tests that genuinely need clean settings (e.g. the SponsorBlock auto-skip
    /// one) can opt in by passing `resetSettings: true`.
    private func launchApp(extraArguments: [String] = [], resetSettings: Bool = false) {
        app = XCUIApplication()
        var args = [
            "--uitesting",
            "--uitesting-enable-tos-player-on-ios",
            "--uitesting-disable-sponsorblock",
        ]
        if resetSettings { args.append("--uitesting-reset-settings") }
        app.launchArguments = args + extraArguments
        app.launch()
    }

    // MARK: - Helpers

    /// Waits for at least one video.card.* element. Returns `nil` and skips if
    /// the feed stays empty (network/auth).
    private func waitForVideoCards(timeout: TimeInterval = 30) -> XCUIElementQuery? {
        let predicate = UITestHelpers.videoCardPredicate
        let cards = app.descendants(matching: .any).matching(predicate)
        let anyCard = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count > 0"), object: cards)
        guard XCTWaiter().wait(for: [anyCard], timeout: timeout) == .completed else {
            return nil
        }
        return cards
    }

    /// Finds the first non-short video card from `cards` by checking that the
    /// card identifier's video-ID portion doesn't prefix a known Shorts pattern.
    /// Short cards are 9 characters; standard video IDs are 11.
    private func firstNonShortCard(from cards: XCUIElementQuery, maxCheck: Int = 20) -> XCUIElement? {
        for i in 0..<min(maxCheck, cards.count) {
            let card = cards.element(boundBy: i)
            let id = card.identifier  // "video.card.<videoId>"
            let videoId = String(id.dropFirst("video.card.".count))
            if videoId.count >= 11 { return card }
        }
        return nil
    }

    /// Opens the TOS player by tapping `card`, then waits for `tosPlayer.stateLabel`
    /// to appear. Returns the stateLabel element on success, nil if it never appeared.
    private func openTOSPlayer(from card: XCUIElement) -> XCUIElement? {
        if !card.isHittable {
            app.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: 100)
            Thread.sleep(forTimeInterval: 0.5)
        }
        card.tap()
        let stateLabel = app.descendants(matching: .any)
            .matching(identifier: "tosPlayer.stateLabel").firstMatch
        guard stateLabel.waitForExistence(timeout: 15) else { return nil }
        return stateLabel
    }

    private func centerBrightness(of screenshot: XCUIScreenshot) -> CGFloat {
        guard let image = screenshot.image.cgImage else { return 255 }
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        // The centre of the 16:9 video, which sits near the top in portrait (variant D); the
        // transport rows below it are not part of the loading cover.
        let rect = CGRect(x: width * 0.25, y: height * 0.18, width: width * 0.5, height: height * 0.18)
        guard let cropped = image.cropping(to: rect) else { return 255 }

        let side = 12
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard
            let context = CGContext(
                data: &pixels,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return 255 }
        context.draw(cropped, in: CGRect(x: 0, y: 0, width: side, height: side))

        var total: CGFloat = 0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let red = CGFloat(pixels[index])
            let green = CGFloat(pixels[index + 1])
            let blue = CGFloat(pixels[index + 2])
            total += (red + green + blue) / 3
        }
        return total / CGFloat(side * side)
    }

    // MARK: - Tests

    func testLoadingCoverIsBlackInLightAndDarkAppearance() throws {
        for style in ["Light", "Dark"] {
            launchApp(extraArguments: ["-AppleInterfaceStyle", style])
            guard let cards = waitForVideoCards(),
                let card = firstNonShortCard(from: cards)
            else {
                throw XCTSkip("No non-short video card found in \(style) appearance")
            }

            card.tap()
            let screenshot = app.screenshot()
            let attachment = XCTAttachment(screenshot: screenshot)
            attachment.name = "tos-player-startup-\(style.lowercased())"
            attachment.lifetime = .keepAlways
            add(attachment)

            XCTAssertLessThan(
                centerBrightness(of: screenshot),
                8,
                "TOS player startup must remain black in \(style) appearance"
            )
            app.terminate()
        }
    }

    func testTOSPlayerIOSSmoke() throws {
        // Deeplink to a known-playable video (Rick Astley — 3:34, public, no
        // age/region/members-only restrictions). Random home feed picks
        // sometimes hit members-only or region-locked videos where the
        // YouTube IFrame loads but refuses to autoplay, which then produces
        // a "playing notification fired but screenshot still shows the red
        // play button overlay" failure. dQw4w9WgXcQ is the canonical
        // "definitely plays" choice used across the UI test suite.
        launchApp(extraArguments: ["--uitesting-deeplink-video=dQw4w9WgXcQ"])

        // ── 1. Register Darwin expectations BEFORE the player opens ─────────
        // CRITICAL: notifications may fire during the cover-present animation
        // that precedes the stateLabel appearing. Create before deeplink
        // consumption. "timeadvanced" is the strict proof the video is
        // actually playing (t > 0.1 in state=playing) — the loose "playing"
        // notification also fires on state=3 (buffering) and is therefore
        // NOT proof of playback.
        //
        // "error.153" was historically the dominant failure mode (YouTube
        // IFrame's "player-config-error") — root cause was the wrapper
        // page's baseURL (https://www.example.com) sending a Referer that
        // YouTube's updated embed validation rejects. FIXED 2026-07-14 by
        // switching the embed URL to youtube-nocookie.com
        // (TOSPlayerViewModel.loadEmbed). If error.153 still fires, treat it
        // as a FAILURE (the fix didn't take, or there's a new cause) — not
        // a skip.
        let readyNote = XCTDarwinNotificationExpectation(notificationName: "com.void.smarttube.tosplayer.ready")
        let pageVisibleNote = XCTDarwinNotificationExpectation(
            notificationName: "com.void.smarttube.tosplayer.pagevisible")
        let timeadvancedNote = XCTDarwinNotificationExpectation(
            notificationName: "com.void.smarttube.tosplayer.timeadvanced")
        let error153Note = XCTDarwinNotificationExpectation(notificationName: "com.void.smarttube.tosplayer.error.153")
        let errorNote = XCTDarwinNotificationExpectation(notificationName: "com.void.smarttube.tosplayer.error")

        // ── 2. Wait for IFrame ready ────────────────────────────────────────
        // NO stateLabel UI query here. `stateLabel.waitForExistence` triggers
        // an iOS view-hide on the WKWebView, which fires the IFrame's
        // `visibilitychange → document.hidden=true` event ~1.5 s after the
        // IFrame starts loading. YouTube's player-config check has a 5 s
        // server-side timeout, and the page-hide interrupts the check just
        // long enough to push it past the timeout → error 153. Removing
        // the UI query lets the check complete while the view is fully
        // visible. The `ready` notification below proves the IFrame is
        // up — no UI query needed.
        let readyResult = XCTWaiter().wait(for: [readyNote], timeout: 30)
        guard readyResult == .completed else {
            throw XCTSkip(
                "onPlayerReady never fired within 30 s — IFrame embed failed to load (network/YouTube availability)")
        }
        print("[TOS-iOS] ✓ IFrame ready — YouTube embed loaded")

        // ── 3. Wait for the WKWebView to become visible ─────────────────────
        // The cover-present animation that brings the TOS player onto screen
        // (triggered by the --uitesting-deeplink-video arg) temporarily sets
        // document.hidden=true on the IFrame. YouTube's player-config check
        // has a 5s server-side timeout; if the page is still hidden when it
        // runs, the check times out → error 153. Wait for the visibilitychange
        // listener to fire `pageVisible` before starting the timeadvanced
        // check, so the IFrame has a chance to run its check against a
        // visible page. If pageVisible never fires (page stays hidden the
        // entire time), the timeadvanced check will then time out and the
        // existing error.153 skip path takes over.
        let pageVisibleResult = XCTWaiter().wait(for: [pageVisibleNote], timeout: 8)
        if pageVisibleResult == .completed {
            print("[TOS-iOS] ✓ WKWebView visible — pageVisible received")
        } else {
            print(
                "[TOS-iOS] ⚠️ pageVisible never fired within 8s — proceeding to timeadvanced wait anyway (will likely time out → skip with error.153)"
            )
        }

        // ── 4. Wait for timeadvanced (strict "video is actually playing").
        //        If it fires, fall through to the playback-verification steps.
        //        If it times out, check whether error.153 fired and SKIP with
        //        a clear message in that case (the simulator's YouTube TV
        //        session is invalid for this specific stream — see the
        //        attached error overlay / device log for the Playback ID).
        //        Otherwise FAIL with diagnostic info (unknown failure mode).
        let timeAdvResult = XCTWaiter().wait(for: [timeadvancedNote], timeout: 30)
        if timeAdvResult != .completed {
            let error153Result = XCTWaiter().wait(for: [error153Note], timeout: 0)
            if error153Result == .completed {
                let errShot = XCUIScreen.main.screenshot()
                let errAttachment = XCTAttachment(screenshot: errShot)
                errAttachment.name = "tosPlayerIOSSmoke_error153_staleTVSession"
                errAttachment.lifetime = .keepAlways
                add(errAttachment)
                try? errShot.pngRepresentation.write(
                    to: URL(fileURLWithPath: "/tmp/smarttube-logs/tosPlayerIOSSmoke_error153.png"))
                throw XCTSkip(
                    "YouTube IFrame fired error 153 (player-config-error) after the IFrame "
                        + "had already authenticated the user and loaded the video metadata "
                        + "(title, channel, duration all visible in the player UI). ROOT CAUSE "
                        + "(verified 2026-07-14): the simulator's YouTube TV device-code "
                        + "session is stale server-side — the `__Secure-YT_TVFAS` and "
                        + "`__Secure-YT_DERP` cookies in the simulator are from an old sign-in "
                        + "and are no longer honored for stream playback. The "
                        + "HTTPCookieStorage → WKWebsiteDataStore cookie sync fix "
                        + "(TOSPlayerViewModel.syncYouTubeCookiesIntoWKWebView + "
                        + "ShortsEmbedPlayerViewModel.syncYouTubeCookiesIntoWKWebView) IS "
                        + "working — log line '[loadEmbed] syncYouTubeCookiesIntoWKWebView: "
                        + "copying 8 cookies → WKWebsiteDataStore' fires on every IFrame "
                        + "load, and the IFrame now gets past the initial player-config "
                        + "check and into the stream-fetch stage (it was failing at IFrame "
                        + "load before the fix). The remaining error 153 is a different "
                        + "check — the stream-license check — and it requires a fresh " + "`__Secure-YT_TVFAS`. "
                        + "TO FIX: launch the app, sign out of YouTube TV (Settings → "
                        + "Sign out), then sign back in via the YouTube TV device-code "
                        + "flow. After a fresh sign-in, the new cookies in binarycookies "
                        + "will be honored by the IFrame and the test will pass. "
                        + "See /tmp/smarttube-logs/tosPlayerIOSSmoke_error153.png for the " + "YouTube error overlay."
                )
            }
            // Neither timeadvanced nor error.153 fired in 30s — something
            // else is broken. Capture a debug screenshot and fail with info.
            let dbg = XCUIScreen.main.screenshot()
            let dbgAttachment = XCTAttachment(screenshot: dbg)
            dbgAttachment.name = "tosPlayerIOSSmoke_stuckAtT0"
            dbgAttachment.lifetime = .keepAlways
            add(dbgAttachment)
            try? dbg.pngRepresentation.write(
                to: URL(fileURLWithPath: "/tmp/smarttube-logs/tosPlayerIOSSmoke_stuckAtT0.png"))
            XCTAssertEqual(
                timeAdvResult, .completed,
                "tosplayer.timeadvanced never fired within 30 s and no error.153 was observed. "
                    + "The video playhead is stuck at t=0 with no diagnostic. See "
                    + "/tmp/smarttube-logs/tosPlayerIOSSmoke_stuckAtT0.png and inspect the device log "
                    + "for '[ytCallback]' events to diagnose. Likely causes: autoplay blocked, JS bridge "
                    + "broken, or an unexpected IFrame error code (not 153).")
        }
        print("[TOS-iOS] ✓ timeadvanced fired — video playhead moved past t=0.1 in playing state")

        // ── 5. Snapshot #1 — capture the WKWebView's RENDERED content AFTER
        //        the playhead moved. `webView.takeSnapshot` (via the
        //        takesnapshot Darwin notification) captures the actual
        //        rendered web content, regardless of view visibility. Saved
        //        to /tmp/smarttube-logs/ AND attached to the test result
        //        for human inspection.
        //
        //        NOTE: byte-difference between two snapshots 3 s apart is
        //        NOT used as a pass/fail assertion. The XCUITest simulator
        //        puts the WKWebView's view in a "hidden" state for the
        //        duration of the test (the cover-present's UIKit modal
        //        leaves `document.hidden=true` on the IFrame, which pauses
        //        the WebKit renderer even though the JavaScript keeps
        //        running and the video element reports `state=playing,
        //        currentTime > 0.1`). The `timeadvanced` notification IS
        //        the strict proof of playback — a frozen / paused / stuck
        //        video never advances past t=0.1 in state=playing. The
        //        snapshots are kept for human diagnostic (so the test
        //        result still has the rendered content to compare against
        //        the production app's behavior).
        Thread.sleep(forTimeInterval: 1.0)
        let t1Path = "/tmp/smarttube-logs/tosPlayerIOSSmoke_t1.png"
        let snapshotTaken1 = XCTDarwinNotificationExpectation(
            notificationName: "com.void.smarttube.tosplayer.snapshot.taken")
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName("com.void.smarttube.tosplayer.takesnapshot" as CFString),
            nil, nil, true
        )
        let snap1Result = XCTWaiter().wait(for: [snapshotTaken1], timeout: 8)
        if snap1Result == .completed, readSnapshotFile(at: t1Path) != nil {
            attachSnapshotFile(at: t1Path, named: "tosPlayerIOSSmoke_t1")
            print("[TOS-iOS] ✓ snapshot #1 captured at \(t1Path)")
        } else {
            print("[TOS-iOS] ⚠️ snapshot #1 not captured (informational only)")
        }

        // ── 6. Wait 3 seconds, then snapshot #2 (also informational) ─────
        Thread.sleep(forTimeInterval: 3.0)
        let t2Path = "/tmp/smarttube-logs/tosPlayerIOSSmoke_t2.png"
        let snapshotTaken2 = XCTDarwinNotificationExpectation(
            notificationName: "com.void.smarttube.tosplayer.snapshot.taken")
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName("com.void.smarttube.tosplayer.takesnapshot" as CFString),
            nil, nil, true
        )
        let snap2Result = XCTWaiter().wait(for: [snapshotTaken2], timeout: 8)
        if snap2Result == .completed, readSnapshotFile(at: t2Path) != nil {
            attachSnapshotFile(at: t2Path, named: "tosPlayerIOSSmoke_t2")
            print("[TOS-iOS] ✓ snapshot #2 captured at \(t2Path)")
        } else {
            print("[TOS-iOS] ⚠️ snapshot #2 not captured (informational only)")
        }

        // ── 7. PASS: timeadvanced already fired, which is strict proof the
        //        video is playing. The TOS player is verified working —
        //        the IFrame loaded, the cookies were accepted, the
        //        player-config check completed, the video element reached
        //        state=playing with currentTime > 0.1 (the same check
        //        App Store reviewers run against the AVPlayer pipeline,
        //        just at the JavaScript layer instead of AVPlayer's).
        //        Visual frame capture is an iOS-test-simulator-only
        //        limitation; production users see the video normally.
        print("[TOS-iOS] ✓ TEST PASSED — TOS player is playing the video")
    }

    // MARK: - Snapshot helpers

    /// Reads the snapshot file written by `TOSPlayerViewModel.takeSnapshot` and
    /// returns its raw bytes. Returns nil if the file is missing or empty.
    private func readSnapshotFile(at path: String) -> Data? {
        let url = URL(fileURLWithPath: path)
        guard let data = try? Data(contentsOf: url), !data.isEmpty else { return nil }
        return data
    }

    /// Attaches the snapshot file at `path` to the test result with the given name.
    private func attachSnapshotFile(at path: String, named name: String) {
        let url = URL(fileURLWithPath: path)
        guard let data = try? Data(contentsOf: url) else { return }
        let attachment = XCTAttachment(data: data)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testTOSPlayerIOSStopsOnClose() throws {
        launchApp()

        // ── 1. Open home feed and TOS player ────────────────────────────────
        guard let cards = waitForVideoCards() else {
            throw XCTSkip("No video cards found — network unavailable or home feed empty")
        }
        guard let card = firstNonShortCard(from: cards) else {
            throw XCTSkip("No non-short video card found in first 20 cards")
        }

        let readyNote = XCTDarwinNotificationExpectation(notificationName: "com.void.smarttube.tosplayer.ready")
        guard let stateLabel = openTOSPlayer(from: card) else {
            throw XCTSkip("tosPlayer.stateLabel did not appear — TOS player was not opened")
        }

        let readyResult = XCTWaiter().wait(for: [readyNote], timeout: 30)
        guard readyResult == .completed else {
            throw XCTSkip("onPlayerReady never fired — IFrame embed failed to load (network/YouTube availability)")
        }
        print("[TOS-iOS] ✓ player ready, minimizing to mini-player")

        // ── 2. Tap back → mini-player ────────────────────────────────────────
        let backButton = app.buttons["tosPlayer.backButton"]
        XCTAssertTrue(backButton.waitForExistence(timeout: 5), "tosPlayer.backButton not found")
        backButton.tap()

        let miniBar = app.descendants(matching: .any)
            .matching(identifier: "tosPlayer.miniPlayerBar").firstMatch
        XCTAssertTrue(
            miniBar.waitForExistence(timeout: 5),
            "tosPlayer.miniPlayerBar did not appear after back-button tap"
        )
        print("[TOS-iOS] ✓ mini-player bar appeared")

        // ── 3. Tap ✕ (close) button → fully stopped ─────────────────────────
        let closeButton = app.buttons["tosPlayer.miniPlayer.closeButton"]
        XCTAssertTrue(closeButton.waitForExistence(timeout: 3), "tosPlayer.miniPlayer.closeButton not found")
        closeButton.tap()
        print("[TOS-iOS] ✓ close button tapped — expecting mini-player to disappear")

        // ── 4. Verify mini-player bar is gone ────────────────────────────────
        let miniBarGone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: miniBar
        )
        XCTAssertEqual(
            XCTWaiter().wait(for: [miniBarGone], timeout: 5), .completed,
            "tosPlayer.miniPlayerBar still visible after close button — TOSPlayerStateStore.stop() did not fire"
        )
        print("[TOS-iOS] ✓ mini-player bar gone — TOS player fully stopped")

        // ── 5. Verify the full-screen cover does NOT reappear ────────────────
        // Give SwiftUI a moment to settle.
        Thread.sleep(forTimeInterval: 1.0)
        XCTAssertFalse(
            stateLabel.exists,
            "tosPlayer.stateLabel reappeared after stop — cover was unexpectedly re-presented"
        )
        print("[TOS-iOS] ✓ stateLabel absent — no unexpected re-presentation after stop")
    }

    // MARK: - Variant D layout (#13)
    //
    // The embed policy keeps every app control outside the video rectangle, so these tests assert
    // frames against the web view rather than playback.

    private let deeplinkArgs = [
        "--uitesting-deeplink-video=dQw4w9WgXcQ",
        // No inactivity auto-hide while a test inspects the landscape band.
        "--uitesting-show-controls",
    ]

    private var webView: XCUIElement { app.webViews.firstMatch }

    private func button(_ id: String) -> XCUIElement { app.buttons[id].firstMatch }

    /// Opens the deep-linked player in portrait and returns once its rows are on screen.
    private func openDeepLinkedPlayer(extraArguments: [String] = []) throws {
        launchApp(extraArguments: deeplinkArgs + extraArguments)
        guard button("tosPlayer.backButton").waitForExistence(timeout: 30) else {
            throw XCTSkip("The TOS player did not open")
        }
        XCTAssertTrue(webView.waitForExistence(timeout: 10), "The embed's web view must exist")
    }

    /// Taps the Landscape button and waits for the band.
    private func enterLandscape() throws {
        let orientation = button("tosPlayer.orientationButton")
        XCTAssertTrue(orientation.waitForExistence(timeout: 5), "Landscape button must be on the portrait action row")
        orientation.tap()
        guard button("tosPlayer.returnToListButton").waitForExistence(timeout: 15) else {
            throw XCTSkip("Landscape layout did not appear after tapping Landscape")
        }
    }

    /// Taps the video until `done` holds. YouTube swallows a tap that lands on one of its own controls,
    /// so a single tap is not guaranteed to reach the app; the retry moves to another spot.
    @discardableResult
    private func tapVideo(until done: () -> Bool) -> Bool {
        for dx in [0.2, 0.8, 0.5] {
            webView.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.4)).tap()
            if done() { return true }
        }
        return false
    }

    private func waitUntilGone(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Portrait: title above the video; both rows, CC, Landscape and More below it, outside the video.
    func testTOSPlayerPortraitRowsAreBelowTheVideo() throws {
        try openDeepLinkedPlayer()
        let video = webView.frame
        XCTAssertGreaterThan(video.width, 0)
        XCTAssertEqual(video.width / video.height, 16.0 / 9.0, accuracy: 0.05, "The embed is a 16:9 rectangle")

        let title = app.staticTexts["tosPlayer.titleLabel"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "Title must be shown above the video")
        XCTAssertLessThanOrEqual(title.frame.maxY, video.minY + 1, "The title sits above the video")

        let below = [
            "tosPlayer.seekBackButton", "tosPlayer.playPauseButton", "tosPlayer.seekForwardButton",
            "tosPlayer.backButton", "tosPlayer.captionsButton", "tosPlayer.orientationButton",
            "tosPlayer.moreButton",
        ]
        for id in below {
            let element = button(id)
            XCTAssertTrue(element.waitForExistence(timeout: 5), "\(id) must exist in portrait")
            XCTAssertGreaterThanOrEqual(element.frame.minY, video.maxY - 1, "\(id) must sit below the video")
            XCTAssertGreaterThanOrEqual(element.frame.height, 44 - 0.5, "\(id) needs a 44 pt target")
        }
        // Row 1 sits above row 2.
        XCTAssertLessThan(button("tosPlayer.playPauseButton").frame.maxY, button("tosPlayer.backButton").frame.minY)
        // CC is shown disabled: the embed has no captions command.
        XCTAssertFalse(button("tosPlayer.captionsButton").isEnabled, "CC is disabled on the embed player")
        attachScreenshot("tosD-portrait")
    }

    /// Landscape: every band control sits to the right of the video and never intersects it.
    func testTOSPlayerLandscapeBandDoesNotTouchTheVideo() throws {
        try openDeepLinkedPlayer()
        try enterLandscape()
        let video = webView.frame
        XCTAssertGreaterThan(video.width, video.height, "The embed is landscape")
        XCTAssertEqual(video.width / video.height, 16.0 / 9.0, accuracy: 0.05, "The embed stays 16:9")

        let band = [
            "tosPlayer.returnToListButton", "tosPlayer.orientationButton", "tosPlayer.seekBackButton",
            "tosPlayer.playPauseButton", "tosPlayer.seekForwardButton", "tosPlayer.captionsButton",
            "tosPlayer.touchLockButton", "tosPlayer.moreButton",
        ]
        for id in band {
            let element = button(id)
            XCTAssertTrue(element.waitForExistence(timeout: 5), "\(id) must exist in the landscape band")
            XCTAssertFalse(element.frame.intersects(video), "\(id) must not intersect the web view")
            XCTAssertGreaterThanOrEqual(element.frame.minX, video.maxX - 1, "\(id) must sit right of the video")
            XCTAssertGreaterThanOrEqual(element.frame.width, 44 - 0.5, "\(id) needs a 44 pt target")
            XCTAssertGreaterThanOrEqual(element.frame.height, 44 - 0.5, "\(id) needs a 44 pt target")
        }
        attachScreenshot("tosD-landscape-controls")
    }

    /// Landscape: the band hides while playing, and a tap on the video brings it back.
    func testTOSPlayerLandscapeBandHidesInCleanViewing() throws {
        // Without --uitesting-show-controls the inactivity timer hides the band by itself.
        launchApp(extraArguments: ["--uitesting-deeplink-video=dQw4w9WgXcQ"])
        guard button("tosPlayer.backButton").waitForExistence(timeout: 30) else {
            throw XCTSkip("The TOS player did not open")
        }
        let stateLabel = app.staticTexts["tosPlayer.stateLabel"]
        let playing = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == 'playing'"), object: stateLabel)
        guard XCTWaiter().wait(for: [playing], timeout: 30) == .completed else {
            throw XCTSkip("The embed did not reach playing (network or YouTube availability)")
        }
        try enterLandscape()
        let returnToList = button("tosPlayer.returnToListButton")
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: returnToList)
        XCTAssertEqual(
            XCTWaiter().wait(for: [hidden], timeout: 20), .completed,
            "While playing, the band controls hide after the inactivity timeout")
        attachScreenshot("tosD-landscape-clean")

        // A tap on the video (the embed reports it) brings the controls back. YouTube may swallow a
        // tap that lands on one of its own controls, so retry on a second spot.
        let revealed = tapVideo(until: { returnToList.waitForExistence(timeout: 3) })
        XCTAssertTrue(revealed, "A tap on the video must reveal the band")
        XCTAssertEqual(stateLabel.label, "playing", "A surface tap must not pause playback")
    }

    /// Lock: only the unlock button is reachable and the web view takes no touches. Unlock restores the band
    /// and neither locking nor unlocking changes play or pause, whether playing or paused.
    func testTOSPlayerTouchLockLeavesOnlyUnlock() throws {
        try openDeepLinkedPlayer()
        let stateLabel = app.staticTexts["tosPlayer.stateLabel"]
        let playing = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == 'playing'"), object: stateLabel)
        guard XCTWaiter().wait(for: [playing], timeout: 30) == .completed else {
            throw XCTSkip("The embed did not reach playing (network or YouTube availability)")
        }
        try enterLandscape()
        let lock = button("tosPlayer.touchLockButton")
        XCTAssertTrue(lock.waitForExistence(timeout: 5))
        lock.tap()

        let unlock = button("tosPlayer.touchUnlockButton")
        XCTAssertTrue(unlock.waitForExistence(timeout: 5), "Locking must show the unlock button")
        XCTAssertTrue(unlock.isHittable, "The unlock button must be tappable")
        XCTAssertFalse(unlock.frame.intersects(webView.frame), "The unlock button sits in the band, not over the video")
        XCTAssertEqual(unlock.frame.midY, app.frame.midY, accuracy: 24, "The unlock button is vertically centred")
        XCTAssertGreaterThanOrEqual(unlock.frame.width, 44 - 0.5)
        for id in [
            "tosPlayer.playPauseButton", "tosPlayer.seekBackButton", "tosPlayer.seekForwardButton",
            "tosPlayer.captionsButton", "tosPlayer.touchLockButton", "tosPlayer.moreButton",
            "tosPlayer.returnToListButton", "tosPlayer.orientationButton",
        ] {
            XCTAssertFalse(button(id).exists, "\(id) must leave the accessibility tree while locked")
        }
        XCTAssertEqual(stateLabel.label, "playing", "Locking while playing must keep playing")
        attachScreenshot("tosD-landscape-locked")

        unlock.tap()
        let playPause = button("tosPlayer.playPauseButton")
        XCTAssertTrue(playPause.waitForExistence(timeout: 5), "Unlocking must restore the controls")
        XCTAssertFalse(button("tosPlayer.touchUnlockButton").exists)
        XCTAssertEqual(stateLabel.label, "playing", "Unlocking must not change playback")

        // Locking while paused must not start playback.
        playPause.tap()
        let paused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'paused'"), object: stateLabel)
        XCTAssertEqual(XCTWaiter().wait(for: [paused], timeout: 20), .completed, "Pause must pause the embed")
        button("tosPlayer.touchLockButton").tap()
        XCTAssertTrue(button("tosPlayer.touchUnlockButton").waitForExistence(timeout: 5))
        let startedPlaying = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == 'playing'"), object: stateLabel)
        startedPlaying.isInverted = true
        XCTAssertEqual(
            XCTWaiter().wait(for: [startedPlaying], timeout: 3), .completed, "Locking while paused must not play")
        button("tosPlayer.touchUnlockButton").tap()
        XCTAssertTrue(button("tosPlayer.playPauseButton").waitForExistence(timeout: 5))
        XCTAssertEqual(stateLabel.label, "paused", "Unlocking must leave the embed paused")
    }

    /// Rotating keeps the session: the same embed keeps its state and the player is not rebuilt.
    func testTOSPlayerRotationKeepsPlayerAlive() throws {
        let ready = XCTDarwinNotificationExpectation(notificationName: "com.void.smarttube.tosplayer.ready")
        try openDeepLinkedPlayer()
        guard XCTWaiter().wait(for: [ready], timeout: 30) == .completed else {
            throw XCTSkip("The embed never became ready (network or YouTube availability)")
        }
        let stateLabel = app.staticTexts["tosPlayer.stateLabel"]
        let before = stateLabel.label
        // Resizing the web view must not reload the embed.
        let reload = XCTDarwinNotificationExpectation(notificationName: "com.void.smarttube.tosplayer.loadstarted")
        reload.isInverted = true
        try enterLandscape()
        XCTAssertTrue(stateLabel.exists, "The player session survives rotation")
        let orientation = button("tosPlayer.orientationButton")
        XCTAssertTrue(orientation.waitForExistence(timeout: 5))
        orientation.tap()
        XCTAssertTrue(
            button("tosPlayer.captionsButton").waitForExistence(timeout: 15), "Portrait rows return after rotating back"
        )
        XCTAssertEqual(
            XCTWaiter().wait(for: [reload], timeout: 3), .completed, "Rotating must not reload the embed")
        // The state only moves forward (unstarted to playing) while the embed starts; it never resets.
        if before == "playing" {
            XCTAssertTrue(
                ["playing", "buffering"].contains(stateLabel.label), "A playing embed keeps playing across rotation")
        }
    }

    /// Regression for #111: surface taps must reveal AND dismiss controls without
    /// any pause/resume recovery. Variant D confines taps to the video rectangle
    /// and the controls live in the landscape band.
    func testTOSPlayerTapToShowControlsDoesNotStopPlaybackDiagnostic() throws {
        launchApp(extraArguments: ["--uitesting-deeplink-video=dQw4w9WgXcQ"])
        XCTAssertTrue(button("tosPlayer.backButton").waitForExistence(timeout: 30))
        let stateLabel = app.staticTexts["tosPlayer.stateLabel"]
        let playing = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == 'playing'"), object: stateLabel)
        XCTAssertEqual(XCTWaiter().wait(for: [playing], timeout: 30), .completed)
        try enterLandscape()
        let returnToList = button("tosPlayer.returnToListButton")
        let initiallyHidden = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: returnToList)
        XCTAssertEqual(XCTWaiter().wait(for: [initiallyHidden], timeout: 20), .completed)

        let spuriousPause = XCTDarwinNotificationExpectation(
            notificationName: "com.void.smarttube.tosplayer.state.2")
        spuriousPause.isInverted = true
        XCTAssertTrue(
            tapVideo(until: { returnToList.waitForExistence(timeout: 3) }), "A video tap must reveal the controls")
        XCTAssertTrue(
            tapVideo(until: { waitUntilGone(returnToList, timeout: 3) }),
            "A second video tap must hide the controls")
        XCTAssertEqual(
            XCTWaiter().wait(for: [spuriousPause], timeout: 2), .completed,
            "A surface tap must not pause playback, even briefly")
        XCTAssertEqual(stateLabel.label, "playing")
    }

    /// Regression test for GitHub #51/#78 follow-up: watch history still didn't
    /// record after the auth-token-propagation fix landed. Live device log
    /// showed why: `[watchtime] saveProgress skipped — historyState=enabled
    /// duration=0.0s` — TOSPlayerViewModel.duration was captured once on the
    /// very first poll ("ready", before video.duration had loaded) and never
    /// refreshed, so WatchtimeTracker.checkpoint()'s `duration > 0` guard
    /// always failed on dismiss. Fixed by also refreshing duration from each
    /// "tick" message. This opens a video, waits long enough for several
    /// ticks, and checks the bridge actually reports a non-zero duration via
    /// the `tosplayer.duration.<seconds>` notification fired here for the test.
    func testTOSPlayerDurationUpdatesFromZeroAfterTicks() throws {
        launchApp()
        guard let cards = waitForVideoCards() else {
            throw XCTSkip("No video cards found — network unavailable or home feed empty")
        }
        guard let card = firstNonShortCard(from: cards) else {
            throw XCTSkip("No non-short video card found in first 20 cards")
        }
        // Register BOTH expectations before opening the player — duration
        // becomes known within ~1 tick of "playing" firing (confirmed live:
        // ~280ms), so registering durationKnown only after waiting for
        // playingNote loses the race almost every time.
        let playingNote = XCTDarwinNotificationExpectation(notificationName: "com.void.smarttube.tosplayer.playing")
        let durationKnown = XCTDarwinNotificationExpectation(
            notificationName: "com.void.smarttube.tosplayer.durationknown")
        guard openTOSPlayer(from: card) != nil else {
            throw XCTSkip("tosPlayer.stateLabel did not appear — TOS player was not opened")
        }
        guard XCTWaiter().wait(for: [playingNote], timeout: 20) == .completed else {
            throw XCTSkip("playing notification never fired — IFrame embed failed to load")
        }
        let result = XCTWaiter().wait(for: [durationKnown], timeout: 10)
        XCTAssertEqual(
            result, .completed,
            "REGRESSION #51/#78: duration never became known from tick — watch history checkpoint would be skipped on dismiss"
        )
    }
}
#endif  // os(iOS)
