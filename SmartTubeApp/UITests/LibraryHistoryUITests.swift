// LibraryHistoryUITests.swift
// All tests merged into LibraryUITests.swift (Group 5).
// See LibraryUITests for testHistorySegmentVisible, testHistoryNavigationDoesNotCrash,
// testHistorySegmentShowsFeed, testNoErrorAlertOnHistoryLoad, testHistoryScrollLoadsMore,
// testTappingVideoFromHistoryOpensPlayer, testHistoryScrollRestorationAfterPlayback.
//
// This file also hosts `AccessibilityAuditUITests` (#14); its triage rule table is in LibraryPlaylistsUITests.swift.
// UI-test files are explicit project file references, so the audit shares two existing files.

import XCTest

#if os(iOS)

// `performAccessibilityAudit()` (iOS 17+) on each main screen at the default text size and at the largest
// accessibility size (AX-XXXL). Every issue must match a narrow rule of `AuditRules` (a defect in our UI that is
// listed, or a verified non-defect); anything else fails. One test per screen and size.
final class AccessibilityAuditUITests: XCTestCase {

    private static let axSize = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    private static let nativePlayer = [
        "--uitesting-disable-tos-player-on-ios", "--uitesting-deeplink-video=dQw4w9WgXcQ", "--uitesting-show-controls",
    ]
    private static let videoID = "dQw4w9WgXcQ"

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

    // MARK: Launch and audit

    private func launch(_ extra: [String], ax: Bool) {
        app?.terminate()
        app = XCUIApplication()
        app.launchArguments += ["--uitesting", "--uitesting-reset-settings", "--uitesting-sign-out"] + extra
        if ax { app.launchArguments += Self.axSize }
        app.launch()
    }

