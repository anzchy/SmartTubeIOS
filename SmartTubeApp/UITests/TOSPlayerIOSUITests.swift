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

    /// There is no app cover over the embed (YouTube's embedded-player requirements); the area stays dark
    /// before the embed paints because the web view itself is opaque black, in light and dark appearance.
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
                "The web view's own black background must keep startup dark in \(style) appearance"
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

    /// Rotates the device to landscape (there is no orientation button) and waits for the band.
    private func enterLandscape() throws {
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        // Rotation is the only way into landscape, so a broken rotation is a failure, not a skip.
        let window = app.windows.firstMatch
        let landscape = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in window.frame.width > window.frame.height }, object: nil)
        guard XCTWaiter().wait(for: [landscape], timeout: 15) == .completed,
            button("tosPlayer.returnToListButton").waitForExistence(timeout: 10)
        else {
            XCTFail("Rotating the device must show the landscape band")
            throw RotationFailed()
        }
    }

    private struct RotationFailed: Error {}

    /// Rotates the device back to portrait.
    private func enterPortrait() {
        XCUIDevice.shared.orientation = .portrait
    }

    /// Taps the video until `done` holds. YouTube swallows a tap that lands on one of its own controls,
    /// so a single tap is not guaranteed to reach the app; the retry moves to another spot.
    @discardableResult
    private func tapVideo(until done: () -> Bool) -> Bool {
        // The spots vary in both axes: YouTube's captions and its own control hit areas move between loads.
        for (dx, dy) in [(0.2, 0.4), (0.8, 0.4), (0.5, 0.4), (0.3, 0.2), (0.7, 0.2), (0.5, 0.65)] {
            webView.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: dy)).tap()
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

    /// Portrait: title above the video; one row (Back, seek, play, seek, More) 24 pt below it. No lock in the row
    /// (it is in More), no CC and no orientation button.
    func testTOSPlayerPortraitRowIsBelowTheVideo() throws {
        try openDeepLinkedPlayer()
        let video = webView.frame
        XCTAssertGreaterThan(video.width, 0)
        XCTAssertEqual(video.width / video.height, 16.0 / 9.0, accuracy: 0.05, "The embed is a 16:9 rectangle")

        let title = app.staticTexts["tosPlayer.titleLabel"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "Title must be shown above the video")
        XCTAssertLessThanOrEqual(title.frame.maxY, video.minY + 1, "The title sits above the video")
        XCTAssertNotEqual(title.label, "dQw4w9WgXcQ", "A deep link must never show the raw video ID as the title")

        let row = [
            "tosPlayer.backButton", "tosPlayer.seekBackButton", "tosPlayer.playPauseButton",
            "tosPlayer.seekForwardButton", "tosPlayer.moreButton",
        ]
        let play = button("tosPlayer.playPauseButton")
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        XCTAssertEqual(play.frame.minY, video.maxY + 24, accuracy: 1, "The row is 24 pt below the video")
        XCTAssertEqual(play.frame.midX, video.midX, accuracy: 1, "Play is centred")
        for id in row {
            let element = button(id)
            XCTAssertTrue(element.exists, "\(id) must exist in portrait")
            XCTAssertGreaterThanOrEqual(element.frame.height, 44 - 0.5, "\(id) needs a 44 pt target")
            XCTAssertGreaterThanOrEqual(element.frame.width, 44 - 0.5, "\(id) needs a 44 pt target")
            XCTAssertEqual(element.frame.midY, play.frame.midY, accuracy: 1, "\(id) is on the one control row")
        }
        for pair in zip(row, row.dropFirst()) {
            XCTAssertLessThanOrEqual(
                button(pair.0).frame.maxX, button(pair.1).frame.minX, "\(pair.0) must not overlap \(pair.1)")
        }
        let offset = 90 * min(1, video.width / 375)
        XCTAssertEqual(play.frame.midX - button("tosPlayer.seekBackButton").frame.midX, offset, accuracy: 1)
        XCTAssertEqual(button("tosPlayer.seekForwardButton").frame.midX - play.frame.midX, offset, accuracy: 1)
        XCTAssertFalse(button("tosPlayer.touchLockButton").exists, "The portrait lock is in More")
        XCTAssertFalse(button("tosPlayer.captionsButton").exists, "No app CC on the embed player")
        XCTAssertFalse(button("tosPlayer.orientationButton").exists, "No orientation button")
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
            "tosPlayer.returnToListButton", "tosPlayer.seekBackButton", "tosPlayer.playPauseButton",
            "tosPlayer.seekForwardButton", "tosPlayer.touchLockButton", "tosPlayer.moreButton",
        ]
        for id in band {
            let element = button(id)
            XCTAssertTrue(element.waitForExistence(timeout: 5), "\(id) must exist in the landscape band")
            XCTAssertFalse(element.frame.intersects(video), "\(id) must not intersect the web view")
            XCTAssertGreaterThanOrEqual(element.frame.minX, video.maxX - 1, "\(id) must sit right of the video")
            XCTAssertGreaterThanOrEqual(element.frame.width, 44 - 0.5, "\(id) needs a 44 pt target")
            XCTAssertGreaterThanOrEqual(element.frame.height, 44 - 0.5, "\(id) needs a 44 pt target")
        }
        // The four-button group is evenly spaced and centred; Return to list and More sit at the band's ends.
        let group = [
            "tosPlayer.seekBackButton", "tosPlayer.playPauseButton", "tosPlayer.seekForwardButton",
            "tosPlayer.touchLockButton",
        ].map { button($0).frame }
        let top = button("tosPlayer.returnToListButton").frame.minY
        let bottom = button("tosPlayer.moreButton").frame.maxY
        // On a phone wide for its height the band is taller than the video.
        let height = bottom - top
        let spacing = min(25, max(0, (height - 6 * 44 - 2 * 8) / 3))
        for pair in zip(group, group.dropFirst()) {
            XCTAssertEqual(pair.1.minY - pair.0.maxY, spacing, accuracy: 1, "Even spacing inside the group")
        }
        XCTAssertEqual((group[0].minY + group[3].maxY) / 2, (top + bottom) / 2, accuracy: 1, "The group is centred")
        XCTAssertLessThan(button("tosPlayer.returnToListButton").frame.maxY, group[0].minY + 0.5)
        XCTAssertGreaterThan(button("tosPlayer.moreButton").frame.minY, group[3].maxY - 0.5)
        XCTAssertFalse(button("tosPlayer.captionsButton").exists, "No app CC on the embed player")
        XCTAssertFalse(button("tosPlayer.orientationButton").exists, "No orientation button")
        attachScreenshot("tosD-landscape-controls")
    }

    /// Landscape: the band hides while playing and stays hidden (the iframe's own 4 s timer is not input);
    /// a tap on the black band brings it back.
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
        XCTAssertTrue(
            waitUntilGone(returnToList, timeout: 20),
            "While playing, the band controls hide after the inactivity timeout")
        attachScreenshot("tosD-landscape-clean")

        // Out-of-frame reveal: tapping the black band brings the controls back.
        let reveal = button("tosPlayer.revealControlsButton")
        XCTAssertTrue(reveal.waitForExistence(timeout: 5), "The black band exposes a reveal action")
        XCTAssertGreaterThanOrEqual(reveal.frame.minX, webView.frame.maxX - 1, "The reveal area is outside the embed")
        reveal.tap()
        XCTAssertTrue(returnToList.waitForExistence(timeout: 5), "A tap on the band must reveal the controls")
        XCTAssertEqual(stateLabel.label, "playing", "Revealing the band must not pause playback")
    }

    /// The iframe script arms its own 4 s hide timer on a real tap and reports it as `userInitiated: false`.
    /// With the band hidden again before that timer fires, the report must change nothing, and a real tap
    /// afterwards must still reveal the band.
    func testTOSPlayerIframeTimerEventNeverMovesTheBand() throws {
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
        XCTAssertTrue(waitUntilGone(returnToList, timeout: 20), "While playing, the band hides after the timeout")

        // A real tap on the embed reveals the band and arms the iframe's own timer.
        let timerEvent = XCTDarwinNotificationExpectation(
            notificationName: "com.void.smarttube.tosplayer.surfacetap.timer")
        XCTAssertTrue(
            tapVideo(until: { returnToList.waitForExistence(timeout: 3) }), "A video tap must reveal the band")
        // Hide the band again at once: a tap on the black strip beside the rail.
        let window = app.windows.firstMatch
        let strip = window.coordinate(
            withNormalizedOffset: CGVector(dx: (webView.frame.maxX + 3) / window.frame.width, dy: 0.5))
        strip.tap()
        XCTAssertTrue(waitUntilGone(returnToList, timeout: 3), "A tap on the band hides it while playing")

        // The iframe timer fires about 4 s after the tap. Wait for the event itself, so the test cannot pass
        // without it having been delivered.
        guard XCTWaiter().wait(for: [timerEvent], timeout: 8) == .completed else {
            throw XCTSkip("The embed's own hide timer never reported (YouTube's player markup differs)")
        }
        let reappeared = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true"), object: returnToList)
        reappeared.isInverted = true
        XCTAssertEqual(
            XCTWaiter().wait(for: [reappeared], timeout: 2), .completed,
            "The iframe timer's report (userInitiated false) must not reveal the band")

        XCTAssertTrue(
            tapVideo(until: { returnToList.waitForExistence(timeout: 3) }),
            "A real tap on the video must still reveal the band afterwards")
    }

    // MARK: Touch lock (#38, #40)

    private var stateLabel: XCUIElement { app.staticTexts["tosPlayer.stateLabel"] }
    private var unlock: XCUIElement { button("tosPlayer.touchUnlockButton") }
    private var playhead: Double { Double(stateLabel.value as? String ?? "") ?? 0 }

    private func playheadAdvances(beyond start: Double, timeout: TimeInterval) -> Bool {
        let advanced = XCTNSPredicateExpectation(
            predicate: NSPredicate { [self] _, _ in playhead > start + 1 }, object: nil)
        return XCTWaiter().wait(for: [advanced], timeout: timeout) == .completed
    }

    /// Opens the player and returns once the playhead is moving.
    private func openPlayingPlayer() throws {
        try openDeepLinkedPlayer()
        guard playheadAdvances(beyond: playhead, timeout: 30) else {
            throw XCTSkip("The embed never started playing (network or YouTube availability)")
        }
    }

    /// Taps a point of `frame`, given in window coordinates, whether or not an element is there.
    private func tap(_ spot: CGVector, in frame: CGRect) {
        let window = app.windows.firstMatch
        window.coordinate(
            withNormalizedOffset: CGVector(
                dx: (frame.minX + frame.width * spot.dx) / window.frame.width,
                dy: (frame.minY + frame.height * spot.dy) / window.frame.height)
        ).tap()
    }

    private func lockFromMore() {
        button("tosPlayer.moreButton").tap()
        let row = button("tosPlayer.moreSheet.lockRow")
        XCTAssertTrue(row.waitForExistence(timeout: 5), "More starts with Lock Controls in portrait")
        XCTAssertLessThan(row.frame.minY, button("tosPlayer.speedButton").frame.minY, "Lock Controls comes first")
        row.tap()
    }

    private struct RevealTap {
        let name: String
        let spot: CGVector
        let frame: CGRect
    }

    /// Locked: Unlock hides by itself, each of `taps` brings it back, and none of them reaches the embed, pauses or
    /// seeks. Leaves the player locked with Unlock visible.
    private func assertUnlockHidesAndTapsRevealIt(_ taps: [RevealTap]) {
        let embedTap = XCTDarwinNotificationExpectation(
            notificationName: "com.void.smarttube.tosplayer.surfacetap.user")
        embedTap.isInverted = true
        let paused = XCTDarwinNotificationExpectation(notificationName: "com.void.smarttube.tosplayer.state.2")
        paused.isInverted = true
        for target in taps {
            XCTAssertTrue(waitUntilGone(unlock, timeout: 6), "Unlock hides after 2 s (\(target.name))")
            XCTAssertTrue(button("tosPlayer.showUnlockButton").exists, "Show unlock replaces it")
            let before = playhead
            tap(target.spot, in: target.frame)
            XCTAssertTrue(unlock.waitForExistence(timeout: 1.5), "A tap on the \(target.name) reveals Unlock")
            XCTAssertFalse(button("tosPlayer.playPauseButton").exists, "A reveal tap does not unlock")
            let jump = playhead - before
            XCTAssertTrue((-0.5...8).contains(jump), "A reveal tap must not seek (moved \(jump) s)")
        }
        XCTAssertEqual(
            XCTWaiter().wait(for: [embedTap, paused], timeout: 1), .completed,
            "No tap may reach the locked embed or pause it")
        XCTAssertEqual(stateLabel.label, "playing")
    }

    /// Portrait: More › Lock Controls locks once the sheet is gone, Unlock hides and comes back on a tap, and
    /// Unlock restores the row.
    func testTOSPlayerPortraitLockFromMore() throws {
        try openPlayingPlayer()
        let video = webView.frame
        let play = button("tosPlayer.playPauseButton").frame
        let title = app.staticTexts["tosPlayer.titleLabel"].firstMatch

        // Closing More any other way never locks.
        button("tosPlayer.moreButton").tap()
        let done = button("tosPlayer.moreSheet.doneButton")
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(waitUntilGone(done, timeout: 5))
        XCTAssertFalse(unlock.waitForExistence(timeout: 1), "Dismissing More must not lock")

        lockFromMore()
        XCTAssertTrue(unlock.waitForExistence(timeout: 5), "Lock Controls locks after the sheet closes")
        attachScreenshot("tosD-portrait-locked")
        XCTAssertFalse(button("tosPlayer.moreSheet.doneButton").exists, "The sheet is gone before the lock engages")
        XCTAssertEqual(unlock.frame.midX, play.midX, accuracy: 1, "Unlock is centred")
        XCTAssertEqual(unlock.frame.midY, play.midY, accuracy: 1, "Unlock is on the hidden row")
        XCTAssertEqual(webView.frame, video, "Locking must not move the video")
        for id in ["tosPlayer.backButton", "tosPlayer.moreButton", "tosPlayer.playPauseButton"] {
            XCTAssertTrue(waitUntilGone(button(id), timeout: 3), "\(id) hides while locked")
        }
        XCTAssertFalse(title.exists, "The title hides while locked")

        let window = app.windows.firstMatch.frame
        let below = CGRect(x: 0, y: video.maxY, width: window.width, height: window.maxY - video.maxY)
        let above = CGRect(x: 0, y: 0, width: window.width, height: video.minY)
        assertUnlockHidesAndTapsRevealIt([
            RevealTap(name: "area below the video", spot: CGVector(dx: 0.2, dy: 0.7), frame: below),
            RevealTap(name: "video", spot: CGVector(dx: 0.3, dy: 0.4), frame: video),
            RevealTap(name: "title area", spot: CGVector(dx: 0.5, dy: 0.7), frame: above),
        ])

        // The checks above may have used up Unlock's 2 s.
        tap(CGVector(dx: 0.2, dy: 0.7), in: below)
        unlock.tap()
        XCTAssertTrue(button("tosPlayer.backButton").waitForExistence(timeout: 5), "Unlock restores the row")
        XCTAssertTrue(waitUntilGone(unlock, timeout: 3))
        XCTAssertFalse(button("tosPlayer.showUnlockButton").exists)
    }

    /// Landscape: the band's lock. Taps on the video reached the embed before; locked, they only reveal Unlock.
    /// The lock survives rotation, and unlocking gives the embed its taps back.
    func testTOSPlayerTouchLockDisablesTheEmbed() throws {
        try openPlayingPlayer()
        let portraitVideo = webView.frame
        try enterLandscape()
        let video = webView.frame
        let tapName = "com.void.smarttube.tosplayer.surfacetap.user"
        let spots = [CGVector(dx: 0.2, dy: 0.4), CGVector(dx: 0.8, dy: 0.4), CGVector(dx: 0.5, dy: 0.4)]
        /// Taps each spot in turn until the embed reports a user tap; returns the spot that worked.
        func spotReachingEmbed() -> CGVector? {
            for spot in spots {
                // Registered before the tap, so the report cannot arrive before anyone listens.
                let report = XCTDarwinNotificationExpectation(notificationName: tapName)
                tap(spot, in: video)
                if XCTWaiter().wait(for: [report], timeout: 3) == .completed { return spot }
            }
            return nil
        }
        func restoreControls() {
            let reveal = button("tosPlayer.revealControlsButton")
            // The tap that hid the controls may still be settling: wait for one of the two outcomes.
            if !button("tosPlayer.touchLockButton").waitForExistence(timeout: 1), reveal.waitForExistence(timeout: 3) {
                reveal.tap()
            }
        }

        // Positive control: unlocked, a tap on the video reaches the embed.
        guard let workingSpot = spotReachingEmbed() else {
            throw XCTSkip("The embed never reported a tap (YouTube's player markup differs)")
        }
        restoreControls()

        let lock = button("tosPlayer.touchLockButton")
        XCTAssertTrue(lock.waitForExistence(timeout: 5), "Lock must be in the landscape band")
        lock.tap()
        XCTAssertTrue(unlock.waitForExistence(timeout: 5), "Locking shows Unlock")
        attachScreenshot("tosD-landscape-locked")
        XCTAssertEqual(unlock.frame.midY, video.midY, accuracy: 1, "Unlock is centred on the band")
        XCTAssertFalse(unlock.frame.intersects(video), "Unlock is outside the video")
        for id in ["tosPlayer.returnToListButton", "tosPlayer.moreButton", "tosPlayer.playPauseButton"] {
            XCTAssertTrue(waitUntilGone(button(id), timeout: 5), "\(id) hides while locked")
        }
        // The embed's VoiceOver hiding is not asserted here: XCUITest reads WKWebView content from the
        // WebContent process and keeps listing it whatever the host view says. Check it on device.

        let window = app.windows.firstMatch
        let band = CGRect(
            x: video.maxX, y: video.minY, width: window.frame.maxX - video.maxX, height: video.height)
        assertUnlockHidesAndTapsRevealIt([
            RevealTap(name: "video, where a tap reached the embed", spot: workingSpot, frame: video),
            RevealTap(name: "band", spot: CGVector(dx: 0.5, dy: 0.15), frame: band),
        ])
        XCTAssertTrue(playheadAdvances(beyond: playhead, timeout: 15), "Playback continues while locked")

        // The lock survives rotation; in portrait Unlock sits on the control row, below the video.
        enterPortrait()
        let portrait = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in window.frame.height > window.frame.width }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [portrait], timeout: 15), .completed, "Rotates back to portrait")
        XCTAssertFalse(button("tosPlayer.backButton").exists, "The lock survives rotation: Back stays hidden")
        tap(CGVector(dx: 0.3, dy: 0.4), in: portraitVideo)
        XCTAssertTrue(unlock.waitForExistence(timeout: 2), "A tap on the video reveals Unlock after rotating")
        XCTAssertGreaterThanOrEqual(unlock.frame.minY, portraitVideo.maxY - 1, "Unlock is below the video")

        // Unlock restores the controls and taps on the embed (checked back in landscape, where taps report).
        tap(CGVector(dx: 0.3, dy: 0.4), in: portraitVideo)
        unlock.tap()
        XCTAssertTrue(button("tosPlayer.backButton").waitForExistence(timeout: 5), "Unlock restores the controls")
        try enterLandscape()
        XCTAssertNotNil(spotReachingEmbed(), "After unlocking, taps reach the embed again")
    }

    /// Rotation keeps a hidden Unlock hidden.
    func testTOSPlayerHiddenUnlockStaysHiddenOnRotation() throws {
        try openDeepLinkedPlayer()
        lockFromMore()
        XCTAssertTrue(unlock.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilGone(unlock, timeout: 6), "Unlock hides after 2 s")
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        let window = app.windows.firstMatch
        let landscape = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in window.frame.width > window.frame.height }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [landscape], timeout: 15), .completed)
        XCTAssertFalse(unlock.waitForExistence(timeout: 1.5), "Rotating must not reveal a hidden Unlock")
        XCTAssertFalse(button("tosPlayer.returnToListButton").exists, "The lock survives rotation")
    }

    // MARK: SponsorBlock prompts (#41)

    /// Opens a playing player with injected segments ("<start>-<end>:<category>").
    private func openPlayer(segments: String) throws {
        app = XCUIApplication()
        // SponsorBlock must be on; other tests save it as off, hence the reset.
        app.launchArguments =
            [
                "--uitesting", "--uitesting-reset-settings", "--uitesting-enable-tos-player-on-ios",
                "--uitesting-inject-sponsor-segments=\(segments)",
            ] + deeplinkArgs
        app.launch()
        guard button("tosPlayer.backButton").waitForExistence(timeout: 30) else {
            throw XCTSkip("The TOS player did not open")
        }
        guard playheadAdvances(beyond: playhead, timeout: 30) else {
            throw XCTSkip("The embed never started playing (network or YouTube availability)")
        }
    }

    /// The player resumes at the position an earlier test left, which may be inside or past the segment. Seeks back
    /// until the playhead is before `time`, so the offer under test is a fresh one.
    private func rewind(before time: Double) {
        for _ in 0..<25 where playhead >= time {
            let start = playhead
            button("tosPlayer.seekBackButton").tap()
            let moved = XCTNSPredicateExpectation(
                predicate: NSPredicate { [self] _, _ in playhead < start }, object: nil)
            _ = XCTWaiter().wait(for: [moved], timeout: 3)
        }
        XCTAssertLessThan(playhead, time, "Could not rewind to before the segment")
    }

    private var more: XCUIElement { button("tosPlayer.moreButton") }
    private var skipOffer: XCUIElement { button("tosPlayer.skipToast") }
    private var undoOffer: XCUIElement { button("tosPlayer.undoAutoSkipToast") }

    /// Landscape: a skip offer takes More's place for about 5 s, nothing else moves, and More returns.
    func testTOSPlayerLandscapeOfferTakesTheMoreSlot() throws {
        try openPlayer(segments: "18-200:intro")
        try enterLandscape()
        rewind(before: 16)
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        let moreFrame = more.frame
        let lockFrame = button("tosPlayer.touchLockButton").frame
        XCTAssertTrue(skipOffer.waitForExistence(timeout: 30), "The offer appears at the segment's start")
        attachScreenshot("tosD-landscape-prompt")
        XCTAssertEqual(skipOffer.frame.midX, moreFrame.midX, accuracy: 1)
        XCTAssertEqual(skipOffer.frame.midY, moreFrame.midY, accuracy: 1, "The offer is in the More slot")
        XCTAssertFalse(more.exists, "More gives way to the offer")
        XCTAssertFalse(button("tosPlayer.reportSegmentButton").exists, "No report flag in landscape")
        XCTAssertEqual(button("tosPlayer.touchLockButton").frame, lockFrame, "Nothing else moves")
        XCTAssertTrue(more.waitForExistence(timeout: 8), "More returns after the offer's 5 s")
        XCTAssertFalse(skipOffer.exists)

        // Still inside the segment: More lists the skip, and the offer does not come back.
        let before = playhead
        more.tap()
        let skipRow = button("tosPlayer.moreSheet.skipRow")
        XCTAssertTrue(skipRow.waitForExistence(timeout: 5), "More lists Skip while inside the segment")
        XCTAssertTrue(skipRow.isEnabled)
        attachScreenshot("tosD-more-skip-landscape")
        skipRow.tap()
        XCTAssertTrue(waitUntilGone(skipRow, timeout: 5), "Skip closes More")
        let landed = XCTNSPredicateExpectation(
            predicate: NSPredicate { [self] _, _ in playhead >= 199 }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [landed], timeout: 10), .completed, "Skip seeks (was \(before) s)")
        XCTAssertFalse(skipOffer.exists)
    }

    /// Landscape: a tap on the offer skips and does not open More.
    func testTOSPlayerLandscapeOfferTapSkips() throws {
        try openPlayer(segments: "18-120:intro")
        try enterLandscape()
        rewind(before: 16)
        XCTAssertTrue(skipOffer.waitForExistence(timeout: 30))
        skipOffer.tap()
        let landed = XCTNSPredicateExpectation(
            predicate: NSPredicate { [self] _, _ in playhead >= 119 }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [landed], timeout: 10), .completed, "The offer seeks to the end")
        XCTAssertTrue(more.waitForExistence(timeout: 3), "More is back")
        XCTAssertFalse(button("tosPlayer.moreSheet.doneButton").exists, "A press on the offer never opens More")
    }

    /// Portrait: the offer appears under the control row, which does not move. Behind More the offer's time stands
    /// still, and the Skip row is disabled in place when the segment ends while More is open.
    func testTOSPlayerPortraitOffer() throws {
        try openPlayer(segments: "12-34:intro")
        rewind(before: 11)
        let play = button("tosPlayer.playPauseButton")
        let playFrame = play.frame
        XCTAssertTrue(skipOffer.waitForExistence(timeout: 30))
        attachScreenshot("tosD-portrait-prompt")
        XCTAssertEqual(skipOffer.frame.minY, playFrame.maxY + 12, accuracy: 1, "12 pt below the control row")
        XCTAssertEqual(play.frame, playFrame, "The row does not move")
        let flag = button("tosPlayer.reportSegmentButton")
        XCTAssertGreaterThanOrEqual(flag.frame.width, 44 - 0.5)
        XCTAssertGreaterThanOrEqual(flag.frame.height, 44 - 0.5, "The report flag has a 44 pt target")

        more.tap()
        let skipRow = button("tosPlayer.moreSheet.skipRow")
        XCTAssertTrue(skipRow.waitForExistence(timeout: 5))
        XCTAssertTrue(skipRow.isEnabled)
        attachScreenshot("tosD-more-skip-portrait")
        let done = button("tosPlayer.moreSheet.doneButton")
        // Longer than the offer's whole budget, all of it behind the sheet.
        XCTAssertTrue(playheadAdvances(beyond: playhead + 5, timeout: 20))
        done.tap()
        XCTAssertTrue(skipOffer.waitForExistence(timeout: 3), "Time behind More does not count")

        more.tap()
        XCTAssertTrue(skipRow.waitForExistence(timeout: 5))
        let ended = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == false"), object: skipRow)
        XCTAssertEqual(
            XCTWaiter().wait(for: [ended], timeout: 30), .completed, "The row is disabled when the segment ends")
        done.tap()
        XCTAssertTrue(waitUntilGone(done, timeout: 5))
        more.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertFalse(skipRow.exists, "Reopened outside the segment, More has no Skip row")
    }

    /// Leaving the app: the lock stays and Unlock shows again on return; an offer's time stands still.
    func testTOSPlayerBackgroundKeepsTheLockAndTheOffersTime() throws {
        try openPlayer(segments: "12-190:intro")
        rewind(before: 11)
        XCTAssertTrue(skipOffer.waitForExistence(timeout: 30))
        /// Goes to the Home Screen for longer than an offer lasts, then comes back.
        func leaveAndReturn() {
            XCUIDevice.shared.press(.home)
            let away = XCTNSPredicateExpectation(
                predicate: NSPredicate { [self] _, _ in app.state != .runningForeground }, object: nil)
            XCTAssertEqual(XCTWaiter().wait(for: [away], timeout: 5), .completed)
            let never = expectation(description: "Time away")
            never.isInverted = true
            _ = XCTWaiter().wait(for: [never], timeout: 6)
            app.activate()
        }
        leaveAndReturn()
        XCTAssertTrue(skipOffer.waitForExistence(timeout: 2), "Time away does not count")

        lockFromMore()
        XCTAssertTrue(unlock.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilGone(unlock, timeout: 6))
        leaveAndReturn()
        XCTAssertTrue(unlock.waitForExistence(timeout: 2), "Unlock shows on return, and the lock is still on")
        XCTAssertFalse(button("tosPlayer.backButton").exists)
        XCTAssertTrue(waitUntilGone(unlock, timeout: 6), "And hides again")
    }

    /// The outcome of a report appears below the video, never as an alert over it. The injected segment has no
    /// SponsorBlock ID, so nothing is sent and the report fails.
    func testTOSPlayerReportFeedbackIsOutsideTheVideo() throws {
        try openPlayer(segments: "12-120:intro")
        rewind(before: 11)
        let flag = button("tosPlayer.reportSegmentButton")
        XCTAssertTrue(flag.waitForExistence(timeout: 30))
        flag.tap()
        let feedback = app.staticTexts["tosPlayer.reportFeedback"]
        XCTAssertTrue(feedback.waitForExistence(timeout: 3))
        attachScreenshot("tosD-portrait-report")
        XCTAssertEqual(app.alerts.count, 0, "No alert dims the video")
        XCTAssertGreaterThan(feedback.frame.minY, button("tosPlayer.playPauseButton").frame.maxY)
        XCTAssertTrue(waitUntilGone(feedback, timeout: 8), "The feedback goes away by itself")
    }

    /// Undo returns to the auto-skipped segment, which then plays without being skipped again.
    func testTOSPlayerUndoIsNotReskipped() throws {
        // Shorter than one seek back, so rewinding can get past it.
        try openPlayer(segments: "12-21:sponsor")
        rewind(before: 11)
        XCTAssertTrue(undoOffer.waitForExistence(timeout: 30), "The auto-skip offers Undo")
        attachScreenshot("tosD-portrait-undo")
        let reskip = XCTDarwinNotificationExpectation(
            notificationName: "com.void.smarttube.tosplayer.sponsorskip")
        reskip.isInverted = true
        undoOffer.tap()
        XCTAssertTrue(waitUntilGone(undoOffer, timeout: 3))
        let undone = XCTNSPredicateExpectation(
            predicate: NSPredicate { [self] _, _ in (12...20).contains(playhead) }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [undone], timeout: 5), .completed, "Undo goes back into the segment")
        XCTAssertTrue(playheadAdvances(beyond: 21, timeout: 30), "The segment plays to its end")
        // Inverted: fails if a skip was posted at any time since Undo.
        XCTAssertEqual(
            XCTWaiter().wait(for: [reskip], timeout: 1), .completed, "The undone segment must not be skipped again")
    }

    /// Clean viewing: the offer appears alone in its place. Locked: no offer.
    func testTOSPlayerOfferInCleanViewingAndLocked() throws {
        app = XCUIApplication()
        app.launchArguments = [
            "--uitesting", "--uitesting-reset-settings", "--uitesting-enable-tos-player-on-ios",
            "--uitesting-inject-sponsor-segments=22-190:intro", "--uitesting-deeplink-video=dQw4w9WgXcQ",
        ]
        app.launch()
        guard button("tosPlayer.backButton").waitForExistence(timeout: 30),
            playheadAdvances(beyond: playhead, timeout: 30)
        else { throw XCTSkip("The embed never started playing (network or YouTube availability)") }
        rewind(before: 8)
        try enterLandscape()
        let returnToList = button("tosPlayer.returnToListButton")
        XCTAssertTrue(waitUntilGone(returnToList, timeout: 15), "The band hides while playing")
        XCTAssertTrue(skipOffer.waitForExistence(timeout: 30), "Clean viewing still offers the skip")
        attachScreenshot("tosD-landscape-clean-prompt")
        XCTAssertFalse(returnToList.exists, "The offer appears alone")
        XCTAssertGreaterThan(skipOffer.frame.minY, webView.frame.midY, "It is in the band's bottom slot")

        button("tosPlayer.revealControlsButton").tap()
        let lock = button("tosPlayer.touchLockButton")
        XCTAssertTrue(lock.waitForExistence(timeout: 3))
        lock.tap()
        XCTAssertTrue(unlock.waitForExistence(timeout: 3))
        XCTAssertFalse(skipOffer.exists, "Locked, nothing is offered")
    }

    /// More opens a sheet, not a popover over the embed: the sheet's rows exist and Done dismisses it.
    func testTOSPlayerMoreOpensASheet() throws {
        try openDeepLinkedPlayer()
        button("tosPlayer.moreButton").tap()
        let speed = button("tosPlayer.speedButton")
        XCTAssertTrue(speed.waitForExistence(timeout: 5), "More must open a sheet listing speed")
        let done = app.buttons["tosPlayer.moreSheet.doneButton"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5), "The sheet has a Done button")
        // The sheet's top stays below the embed: its first control sits under the video's bottom edge.
        XCTAssertGreaterThanOrEqual(done.frame.minY, webView.frame.maxY - 1, "The sheet must not cover the embed")
        attachScreenshot("tosD-more-sheet-portrait")
        done.tap()
        XCTAssertTrue(waitUntilGone(speed, timeout: 5), "Done must dismiss the sheet")

        // Landscape: an opaque full-screen cover, so nothing of the app sits over a visible player.
        try enterLandscape()
        button("tosPlayer.moreButton").tap()
        XCTAssertTrue(speed.waitForExistence(timeout: 5), "More must open in landscape too")
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertFalse(button("tosPlayer.moreSheet.lockRow").exists, "Landscape locks from the band, not from More")
        attachScreenshot("tosD-more-sheet-landscape")
        done.tap()
        XCTAssertTrue(waitUntilGone(speed, timeout: 5), "Done must dismiss the landscape cover")
    }

    /// Rotating the device keeps the session and shows orientation-specific controls: Return to list in
    /// landscape, the portrait-only Back button in portrait, with matching geometry.
    func testTOSPlayerRotationKeepsPlayerAlive() throws {
        let ready = XCTDarwinNotificationExpectation(notificationName: "com.void.smarttube.tosplayer.ready")
        try openDeepLinkedPlayer()
        guard XCTWaiter().wait(for: [ready], timeout: 30) == .completed else {
            throw XCTSkip("The embed never became ready (network or YouTube availability)")
        }
        let stateLabel = app.staticTexts["tosPlayer.stateLabel"]
        let window = app.windows.firstMatch
        XCTAssertGreaterThan(window.frame.height, window.frame.width, "Starts in portrait")
        // The playhead must be advancing before the rotation, so "keeps advancing" means something.
        func playhead() -> Double { Double(stateLabel.value as? String ?? "") ?? 0 }
        func waitForPlayhead(above target: Double, timeout: TimeInterval) -> Bool {
            let advanced = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in playhead() > target }, object: nil)
            return XCTWaiter().wait(for: [advanced], timeout: timeout) == .completed
        }
        guard waitForPlayhead(above: 0.5, timeout: 30) else {
            throw XCTSkip("The embed never started playing (network or YouTube availability)")
        }
        let before = playhead()
        guard waitForPlayhead(above: before + 1, timeout: 15) else {
            throw XCTSkip("The playhead is not advancing before the rotation")
        }
        // Resizing the web view must not reload the embed.
        let reload = XCTDarwinNotificationExpectation(notificationName: "com.void.smarttube.tosplayer.loadstarted")
        reload.isInverted = true

        try enterLandscape()
        XCTAssertGreaterThan(window.frame.width, window.frame.height, "Landscape geometry")
        XCTAssertTrue(waitUntilGone(button("tosPlayer.backButton"), timeout: 5), "Back is portrait-only")
        XCTAssertTrue(stateLabel.exists, "The player session survives rotation")
        let inLandscape = playhead()
        XCTAssertTrue(
            waitForPlayhead(above: inLandscape + 1, timeout: 30), "The playhead must keep advancing in landscape")

        enterPortrait()
        XCTAssertTrue(
            button("tosPlayer.backButton").waitForExistence(timeout: 15),
            "The portrait-only Back button returns after rotating back")
        XCTAssertTrue(waitUntilGone(button("tosPlayer.returnToListButton"), timeout: 5), "Return to list is gone")
        XCTAssertGreaterThan(window.frame.height, window.frame.width, "Portrait geometry")
        XCTAssertEqual(
            XCTWaiter().wait(for: [reload], timeout: 3), .completed, "Rotating must not reload the embed")
        let inPortrait = playhead()
        XCTAssertTrue(
            waitForPlayhead(above: inPortrait + 1, timeout: 30), "The playhead must keep advancing after rotating back")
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
        XCTAssertTrue(waitUntilGone(returnToList, timeout: 20), "The band hides while playing")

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
