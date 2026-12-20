import XCTest

// AGENT-POST-RUN-CHECK: ui-tests-with-logs
//
// After every run of this file, load .github/skills/ui-tests-with-logs/SKILL.md
// and inspect the extracted device log.
//
// For test_InitialHomeLoad_NoDuplicateCards / test_AfterPagination_NoDuplicateCards:
//
// LEGITIMATE skip:
//   - Network unavailable — no cards loaded.
//     Device log should show: InnerTube network error or no /browse response.
//
// BUG skip (must fix before closing):
//   - Home feed loaded but duplicate IDs detected → regression in feed dedup logic.

// MARK: - HomeFeedAndSettingsUITests
//
// Merged from: HomeFeedNoDuplicatesUITests + SettingsUITests
// (testSignInButtonVisibleWhenSignedOut relaunches with --uitesting-sign-out and
//  is kept separately in SettingsUITests.swift to avoid corrupting shared state)
//
// Single launch args: --uitesting --uitesting-reset-settings
// Home feed tests run after settings tests alphabetically (test_ sorts after testA-Z).
// Settings tests restore any toggle state they change so order is safe.

final class HomeFeedAndSettingsUITests: XCTestCase {

    private static var sharedApp: XCUIApplication!

    // MARK: - Lifecycle

    override class func setUp() {
        super.setUp()
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting", "--uitesting-reset-settings"]
        app.launch()
        sharedApp = app
    }