    private func observation(_ issue: XCUIAccessibilityAuditIssue, screen: String, ax: Bool) -> AuditObservation {
        // Read the element first: its snapshot can go stale once other queries run.
        let el = issue.element
        let frame = el?.frame ?? .zero
        let identifier = el?.identifier ?? ""
        let label = el?.label ?? ""
        let elementType = el?.elementType
        let isEnabled = el?.isEnabled ?? true
        let tabBar = app.tabBars.firstMatch
        let webViews = app.webViews
        return AuditObservation(
            screen: screen, ax: ax, type: issue.auditType, summary: issue.compactDescription,
            hasElement: el != nil && !(frame == .zero && identifier.isEmpty && label.isEmpty),
            identifier: identifier, label: label, elementType: elementType, isEnabled: isEnabled,
            frame: frame, window: app.windows.firstMatch.frame, tabBar: tabBar.exists ? tabBar.frame : .zero,
            insideWebView: {
                webViews.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label))
                    .allElementsBoundByIndex.contains { $0.frame == frame }
            })
    }

    private func audit(_ screen: String, ax: Bool) throws {
        let size = ax ? "AX" : "default"
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "\(screen)-\(size)"
        shot.lifetime = .keepAlways
        add(shot)
        var counts: [String: Int] = [:]
        try app.performAccessibilityAudit(for: .all) { [self] issue in
            let obs = observation(issue, screen: screen, ax: ax)
            let rule = AuditRules.match(obs, counts: &counts)
            let line =
                "[\(screen) \(size)] \(rule.map { "\($0.kind.rawValue) \($0.id)" } ?? "UNTRIAGED") "
                + "type=\(obs.type.rawValue) \(obs.summary) | id=\(obs.identifier) label=\(obs.label) "
                + "elementType=\(obs.elementType?.rawValue ?? 0) enabled=\(obs.isEnabled) frame=\(obs.frame)"
            report += line + "\n"
            if rule == nil { XCTFail("Untriaged accessibility issue: " + line) }
            // The failure above carries the full element, so the audit itself never double-reports.
            return true
        }
    }

    // MARK: Readiness: each screen asserts what it audits before the audit runs

    private func waitFor(_ query: XCUIElementQuery, timeout: TimeInterval) -> Bool {
        let present = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count > 0"), object: query)
        return XCTWaiter().wait(for: [present], timeout: timeout) == .completed
    }

    /// The player shows the video id until metadata arrives; skip when the network does not deliver it.
    private func requirePlayerMetadata() throws {
        let title = app.staticTexts["player.titleLabel"].firstMatch
        let loaded = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label != '\(Self.videoID)' AND label != ''"), object: title)
        guard XCTWaiter().wait(for: [loaded], timeout: 20) == .completed else {
            try captureAndSkip("Player metadata did not load (network)", in: app)
        }
    }

    private func requireNativePlayer(button: String) throws {
        guard app.buttons[button].firstMatch.waitForExistence(timeout: 30) else {
            try captureAndSkip("Native player did not open (network)", in: app)
        }
    }

    // MARK: Screens

    private func home(ax: Bool) throws {
        launch([], ax: ax)
        XCTAssertTrue(app.scrollViews["home.chipBar"].waitForExistence(timeout: 10), "Home chip bar")
        let cardsOrEmpty = app.descendants(matching: .any).matching(
            NSCompoundPredicate(orPredicateWithSubpredicates: [
                UITestHelpers.videoCardPredicate, NSPredicate(format: "identifier == 'emptyState'"),
            ]))
        guard waitFor(cardsOrEmpty, timeout: 25) else {
            try captureAndSkip("Home showed neither cards nor the empty state (network)", in: app)
        }
        try audit("home", ax: ax)
    }

    private func searchEmpty(ax: Bool) throws {
        launch([], ax: ax)
        UITestHelpers.tapTab(named: "Search", in: app)
        XCTAssertTrue(app.textFields["search.bar"].waitForExistence(timeout: 10))
        try audit("search-empty", ax: ax)
    }

    private func searchResults(ax: Bool) throws {
        launch([], ax: ax)
        UITestHelpers.tapTab(named: "Search", in: app)
        let field = app.textFields["search.bar"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("swift programming\n")
        guard UITestHelpers.waitForVideoCards(in: app, timeout: 25) != nil else {
            try captureAndSkip("Search returned no results (network)", in: app)
        }
        try audit("search-results", ax: ax)
    }

    private func library(ax: Bool) throws {
        launch([], ax: ax)
        UITestHelpers.tapTab(named: "Library", in: app)
        XCTAssertTrue(app.buttons["emptyState.findChannels"].waitForExistence(timeout: 10))
        try audit("library", ax: ax)
    }

    private func channel(ax: Bool) throws {
        launch(["--uitesting-deeplink-channel=UCBcRF18a7Qf58cCRy5xuWwQ"], ax: ax)
        guard app.descendants(matching: .any)["channel.header"].firstMatch.waitForExistence(timeout: 30) else {
            try captureAndSkip("Channel did not load (network)", in: app)
        }
        try audit("channel", ax: ax)
    }

    private func settingsRoot(ax: Bool) throws {
        launch([], ax: ax)
        UITestHelpers.tapTab(named: "Settings", in: app)
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        try audit("settings-root", ax: ax)
    }

    private func settingsLayout(ax: Bool) throws {
        launch([], ax: ax)
        UITestHelpers.tapTab(named: "Settings", in: app)
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        let link = app.buttons["settings.layoutLink"].firstMatch
        UITestHelpers.scrollUntilVisible(link, in: app.collectionViews.firstMatch)
        link.tap()
        XCTAssertTrue(app.navigationBars["Layout"].waitForExistence(timeout: 5))
        try audit("settings-layout", ax: ax)
    }

    private func nativePortrait(ax: Bool) throws {
        launch(Self.nativePlayer, ax: ax)
        try requireNativePlayer(button: "player.moreButton")
        try requirePlayerMetadata()
        try audit("native-portrait", ax: ax)
    }

    private func nativeLandscape(ax: Bool) throws {
        launch(Self.nativePlayer, ax: ax)
        try requireNativePlayer(button: "player.moreButton")
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["player.returnToListButton"].firstMatch.waitForExistence(timeout: 15))
        try requirePlayerMetadata()
        try audit("native-landscape", ax: ax)
    }

    private func tosPortrait(ax: Bool) throws {
        // Register for the bridge-ready notification before launching so it cannot be missed.
        let bridgeReady = XCTDarwinNotificationExpectation(notificationName: "com.void.smarttube.tosplayer.ready")
        launch(
            [
                "--uitesting-enable-tos-player-on-ios", "--uitesting-deeplink-video=\(Self.videoID)",
                "--uitesting-show-controls",
            ], ax: ax)
        guard app.buttons["tosPlayer.backButton"].firstMatch.waitForExistence(timeout: 30) else {
            try captureAndSkip("TOS player did not open (network)", in: app)
        }
        // Ready: the web view is up and its JS bridge has reported that the player is ready (duration known).
        guard app.webViews.firstMatch.waitForExistence(timeout: 20),
            XCTWaiter().wait(for: [bridgeReady], timeout: 30) == .completed
        else {
            try captureAndSkip("TOS player bridge never reported ready (network)", in: app)
        }
        try audit("tos-portrait", ax: ax)
    }

    // MARK: Tests

    func testHomeDefault() throws { try home(ax: false) }
    func testHomeAX() throws { try home(ax: true) }
    func testSearchEmptyDefault() throws { try searchEmpty(ax: false) }
    func testSearchEmptyAX() throws { try searchEmpty(ax: true) }
    func testSearchResultsDefault() throws { try searchResults(ax: false) }
    func testSearchResultsAX() throws { try searchResults(ax: true) }
    func testLibraryDefault() throws { try library(ax: false) }
    func testLibraryAX() throws { try library(ax: true) }
    func testChannelDefault() throws { try channel(ax: false) }
    func testChannelAX() throws { try channel(ax: true) }
    func testSettingsRootDefault() throws { try settingsRoot(ax: false) }
    func testSettingsRootAX() throws { try settingsRoot(ax: true) }
    func testSettingsLayoutDefault() throws { try settingsLayout(ax: false) }
    func testSettingsLayoutAX() throws { try settingsLayout(ax: true) }
    func testNativePlayerPortraitDefault() throws { try nativePortrait(ax: false) }
    func testNativePlayerPortraitAX() throws { try nativePortrait(ax: true) }
    func testNativePlayerLandscapeDefault() throws { try nativeLandscape(ax: false) }
    func testNativePlayerLandscapeAX() throws { try nativeLandscape(ax: true) }
    func testTOSPlayerPortraitDefault() throws { try tosPortrait(ax: false) }
    func testTOSPlayerPortraitAX() throws { try tosPortrait(ax: true) }

    /// Defect D1 follow-up: at AX-XXXL the portrait rows fall back to a ScrollView. Asserts the controls scroll
    /// under a swipe up and that the quick-access row is reachable afterwards (before and after frames are attached).
    func testNativePlayerPortraitAXSwipeReachesQuickAccess() throws {
        launch(Self.nativePlayer, ax: true)
        try requireNativePlayer(button: "player.moreButton")
        let row = app.descendants(matching: .any)["player.quickAccessRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Quick-access row exists at AX-XXXL")
        let screen = app.windows.firstMatch.frame
        let before = row.frame
        let hittableBefore = row.isHittable
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
        let after = row.frame
        report += "[swipe] window=\(screen) row before=\(before) hittable=\(hittableBefore) after=\(after)\n"
        report += "[swipe] moved=\(after.minY != before.minY) hittable after=\(row.isHittable)\n"
        XCTAssertLessThan(after.minY, before.minY, "The AX portrait layout must scroll under a swipe")
        XCTAssertTrue(row.isHittable, "The quick-access row must be reachable after the swipe")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "native-portrait-ax-after-swipe"
        shot.lifetime = .keepAlways
        add(shot)
    }
}

#endif