    override class func tearDown() {
        sharedApp?.terminate()
        sharedApp = nil
        super.tearDown()
    }

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        #if os(iOS)
        XCUIDevice.shared.orientation = .portrait
        #endif
        // Close full-screen player if a previous test left it open.
        let playerBack = app.buttons["player.backButton"].firstMatch
        if playerBack.waitForExistence(timeout: 2), playerBack.isHittable {
            playerBack.tap()
            waitUntilGone(playerBack)
        }
        // Close mini-player if present.
        let miniClose = app.buttons["miniPlayer.closeButton"].firstMatch
        if miniClose.waitForExistence(timeout: 2), miniClose.isHittable {
            miniClose.tap()
        }
        // If a NavigationStack sub-screen is showing (e.g. Settings → Visible Sections),
        // the tab bar is hidden underneath it and tapTab() will fail. Pop back to root
        // so the tab bar becomes hittable before each test starts.
        let homeTab = app.tabBars.buttons["Home"]
        if !homeTab.waitForExistence(timeout: 1) || !homeTab.isHittable {
            let navBack = app.navigationBars.buttons.firstMatch
            if navBack.waitForExistence(timeout: 2), navBack.isHittable {
                navBack.tap()
                let hittable = NSPredicate(format: "exists == true AND hittable == true")
                _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: hittable, object: homeTab)], timeout: 5)
            }
        }
    }

    // MARK: - Helpers

    /// Waits (bounded) until `element` no longer exists; replaces fixed sleeps.
    private func waitUntilGone(_ element: XCUIElement, timeout: TimeInterval = 5) {
        let gone = NSPredicate(format: "exists == false")
        _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: gone, object: element)], timeout: timeout)
    }

    private var app: XCUIApplication { Self.sharedApp }

    private func openSettings() {
        UITestHelpers.tapTab(named: "Settings", in: app)
        // #11: Settings has sub-pages, and the tab bar stays visible over them, so a previous test may have left
        // one open. Pop back to the root.
        var pops = 0
        while !app.navigationBars["Settings"].waitForExistence(timeout: 1) && pops < 3 {
            let back = app.navigationBars.buttons.firstMatch
            guard back.exists else { break }
            back.tap()
            pops += 1
        }
    }

    /// Collects all currently visible `video.card.*` element identifiers.
    ///
    /// SwiftUI propagates `.accessibilityIdentifier("video.card.<id>")` set on a
    /// VideoCardView wrapper to ALL leaf accessibility elements within the card
    /// (thumbnail image + every text label). To avoid false duplicates we query
    /// only `.image` elements — each card has exactly one thumbnail image that
    /// receives the card's identifier, giving us one entry per card.
    /// Identifiers of controls inside a card; everything else prefixed `video.card.` is a card container.
    /// One element per video card (#4: the card is an accessibility container named `video.card.<id>`).
    private func cardContainers() -> XCUIElementQuery {
        UITestHelpers.videoCardContainers(in: app)
    }

    private func visibleCardIdentifiers() -> [String] {
        let cards = cardContainers()
        return (0..<cards.count).map { cards.element(boundBy: $0).identifier }
    }

    /// Returns any identifiers that appear more than once in `ids`.
    private func duplicates(in ids: [String]) -> [String] {
        var seen = Set<String>()
        var dupes = [String]()
        for id in ids {
            if !seen.insert(id).inserted { dupes.append(id) }
        }
        return dupes
    }

    // MARK: - Tests (from SettingsUITests)

    func testSettingsTabOpens() {
        openSettings()
        let form = app.collectionViews.firstMatch
        XCTAssertTrue(
            form.waitForExistence(timeout: 5),
            "Settings form should appear after tapping the Settings tab")
    }

    func testPlayerSectionVisible() {
        openSettings()
        // #11: player settings live on the Playback page.
        let form = app.collectionViews.firstMatch
        let playback = form.buttons["settings.playbackLink"]
        UITestHelpers.scrollUntilVisible(playback, in: form)
        XCTAssertTrue(playback.waitForExistence(timeout: 5), "Feed group links to Playback")
        playback.tap()
        XCTAssertTrue(app.navigationBars["Playback"].waitForExistence(timeout: 5))
        let speedRow = app.cells.containing(.staticText, identifier: "Playback Speed").firstMatch
        XCTAssertTrue(
            speedRow.waitForExistence(timeout: 5),
            "'Playback Speed' row must be visible on the Playback page")
    }

    func testHideShortsToggleToggles() {
        openSettings()
        let form = app.collectionViews.firstMatch
        let toggle = form.switches["settings.hideShortsToggle"]
        UITestHelpers.scrollUntilVisible(toggle, in: form)
        XCTAssertTrue(
            toggle.waitForExistence(timeout: 5),
            "settings.hideShortsToggle must be present in the Interface section")
        let before = toggle.value as? String
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
        let after = toggle.value as? String
        XCTAssertNotEqual(
            before, after,
            "Hide Shorts toggle value should change after tapping")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
    }

    func testVisibleSectionsNavigationLinkOpens() {
        openSettings()
        let form = app.collectionViews.firstMatch
        let link = form.cells.containing(.staticText, identifier: "Visible Sections").firstMatch
        // The shared app may have left the form scrolled past it.
        scrollUpUntilVisible(link, in: form)
        UITestHelpers.scrollUntilVisible(link, in: form)
        XCTAssertTrue(
            link.waitForExistence(timeout: 5),
            "'Visible Sections' NavigationLink row must be present in Interface section")
        link.tap()
        let navTitle = app.navigationBars["Visible Sections"].firstMatch
        XCTAssertTrue(
            navTitle.waitForExistence(timeout: 5),
            "Navigating to Visible Sections should show that navigation title")
    }

    func testSponsorBlockToggleEnablesSection() {
        openSettings()
        let form = app.collectionViews.firstMatch
        let toggleQuery = app.switches["settings.sponsorBlockToggle"]
        UITestHelpers.scrollUntilVisible(toggleQuery, in: form)
        XCTAssertTrue(
            toggleQuery.waitForExistence(timeout: 5),
            "settings.sponsorBlockToggle must be present in the SponsorBlock section")

        // #11: the categories are on a sub-page, reached from the Segments row; its summary says Off when disabled.
        let segments = form.buttons["settings.sponsorBlockSegmentsLink"]
        // Tap the switch itself (right edge); a centre tap lands on the label on iOS 26.
        if (toggleQuery.value as? String) == "1" {
            toggleQuery.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
        }
        XCTAssertTrue(segments.waitForExistence(timeout: 5))
        let off = NSPredicate(format: "label CONTAINS 'Off'")
        XCTAssertEqual(
            XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: off, object: segments)], timeout: 5),
            .completed, "The Segments summary says Off: \(segments.label)")

        let enableToggle = app.switches["settings.sponsorBlockToggle"].firstMatch
        XCTAssertTrue(
            enableToggle.waitForExistence(timeout: 5),
            "settings.sponsorBlockToggle must still be present after turning it off")
        enableToggle.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()

        let counts = NSPredicate(format: "label CONTAINS 'skipped'")
        XCTAssertEqual(
            XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: counts, object: segments)], timeout: 5),
            .completed, "Turning SponsorBlock on shows the counts: \(segments.label)")
        segments.tap()
        let excludedChannelsRow = app.buttons
            .matching(NSPredicate(format: "label BEGINSWITH 'Excluded Channels'"))
            .firstMatch
        UITestHelpers.scrollUntilVisible(excludedChannelsRow, in: app.collectionViews.firstMatch)
        XCTAssertTrue(
            excludedChannelsRow.waitForExistence(timeout: 6),
            "SponsorBlock category pickers should appear when SponsorBlock is enabled")
    }

    func testAboutSectionResetButtonVisible() {
        openSettings()
        let form = app.collectionViews.firstMatch
        let resetButton = form.buttons["settings.resetAllButton"]
        UITestHelpers.scrollUntilVisible(resetButton, in: form)
        XCTAssertTrue(
            resetButton.waitForExistence(timeout: 5),
            "settings.resetAllButton should be visible in the About section")
    }

    /// #3: Reset asks first. Cancel keeps a changed setting; confirming restores its default.
    func testResetAllSettingsShowsConfirmation() {
        openSettings()
        let form = app.collectionViews.firstMatch
        let hideShorts = form.switches["settings.hideShortsToggle"]
        let resetButton = form.buttons["settings.resetAllButton"]
        // The popover exposes the action twice in the accessibility tree.
        let confirm = app.buttons["settings.resetAllConfirmButton"].firstMatch

        // Seed a non-default value (Hide Shorts defaults to off). The shared app may have left the
        // form scrolled past the toggle, so look upward first.
        scrollUpUntilVisible(hideShorts, in: form)
        UITestHelpers.scrollUntilVisible(hideShorts, in: form)
        XCTAssertTrue(hideShorts.waitForExistence(timeout: 5), "settings.hideShortsToggle not found")
        if hideShorts.value as? String == "0" {
            hideShorts.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
        }
        XCTAssertEqual(hideShorts.value as? String, "1", "Hide Shorts should be on before the reset")

        // Cancel keeps the setting.
        UITestHelpers.scrollUntilVisible(resetButton, in: form)
        XCTAssertTrue(resetButton.waitForExistence(timeout: 5), "settings.resetAllButton not found")
        resetButton.tap()
        XCTAssertTrue(
            confirm.waitForExistence(timeout: 5),
            "Reset All Settings must ask for confirmation before resetting")
        // iOS 26 presents the dialog as a popover dismissed by tapping outside it; older systems show a
        // Cancel row. The navigation bar is always outside the popover.
        let cancel = app.buttons["settings.resetAllCancelButton"].firstMatch
        if cancel.exists && cancel.isHittable {
            cancel.tap()
        } else {
            app.navigationBars["Settings"].tap()
        }
        waitUntilGone(confirm)
        XCTAssertFalse(confirm.exists, "Cancel must dismiss the confirmation")
        scrollUpUntilVisible(hideShorts, in: form)
        XCTAssertEqual(hideShorts.value as? String, "1", "Cancel must leave settings unchanged")

        // Confirming resets the setting to its default.
        UITestHelpers.scrollUntilVisible(resetButton, in: form)
        resetButton.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Confirmation must reappear")
        confirm.tap()
        waitUntilGone(confirm)
        scrollUpUntilVisible(hideShorts, in: form)
        XCTAssertEqual(hideShorts.value as? String, "0", "Confirmed reset must restore Hide Shorts to off")
    }

    private func scrollUpUntilVisible(_ element: XCUIElement, in scrollView: XCUIElement, maxSwipes: Int = 8) {
        var attempts = 0
        while (!element.exists || !element.isHittable) && attempts < maxSwipes {
            scrollView.swipeDown()
            attempts += 1
        }
    }

    /// #3: Settings shows a navigation bar on iOS so the form cannot scroll under the status bar.
    func testSettingsShowsNavigationBarTitle() {
        openSettings()
        XCTAssertTrue(
            app.navigationBars["Settings"].waitForExistence(timeout: 5),
            "Settings must show its navigation bar with the 'Settings' title on iOS")
    }

    func testAudioOnlyToggleAbsentFromSettings() {
        openSettings()
        let form = app.collectionViews.firstMatch
        XCTAssertTrue(
            form.waitForExistence(timeout: 5),
            "Settings form must be visible")
        for _ in 0..<8 { form.swipeUp() }
        let toggle = form.switches["settings.audioOnlyToggle"]
        XCTAssertFalse(
            toggle.exists,
            "settings.audioOnlyToggle must NOT exist in Settings — it was moved to the player overlay (task #39)")
    }

    /// The "Landscape Always Play" toggle must no longer appear in Settings (moved to in-player lock button).
    /// Moved here from LandscapeLockButtonUITests which uses a deeplink launch profile.
    func testLandscapeAlwaysPlayRemovedFromSettings() {
        openSettings()
        let form = app.collectionViews.firstMatch
        XCTAssertTrue(
            form.waitForExistence(timeout: 5),
            "Settings form must appear")
        var found = false
        var lastFrame = CGRect.zero
        for _ in 0..<20 {
            let toggle = form.switches["settings.landscapeAlwaysPlayToggle"].firstMatch
            if toggle.exists {
                found = true
                break
            }
            let currentFrame = form.frame
            if currentFrame == lastFrame { break }
            lastFrame = currentFrame
            form.swipeUp()
        }
        XCTAssertFalse(
            found,
            "settings.landscapeAlwaysPlayToggle must not appear in Settings — replaced by the in-player lock button")
    }

    // MARK: - Prefer H.264 Codec toggle (iOS-TOS settings cleanup)

    /// The "Prefer H.264 Codec" toggle must not appear on iOS — it only affects the
    /// AVPlayer DASH/HLS pipeline, which TOS (the default iOS player) never uses.
    func testPreferH264ToggleAbsentFromIOSSettings() {
        openSettings()
        let form = app.collectionViews.firstMatch
        XCTAssertTrue(
            form.waitForExistence(timeout: 5),
            "Settings form must be visible")
        var found = false
        var lastFrame = CGRect.zero
        for _ in 0..<20 {
            let toggle = form.switches["settings.preferH264Toggle"].firstMatch
            if toggle.exists {
                found = true
                break
            }
            let currentFrame = form.frame
            if currentFrame == lastFrame { break }
            lastFrame = currentFrame
            form.swipeUp()
        }
        XCTAssertFalse(
            found,
            "settings.preferH264Toggle must not appear on iOS — TOS never reads AppSettings.preferH264")
    }

    // MARK: - Tests (from HomeFeedNoDuplicatesUITests)

    func test_InitialHomeLoad_NoDuplicateCards() throws {
        UITestHelpers.tapTab(named: "Home", in: app)
        guard UITestHelpers.waitForVideoCards(in: app, timeout: 25) != nil else {
            try captureAndSkip("Home feed did not load any cards — likely a network issue.", in: app)
        }
        Thread.sleep(forTimeInterval: 1.0)

        let ids = visibleCardIdentifiers()
        XCTAssertFalse(ids.isEmpty, "Expected at least one video card on the Home feed")

        let dupes = duplicates(in: ids)
        XCTAssertTrue(
            dupes.isEmpty,
            "Duplicate video.card IDs found after initial load: \(dupes.prefix(5)). "
                + "This means the Home feed contains repeated video IDs, which causes blank cells.")
    }

    func test_AfterPagination_NoDuplicateCards() throws {
        UITestHelpers.tapTab(named: "Home", in: app)
        guard UITestHelpers.waitForVideoCards(in: app, timeout: 25) != nil else {
            try captureAndSkip("Home feed did not load any cards — likely a network issue.", in: app)
        }
        Thread.sleep(forTimeInterval: 1.0)

        let scrollView = app.scrollViews.firstMatch
        let hasScrollView = scrollView.waitForExistence(timeout: 5)
        let target = hasScrollView ? scrollView : app.windows.firstMatch

        for _ in 0..<5 {
            target.swipeUp(velocity: .fast)
            Thread.sleep(forTimeInterval: 0.8)
        }
        Thread.sleep(forTimeInterval: 2.0)

        let ids = visibleCardIdentifiers()
        XCTAssertFalse(ids.isEmpty, "Expected video cards to still be present after pagination")

        let dupes = duplicates(in: ids)
        XCTAssertTrue(
            dupes.isEmpty,
            "Duplicate video.card IDs found after pagination: \(dupes.prefix(5)). "
                + "This means loadMore is appending videos that are already in the feed.")
    }

    func test_AllCards_HaveNonEmptyTitles() throws {
        UITestHelpers.tapTab(named: "Home", in: app)
        guard UITestHelpers.waitForVideoCards(in: app, timeout: 25) != nil else {
            try captureAndSkip("Home feed did not load any cards — likely a network issue.", in: app)
        }
        Thread.sleep(forTimeInterval: 1.0)

        // One container per card (#4). Its play button is labelled with the video title, so a blank
        // cell (from ForEach duplicate-ID rendering) shows up as a card without a titled play button.
        let cards = cardContainers()
        let count = cards.count
        XCTAssertGreaterThan(count, 0, "Expected at least one card")

        var blankCardIds = [String]()
        for i in 0..<count {
            let card = cards.element(boundBy: i)
            // The card's own play button must carry the title; More/channel labels don't count.
            let title = UITestHelpers.videoCardTitle(in: card)
            if !title.exists || title.label.trimmingCharacters(in: .whitespaces).isEmpty {
                blankCardIds.append(card.identifier)
            }
        }

        XCTAssertTrue(
            blankCardIds.isEmpty,
            "Cards with blank/missing text: \(blankCardIds.prefix(5)). "
                + "Blank cells usually mean duplicate video IDs reached ForEach.")
    }
}

// MARK: - HomeGuestUITests (#6)

/// Guest Home (#6): opens on Recommended with videos, shows a dismissible sign-in banner, keeps the chip strip
/// still when a visible chip is tapped, and places a titled Shorts shelf inside the scrolling feed.
/// Each test launches its own signed-out app (`--uitesting-sign-out` clears only the in-memory session).
final class HomeGuestUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        #if os(iOS)
        XCUIDevice.shared.orientation = .portrait
        #endif
    }

    override func tearDown() {
        app?.terminate()
        app = nil
        super.tearDown()
    }

    private func launchGuest(resetSettings: Bool = true, extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments =
            ["--uitesting", "--uitesting-sign-out"] + (resetSettings ? ["--uitesting-reset-settings"] : []) + extra
        app.launch()
    }

    private func chip(_ title: String) -> XCUIElement {
        app.scrollViews["home.chipBar"].buttons[title].firstMatch
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func waitUntil(_ format: String, _ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: format), object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    func testGuestOpensOnRecommendedWithVideos() throws {
        launchGuest()
        let recommended = chip("Recommended")
        XCTAssertTrue(recommended.waitForExistence(timeout: 10), "Guests must see a Recommended chip")
        XCTAssertTrue(recommended.isSelected, "Guests should open on Recommended")
        guard UITestHelpers.waitForVideoCards(in: app, timeout: 30) != nil else {
            throw XCTSkip("The public feed did not load (network)")
        }
        XCTAssertFalse(
            app.staticTexts["Sign in to see your feed"].exists, "Guests should see videos, not the sign-in prompt")
    }

    func testTappingVisibleChipDoesNotMoveStrip() {
        launchGuest()
        let home = chip("Home")
        let subscriptions = chip("Subscriptions")
        XCTAssertTrue(subscriptions.waitForExistence(timeout: 10))
        XCTAssertTrue(subscriptions.isHittable, "Subscriptions should be fully visible without scrolling")
        let before = home.frame.minX
        subscriptions.tap()
        XCTAssertTrue(waitUntil("isSelected == true", subscriptions), "The tapped chip should become selected")
        XCTAssertEqual(home.frame.minX, before, accuracy: 0.5, "Tapping a visible chip must not scroll the strip")
    }

    /// #159's section swipe still works, but a swipe on the Shorts shelf scrolls the shelf only (#6).
    func testSectionSwipeIgnoresShortsShelf() throws {
        launchGuest()
        // Positive control on a surface without buttons (guest Home's prompt uses the same swipe): a press that
        // starts on a card's play button is a tap, so cards cannot host this check.
        let home = chip("Home")
        XCTAssertTrue(home.waitForExistence(timeout: 10))
        home.tap()
        let prompt = app.staticTexts["Sign in to see your feed"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 10))
        let window = app.windows.firstMatch
        let y = (prompt.frame.minY - 120) / window.frame.height
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: y))
            .press(
                forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: y)),
                withVelocity: .default, thenHoldForDuration: 0)
        XCTAssertTrue(
            waitUntil("isSelected == true", chip("Recommended")), "Swiping left on Home should open Recommended")

        guard UITestHelpers.waitForVideoCards(in: app, timeout: 30) != nil else {
            throw XCTSkip("The public feed did not load (network)")
        }
        let shelf = element("recommended.shortsRow")
        guard shelf.waitForExistence(timeout: 20) else { throw XCTSkip("No Shorts loaded (network)") }
        let feed = app.scrollViews.containing(NSPredicate(format: "identifier == 'recommended.shortsRow'")).firstMatch
        UITestHelpers.scrollUntilVisible(shelf, in: feed)
        let start = shelf.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.2))
        start.press(
            forDuration: 0.05, thenDragTo: shelf.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.2)),
            withVelocity: .default, thenHoldForDuration: 0)
        XCTAssertTrue(chip("Recommended").isSelected, "Swiping the Shorts shelf must not switch sections")
    }

    func testSignInBannerDismissalSurvivesRelaunchAndReset() {
        launchGuest()
        XCTAssertTrue(element("home.signInBanner").waitForExistence(timeout: 10), "Guests should see the banner")
        app.buttons["home.signInBanner.dismiss"].tap()
        XCTAssertTrue(waitUntil("exists == false", element("home.signInBanner")), "Dismiss should hide the banner")

        // Relaunch without resetting settings: the dismissal is remembered on the device.
        app.terminate()
        launchGuest(resetSettings: false)
        XCTAssertTrue(chip("Recommended").waitForExistence(timeout: 10))
        XCTAssertFalse(element("home.signInBanner").exists, "A dismissed banner must stay hidden after relaunch")

        // Reset All Settings brings it back.
        UITestHelpers.tapTab(named: "Settings", in: app)
        let form = app.collectionViews.firstMatch
        let reset = form.buttons["settings.resetAllButton"]
        UITestHelpers.scrollUntilVisible(reset, in: form, maxSwipes: 15)
        XCTAssertTrue(reset.waitForExistence(timeout: 5), "settings.resetAllButton not found")
        reset.tap()
        let confirm = app.buttons["settings.resetAllConfirmButton"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        UITestHelpers.tapTab(named: "Home", in: app)
        XCTAssertTrue(
            element("home.signInBanner").waitForExistence(timeout: 10), "Reset All Settings should restore the banner")
    }

    func testShortsShelfSitsInFeedAndSeeAllOpensShorts() throws {
        launchGuest(extra: ["--uitesting-enable-shorts"])
        guard UITestHelpers.waitForVideoCards(in: app, timeout: 30) != nil else {
            throw XCTSkip("The public feed did not load (network)")
        }
        let shelf = element("recommended.shortsRow")
        guard shelf.waitForExistence(timeout: 30) else { throw XCTSkip("No Shorts loaded (network)") }

        // The shelf follows the third ordinary video (one column on iPhone portrait) and is not pinned on top.
        // The vertical feed is the scroll view that contains the shelf (the shelf is itself a horizontal one).
        let feed = app.scrollViews.containing(NSPredicate(format: "identifier == 'recommended.shortsRow'")).firstMatch
        let cards = UITestHelpers.videoCardContainers(in: app)
        XCTAssertGreaterThanOrEqual(cards.count, 3, "Expected at least three ordinary videos")
        XCTAssertLessThanOrEqual(
            cards.element(boundBy: 2).frame.maxY, shelf.frame.minY + 1, "The shelf should follow the third video")
        if cards.count > 3 {
            XCTAssertGreaterThanOrEqual(
                cards.element(boundBy: 3).frame.minY, shelf.frame.maxY - 1, "The fourth video should follow the shelf")
        }

        // It scrolls with the feed.
        UITestHelpers.scrollUntilVisible(shelf, in: feed)
        let shownAt = shelf.frame.minY
        feed.swipeUp()
        XCTAssertLessThan(shelf.frame.minY, shownAt, "The shelf should scroll away with the feed")

        // See all opens the dedicated Shorts section. Scroll back above the shelf, then down to See all.
        feed.swipeDown()
        feed.swipeDown()
        let seeAll = app.buttons["home.shortsShelf.seeAll"]
        UITestHelpers.scrollUntilVisible(seeAll, in: feed)
        XCTAssertTrue(seeAll.waitForExistence(timeout: 5), "See all should show when the Shorts section is enabled")
        seeAll.tap()
        XCTAssertTrue(waitUntil("isSelected == true", chip("Shorts"), timeout: 10), "See all should select Shorts")
    }
}
