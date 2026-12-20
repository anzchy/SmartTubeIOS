import XCTest

// MARK: - HomeInteractionsUITests
//
// Combined from SearchUITests (13 tests) + WatchLaterContextMenuUITests (3 tests).
// All tests share a single app launch with --uitesting.
//
// SearchUITests: search bar, suggestions, filters, results, player open, history.
// WatchLaterContextMenuUITests: context-menu regression for browse/edit_playlist (#fix).

final class HomeInteractionsUITests: XCTestCase {

    // MARK: - Shared app lifecycle

    private static var sharedApp: XCUIApplication!
    private var app: XCUIApplication { HomeInteractionsUITests.sharedApp }

    override class func setUp() {
        super.setUp()
        sharedApp = XCUIApplication()
        sharedApp.launchArguments += ["--uitesting", "--uitesting-disable-tos-player-on-ios"]
        sharedApp.launch()
    }

    override class func tearDown() {
        sharedApp.terminate()
        sharedApp = nil
        super.tearDown()
    }

    // MARK: - Per-test reset

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        // Dismiss any alert left by a previous test (e.g. Watch Later success/error).
        let alert = app.alerts.firstMatch
        if alert.waitForExistence(timeout: 1) {
            let okButton = alert.buttons["OK"].firstMatch
            if okButton.exists { okButton.tap() } else { alert.buttons.firstMatch.tap() }
        }
        // Dismiss player if open.
        let backButton = app.buttons["player.backButton"].firstMatch
        if backButton.waitForExistence(timeout: 2) {
            backButton.tap()
            _ = app.buttons["Home"].waitForExistence(timeout: 3)
        }
        // Dismiss mini-player if present.
        let closeButton = app.buttons["miniPlayer.closeButton"].firstMatch
        if closeButton.waitForExistence(timeout: 2) {
            closeButton.tap()
        }
        // Navigate to Home tab to dismiss any active keyboard (left by search tests)
        // and ensure the home feed is visible before WatchLater tests need it.
        UITestHelpers.tapTab(named: "Home", in: app)
    }

    // MARK: - Search helpers

    private func openSearch() {
        UITestHelpers.tapTab(named: "Search", in: app)
    }

    private var searchBar: XCUIElement {
        app.textFields["search.bar"]
    }

    /// Navigates to Search, clears any previous query, types `query`, and submits.
    private func search(for query: String) {
        openSearch()
        let bar = searchBar
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "search.bar must exist")
        bar.tap()
        // Clear any text left from a prior test in the shared-launch session.
        let clearButton = app.buttons["search.clearButton"].firstMatch
        if clearButton.waitForExistence(timeout: 1) {
            clearButton.tap()
        }
        bar.tap()
        bar.typeText(query)
        app.keyboards.buttons["search"].firstMatch.tap()
    }

    // MARK: - WatchLater helpers

    /// Navigates to the Home tab and waits for at least one video card.
    private func firstHomeCard() throws -> XCUIElement {
        UITestHelpers.tapTab(named: "Home", in: app)
        guard let card = UITestHelpers.waitForVideoCards(in: app, timeout: 60) else {
            try captureAndSkip("No video cards on Home — network unavailable or home feed still loading", in: app)
        }
        return card
    }

    /// Long-presses `element` and returns the "Save to Watch Later" menu button, or nil.
    private func openContextMenuWatchLaterButton(on element: XCUIElement) -> XCUIElement? {
        element.press(forDuration: 1.0)
        let button = app.buttons["Save to Watch Later"].firstMatch
        guard button.waitForExistence(timeout: 5) else { return nil }
        return button
    }

    // MARK: - Tests (from SearchUITests)

    func testSearchBarAppearsOnSearchTab() {
        openSearch()
        XCTAssertTrue(
            searchBar.waitForExistence(timeout: 5),
            "search.bar must appear after tapping the Search tab")
        XCTAssertTrue(searchBar.isHittable, "search.bar must be hittable")
    }

    func testSearchTabOpensWithoutCrash() {
        openSearch()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(
            app.state, .runningForeground,
            "App should still be running after opening the Search tab")
    }

    func testTypingQueryShowsSuggestions() throws {
        openSearch()
        let bar = searchBar
        guard bar.waitForExistence(timeout: 5) else {
            XCTFail("search.bar not found")
            return
        }
        bar.tap()
        let clearButton = app.buttons["search.clearButton"].firstMatch
        if clearButton.waitForExistence(timeout: 1) { clearButton.tap() }
        bar.tap()
        bar.typeText("swift")

        // Use a type-agnostic predicate: SwiftUI List renders as UICollectionView on iOS 16+,
        // so app.tables[...] will not find it — search all element types by identifier instead.
        let suggestionsPredicate = NSPredicate(format: "identifier == 'search.suggestionsContainer'")
        let suggestions = app.descendants(matching: .any).matching(suggestionsPredicate).firstMatch
        guard suggestions.waitForExistence(timeout: 20) else {
            try captureAndSkip(
                "search.suggestionsContainer did not appear within 20 s — network may be unavailable", in: app)
        }
        XCTAssertGreaterThan(
            suggestions.cells.count, 0,
            "At least one suggestion should appear after typing 'swift'")
    }

    func testClearButtonEmptiesQuery() throws {
        openSearch()
        let bar = searchBar
        guard bar.waitForExistence(timeout: 5) else {
            XCTFail("search.bar not found")
            return
        }
        bar.tap()
        let existingClear = app.buttons["search.clearButton"].firstMatch
        if existingClear.waitForExistence(timeout: 1) { existingClear.tap() }
        bar.tap()
        bar.typeText("swift")
        XCTAssertEqual(
            bar.value as? String, "swift",
            "Search bar should contain the typed query before clearing")

        let clearButton = app.buttons["search.clearButton"]
        XCTAssertTrue(
            clearButton.waitForExistence(timeout: 3),
            "search.clearButton should appear when query is non-empty")
        clearButton.tap()
        Thread.sleep(forTimeInterval: 0.3)
        XCTAssertNotEqual(
            bar.value as? String, "swift",
            "Search bar value should change after tapping clear")
    }

    func testSearchReturnsVideoCards() throws {
        search(for: "swift programming")
        let results = app.scrollViews["search.results"]
        guard results.waitForExistence(timeout: 5) else {
            XCTFail("search.results container did not appear — network may be unavailable")
            return
        }
        guard let _ = UITestHelpers.waitForVideoCards(in: app, timeout: 20) else {
            XCTFail("No video cards appeared in search results within 20 s")
            return
        }
    }

    func testNoErrorAlertOnSearch() throws {
        search(for: "swift")
        Thread.sleep(forTimeInterval: 10)
        UITestHelpers.assertNoErrorAlert(in: app)
    }

    func testFilterSheetOpensAndCloses() throws {
        search(for: "swift")
        _ = UITestHelpers.waitForVideoCards(in: app, timeout: 20)

        let filterButton = app.buttons["search.filterButton"]
        guard filterButton.waitForExistence(timeout: 5) else {
            XCTFail("search.filterButton not found")
            return
        }
        filterButton.tap()

        let sheet = app.otherElements["search.filterSheet"]
        XCTAssertTrue(
            sheet.waitForExistence(timeout: 5),
            "search.filterSheet should appear after tapping the filter button")

        let cancelButton = app.buttons["Cancel"]
        XCTAssertTrue(cancelButton.waitForExistence(timeout: 3), "Cancel button must exist in filter sheet")
        cancelButton.tap()

        XCTAssertFalse(
            sheet.waitForExistence(timeout: 3),
            "search.filterSheet should be dismissed after tapping Cancel")
    }

    func testFilterSheetApplyCreatesActiveChip() throws {
        search(for: "swift")
        _ = UITestHelpers.waitForVideoCards(in: app, timeout: 20)

        let filterButton = app.buttons["search.filterButton"]
        guard filterButton.waitForExistence(timeout: 5) else {
            XCTFail("search.filterButton not found")
            return
        }
        filterButton.tap()

        let sheet = app.otherElements["search.filterSheet"]
        guard sheet.waitForExistence(timeout: 5) else {
            XCTFail("search.filterSheet did not appear")
            return
        }

        // #7: options are chips with identifiers; a "This week" quick chip also sits behind the sheet.
        let thisWeekOption = app.buttons["search.filter.uploadDate.3"]
        XCTAssertTrue(
            thisWeekOption.waitForExistence(timeout: 5),
            "'This week' option must be visible in the Upload date group")
        thisWeekOption.tap()

        let applyButton = app.buttons["search.filter.apply"]
        XCTAssertTrue(applyButton.waitForExistence(timeout: 3), "Apply button must exist in filter sheet")
        applyButton.tap()

        let sheetGone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: app.otherElements["search.filterSheet"])
        XCTAssertEqual(XCTWaiter().wait(for: [sheetGone], timeout: 5), .completed, "Apply should dismiss the sheet")
        let chip = app.buttons["search.quickFilter.This week"]
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: chip)
        XCTAssertEqual(
            XCTWaiter().wait(for: [selected], timeout: 5), .completed,
            "Applying This week in the sheet should select the matching quick chip")
        // Leave the shared app with default filters.
        app.buttons["search.quickFilter.All"].tap()
    }

    func testTappingResultOpensPlayer() throws {
        search(for: "swift programming")
        guard let firstCard = UITestHelpers.waitForVideoCards(in: app, timeout: 20) else {
            XCTFail("No video cards in search results — network may be unavailable")
            return
        }
        XCTAssertTrue(
            UITestHelpers.openPlayer(from: firstCard, in: app),
            "player.titleLabel should appear after tapping a search result")
    }

    /// #4: `···` is its own control — it opens the video actions and does not start playback.
    func testMoreButtonOpensActionsWithoutPlaying() throws {
        search(for: "swift programming")
        guard UITestHelpers.waitForVideoCards(in: app, timeout: 20) != nil else {
            XCTFail("No video cards in search results — network may be unavailable")
            return
        }
        let more = app.buttons["video.card.moreButton"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "Each video card must show a `···` control")
        more.tap()
        XCTAssertTrue(
            app.buttons["video.action.addToQueue"].firstMatch.waitForExistence(timeout: 5),
            "`···` must open the video actions sheet")
        XCTAssertFalse(
            app.staticTexts["player.titleLabel"].firstMatch.exists,
            "`···` must not open the player")
        app.buttons["video.actions.cancel"].tap()
        XCTAssertTrue(app.buttons["video.actions.cancel"].waitForNonExistence(timeout: 5))
    }

    func testChannelNameOpensChannelWithoutPlaying() throws {
        search(for: "swift programming")
        guard UITestHelpers.waitForVideoCards(in: app, timeout: 20) != nil else {
            XCTFail("No video cards in search results — network may be unavailable")
            return
        }
        let channel = app.buttons["video.card.channelName"].firstMatch
        XCTAssertTrue(channel.waitForExistence(timeout: 5), "Each video card must show a channel control")
        // The class shares one launch: pop the channel page so later tests start on the search screen.
        addTeardownBlock { [app] in
            guard app.descendants(matching: .any)["channel.view"].firstMatch.exists else { return }
            let back = app.navigationBars.buttons.firstMatch
            if back.waitForExistence(timeout: 3) { back.tap() }
            _ = app.textFields["search.bar"].waitForExistence(timeout: 5)
        }
        channel.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["channel.view"].firstMatch.waitForExistence(timeout: 10),
            "The channel control must open the channel")
        XCTAssertFalse(
            app.staticTexts["player.titleLabel"].firstMatch.exists,
            "The channel control must not open the player")
    }

    func testSubmittedQueryAppearsInHistory() throws {
        search(for: "history test query")

        let bar = searchBar
        guard bar.waitForExistence(timeout: 5) else {
            XCTFail("search.bar not found")
            return
        }
        bar.tap()
        app.buttons["search.clearButton"].firstMatch.tap()

        let historyRow = app.buttons["search.history.history test query"]
        XCTAssertTrue(
            historyRow.waitForExistence(timeout: 5),
            "Submitted query should appear as a history row")
    }

    func testTappingHistoryRowTriggersSearch() throws {
        search(for: "history tap test")

        let bar = searchBar
        guard bar.waitForExistence(timeout: 5) else {
            XCTFail("search.bar not found")
            return
        }
        bar.tap()
        app.buttons["search.clearButton"].firstMatch.tap()

        let historyRow = app.buttons["search.history.history tap test"]
        guard historyRow.waitForExistence(timeout: 5) else {
            XCTFail("History row not found — previous search may not have persisted")
            return
        }
        historyRow.tap()

        let results = app.scrollViews["search.results"]
        XCTAssertTrue(
            results.waitForExistence(timeout: 10),
            "Tapping a history row should trigger the search and show results")
    }

    func testDeleteHistoryEntryRemovesRow() throws {
        search(for: "entry to delete")

        let bar = searchBar
        guard bar.waitForExistence(timeout: 5) else {
            XCTFail("search.bar not found")
            return
        }
        bar.tap()
        app.buttons["search.clearButton"].firstMatch.tap()

        let deleteButton = app.buttons["Remove entry to delete from history"]
        guard deleteButton.waitForExistence(timeout: 5) else {
            XCTFail("Delete button for history entry not found")
            return
        }
        deleteButton.tap()

        Thread.sleep(forTimeInterval: 0.3)
        XCTAssertFalse(
            app.buttons["search.history.entry to delete"].exists,
            "History entry should be removed after tapping its delete button")
    }

    func testClearAllHistoryRemovesAllEntries() throws {
        search(for: "clear all test a")
        search(for: "clear all test b")

        let bar = searchBar
        guard bar.waitForExistence(timeout: 5) else {
            XCTFail("search.bar not found")
            return
        }
        bar.tap()
        app.buttons["search.clearButton"].firstMatch.tap()

        let clearAll = app.buttons["search.history.clearAll"]
        guard clearAll.waitForExistence(timeout: 5) else {
            XCTFail("Clear History button not found")
            return
        }
        clearAll.tap()

        // The suggestions list must still be showing, so a hidden list cannot pass the checks below.
        XCTAssertTrue(bar.exists)
        XCTAssertTrue(
            app.buttons["search.history.clear all test a"].waitForNonExistence(timeout: 5),
            "All history entries should be removed after Clear History")
        XCTAssertTrue(
            app.buttons["search.history.clear all test b"].waitForNonExistence(timeout: 5),
            "All history entries should be removed after Clear History")
        XCTAssertFalse(clearAll.exists, "Clear History hides once history is empty")
    }

    // MARK: - Tests (from WatchLaterContextMenuUITests)

    func testA_ContextMenuAppearsOnLongPress() throws {
        let card = try firstHomeCard()
        card.press(forDuration: 1.0)
        let shareItem = app.buttons["Share"].firstMatch
        XCTAssertTrue(
            shareItem.waitForExistence(timeout: 5),
            "Context menu 'Share' item should appear after long-pressing a video card")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)).tap()
    }

    func testA_WatchLaterMenuItemVisibleWhenSignedIn() throws {
        let card = try firstHomeCard()
        guard let button = openContextMenuWatchLaterButton(on: card) else {
            try captureAndSkip("'Save to Watch Later' not shown — account may not be signed in", in: app)
        }
        XCTAssertTrue(
            button.exists,
            "'Save to Watch Later' context menu item must be visible for signed-in users")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)).tap()
    }

    func testA_SaveToWatchLaterShowsSuccessAlertNotError() throws {
        let card = try firstHomeCard()
        guard let button = openContextMenuWatchLaterButton(on: card) else {
            try captureAndSkip("'Save to Watch Later' not shown — account may not be signed in", in: app)
        }
        button.tap()

        let anyAlert = app.alerts.firstMatch
        XCTAssertTrue(
            anyAlert.waitForExistence(timeout: 10),
            "An alert should appear after tapping 'Save to Watch Later'")

        let successAlert = app.alerts["Saved to Watch Later"].firstMatch
        let errorAlert = app.alerts["Could Not Save"].firstMatch

        XCTAssertFalse(
            errorAlert.exists,
            "Got 'Could Not Save' alert — endpoint returned an error. "
                + "Check that InnerTubeAPI+Social uses 'browse/edit_playlist' (slash), not 'browse_edit_playlist' (underscore)."
        )
        XCTAssertTrue(
            successAlert.exists,
            "'Saved to Watch Later' success alert must appear after a successful API call")

        successAlert.buttons["OK"].tap()
    }
}

// MARK: - SearchFiltersUITests (#7)

/// Search filter controls: separate Clear and Filter targets, quick chips that compose and reset, and a filter
/// sheet whose draft is discarded on Cancel and committed by Apply. One shared launch; each test ends on All.
final class SearchFiltersUITests: XCTestCase {
    private static var sharedApp: XCUIApplication!
    private var app: XCUIApplication { Self.sharedApp }

    override class func setUp() {
        super.setUp()
        sharedApp = XCUIApplication()
        sharedApp.launchArguments += ["--uitesting", "--uitesting-reset-settings"]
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
    }

    override func tearDown() {
        let cancel = app.buttons["Cancel"].firstMatch
        if cancel.exists, cancel.isHittable {
            cancel.tap()
            _ = waitUntil("exists == false", app.otherElements["search.filterSheet"])
        }
        let all = chip("All")
        if all.exists, !all.isSelected { all.tap() }
        super.tearDown()
    }

    private func chip(_ label: String) -> XCUIElement {
        app.buttons["search.quickFilter.\(label)"]
    }

    private func waitUntil(
        _ format: String, _ element: XCUIElement, value: String? = nil, timeout: TimeInterval = 5
    ) -> Bool {
        let predicate = value.map { NSPredicate(format: format, $0) } ?? NSPredicate(format: format)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    private func search(for query: String) {
        UITestHelpers.tapTab(named: "Search", in: app)
        let bar = app.textFields["search.bar"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "search.bar must exist")
        bar.tap()
        let clear = app.buttons["search.clearButton"].firstMatch
        if clear.waitForExistence(timeout: 1) { clear.tap() }
        bar.tap()
        bar.typeText(query)
        app.keyboards.buttons["search"].firstMatch.tap()
        XCTAssertTrue(chip("All").waitForExistence(timeout: 10), "Quick chips should show once there is a query")
    }

    private func openSheet() {
        app.buttons["search.filterButton"].tap()
        XCTAssertTrue(app.otherElements["search.filterSheet"].waitForExistence(timeout: 5), "Filter sheet missing")
    }

    func testClearAndFilterAreSeparateTargets() {
        search(for: "swift")
        let clear = app.buttons["search.clearButton"]
        let filter = app.buttons["search.filterButton"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(clear.frame.width, 44)
        XCTAssertGreaterThanOrEqual(clear.frame.height, 44)
        XCTAssertGreaterThanOrEqual(filter.frame.width, 44)
        XCTAssertGreaterThanOrEqual(filter.frame.height, 44)
        XCTAssertLessThan(clear.frame.maxX, filter.frame.minX, "Clear and Filter must not overlap")
    }

    func testQuickChipsComposeAndAllResets() {
        search(for: "swift")
        XCTAssertTrue(chip("All").isSelected, "All is selected while no filter is applied")

        chip("Videos").tap()
        XCTAssertTrue(waitUntil("isSelected == true", chip("Videos")))
        XCTAssertFalse(chip("All").isSelected)

        chip("Today").tap()
        XCTAssertTrue(waitUntil("isSelected == true", chip("Today")))
        XCTAssertTrue(chip("Videos").isSelected, "Videos composes with a date")

        chip("This week").tap()
        XCTAssertTrue(waitUntil("isSelected == true", chip("This week")))
        XCTAssertFalse(chip("Today").isSelected, "Dates replace each other")

        chip("This week").tap()
        XCTAssertTrue(waitUntil("isSelected == false", chip("This week")), "Tapping an active chip clears it")
        XCTAssertTrue(chip("Videos").isSelected)

        chip("All").tap()
        XCTAssertTrue(waitUntil("isSelected == true", chip("All")), "All resets every criterion")
        XCTAssertFalse(chip("Videos").isSelected)
    }

    func testFilterSheetDraftIsDiscardedAndApplyCommits() {
        search(for: "swift")
        openSheet()
        let apply = app.buttons["search.filter.apply"]
        XCTAssertTrue(apply.waitForExistence(timeout: 3))
        XCTAssertFalse(apply.isEnabled, "Apply is disabled until the draft changes")

        let longVideos = app.buttons["search.filter.duration.3"]
        longVideos.tap()
        XCTAssertTrue(waitUntil("isEnabled == true", apply), "Apply is enabled once the draft changes")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(waitUntil("exists == false", app.otherElements["search.filterSheet"]))
        XCTAssertFalse(app.buttons["search.activeFilter.Over 20 minutes"].exists, "Cancel discards the draft")

        openSheet()
        XCTAssertFalse(
            app.buttons["search.filter.duration.3"].isSelected, "A reopened sheet starts from the applied filter")
        app.buttons["search.filter.duration.3"].tap()
        apply.tap()
        XCTAssertTrue(
            app.buttons["search.activeFilter.Over 20 minutes"].waitForExistence(timeout: 5),
            "Apply commits the draft and shows the criterion as a removable chip")
        XCTAssertEqual(app.buttons["search.filterButton"].value as? String, "Active")
    }

    func testResetAndSwipeDismissKeepTheAppliedFilter() {
        search(for: "swift")
        openSheet()
        let reset = app.buttons["search.filter.reset"]
        XCTAssertTrue(reset.waitForExistence(timeout: 3))
        XCTAssertFalse(reset.isEnabled, "Reset is disabled while the draft is at its default")
        app.buttons["search.filter.duration.3"].tap()
        app.buttons["search.filter.apply"].tap()
        let active = app.buttons["search.activeFilter.Over 20 minutes"]
        XCTAssertTrue(active.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntil("exists == false", app.otherElements["search.filterSheet"]))

        openSheet()
        XCTAssertTrue(waitUntil("isEnabled == true", reset))
        reset.tap()
        XCTAssertTrue(
            waitUntil("isSelected == true", app.buttons["search.filter.duration.0"]), "Reset clears the draft")
        XCTAssertTrue(app.otherElements["search.filterSheet"].exists, "Reset does not dismiss the sheet")
        let title = app.navigationBars["Search filters"]
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
            .press(
                forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)),
                withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(
            waitUntil("exists == false", app.otherElements["search.filterSheet"]), "Swipe dismisses the sheet")
        XCTAssertTrue(active.exists, "Dismissing discards the reset draft; the applied filter stays")

        active.tap()
        XCTAssertTrue(waitUntil("exists == false", active), "Tapping a removable chip clears that criterion")
        XCTAssertTrue(chip("All").isSelected)
    }

    func testChipTapWhileTypingShowsResults() {
        UITestHelpers.tapTab(named: "Search", in: app)
        let bar = app.textFields["search.bar"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        bar.tap()
        let clear = app.buttons["search.clearButton"].firstMatch
        if clear.waitForExistence(timeout: 1) { clear.tap() }
        bar.typeText("swift")
        let fill = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'search.suggestion.fill.'"))
            .firstMatch
        XCTAssertTrue(fill.waitForExistence(timeout: 8), "Suggestions show a fill button")
        XCTAssertGreaterThanOrEqual(fill.frame.width, 44)
        XCTAssertGreaterThanOrEqual(fill.frame.height, 44)
        let suggestion = String(fill.identifier.dropFirst("search.suggestion.fill.".count))
        fill.tap()
        XCTAssertTrue(
            waitUntil("value == %@", bar, value: suggestion), "Fill copies the suggestion into the field")
        XCTAssertTrue(app.keyboards.firstMatch.exists, "Fill does not submit")
        XCTAssertTrue(chip("Videos").waitForExistence(timeout: 5))
        chip("Videos").tap()
        XCTAssertTrue(waitUntil("exists == false", app.keyboards.firstMatch), "A chip tap ends editing")
        XCTAssertNotNil(
            UITestHelpers.waitForVideoCards(in: app, timeout: 25), "Filtered results replace the suggestions")
    }

    func testFilterSheetShowsAllGroupsWithoutScrolling() {
        search(for: "swift")
        openSheet()
        for id in [
            "search.filter.sort.3", "search.filter.uploadDate.5", "search.filter.type.4", "search.filter.duration.3",
            "search.filter.reset",
        ] {
            let element = app.buttons[id]
            XCTAssertTrue(element.waitForExistence(timeout: 3), "\(id) missing")
            XCTAssertTrue(element.isHittable, "\(id) should be visible without scrolling")
        }
    }
}

// MARK: - SearchFilterSheetLargeTextUITests (#7)

/// At the largest accessibility text size the filter sheet scrolls, and every group, Reset, and Apply stay reachable.
final class SearchFilterSheetLargeTextUITests: XCTestCase {
    func testEveryGroupAndActionIsReachableAtLargestTextSize() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += [
            "--uitesting", "--uitesting-reset-settings",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        app.launch()
        defer { app.terminate() }

        UITestHelpers.tapTab(named: "Search", in: app)
        let bar = app.textFields["search.bar"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        bar.tap()
        bar.typeText("swift")
        app.keyboards.buttons["search"].firstMatch.tap()
        let filter = app.buttons["search.filterButton"]
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        filter.tap()
        XCTAssertTrue(app.otherElements["search.filterSheet"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["search.filter.apply"].isHittable, "Apply stays in the toolbar")

        let form = app.collectionViews.firstMatch
        for id in [
            "search.filter.sort.3", "search.filter.uploadDate.5", "search.filter.type.4", "search.filter.duration.3",
            "search.filter.reset",
        ] {
            let element = app.buttons[id]
            var swipes = 0
            while !(element.exists && element.isHittable), swipes < 12 {
                form.swipeUp()
                swipes += 1
            }
            XCTAssertTrue(element.isHittable, "\(id) should be reachable by scrolling")
        }
        let longVideos = app.buttons["search.filter.duration.3"]
        var swipes = 0
        while !longVideos.isHittable, swipes < 6 {
            form.swipeDown()
            swipes += 1
        }
        longVideos.tap()
        XCTAssertTrue(app.buttons["search.filter.apply"].isEnabled, "Chips stay usable at large text sizes")
    }
}

// MARK: - VideoActionSheetUITests (#8)

/// The `···` video actions sheet and the long-press menu: same actions, Cancel, and the Don't Recommend Channel
/// confirmation from both entry points. Signed in (no token needed: Search runs as a guest request), so every
/// signed-in action is listed. One shared launch; each test leaves no sheet or dialog open.
final class VideoActionSheetUITests: XCTestCase {
    private static var sharedApp: XCUIApplication!
    private var app: XCUIApplication { Self.sharedApp }

    /// Every action a signed-in user has on a regular search result, in sheet order.
    private static let signedInActions = [
        "share", "openChannel", "saveToWatchLater", "copyToPlaylist", "addToQueue", "playNext", "playIncognito",
        "notInterested", "dontRecommendChannel",
    ]

    override class func setUp() {
        super.setUp()
        sharedApp = XCUIApplication()
        // No feedback requests leave the simulator, even if it holds real credentials.
        sharedApp.launchArguments += [
            "--uitesting", "--uitesting-reset-settings", "--uitesting-signed-in", "--uitesting-no-feedback",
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
    }

    override func tearDown() {
        let cancel = app.buttons["video.actions.cancel"]
        if cancel.exists, cancel.isHittable {
            cancel.tap()
            _ = cancel.waitForNonExistence(timeout: 5)
        }
        super.tearDown()
    }

    private func showResults(for query: String) {
        UITestHelpers.tapTab(named: "Search", in: app)
        let bar = app.textFields["search.bar"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        bar.tap()
        let clear = app.buttons["search.clearButton"].firstMatch
        if clear.waitForExistence(timeout: 1) { clear.tap() }
        bar.typeText(query)
        app.keyboards.buttons["search"].firstMatch.tap()
        XCTAssertNotNil(UITestHelpers.waitForVideoCards(in: app, timeout: 25), "Search results must load")
    }

    private var firstMore: XCUIElement { app.buttons["video.card.moreButton"].firstMatch }

    /// The channel shown on the first card, whose row also holds the first `···`.
    private var firstChannelTitle: String {
        app.buttons["video.card.channelName"].firstMatch.label
    }

    private func openSheet() {
        XCTAssertTrue(firstMore.waitForExistence(timeout: 5))
        firstMore.tap()
        XCTAssertTrue(app.buttons["video.actions.cancel"].waitForExistence(timeout: 5), "The actions sheet opens")
    }

    private func longPressFirstCard() {
        let card = app.descendants(matching: .any).matching(UITestHelpers.videoCardPredicate).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Add to Queue"].firstMatch.waitForExistence(timeout: 5), "The long-press menu opens")
    }

    /// Cancels the confirmation. On iPhone (iOS 26) it is a popover whose Cancel role is implied: tapping outside
    /// cancels. Older layouts show an explicit Cancel button.
    private func cancelConfirmation() {
        let cancel = app.buttons["Cancel"].firstMatch
        if cancel.exists, cancel.isHittable {
            cancel.tap()
        } else {
            // Empty space right of the quick chips: nothing underneath reacts if the tap passes through.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.155)).tap()
        }
    }

    /// The confirmation dialog's title.
    private var confirmationTitle: XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Don't recommend")).firstMatch
    }

    private func channelCards(_ channel: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier == 'video.card.channelName' AND label == %@", channel))
    }

    func testMoreReadsAsMoreActionsAndListsEveryAction() {
        showResults(for: "swift programming")
        XCTAssertTrue(firstMore.waitForExistence(timeout: 5))
        XCTAssertEqual(firstMore.label, "More actions", "VoiceOver reads `···` as More actions")
        openSheet()
        XCTAssertTrue(app.descendants(matching: .any)["video.actions.header"].exists, "The sheet previews the video")
        for action in Self.signedInActions {
            XCTAssertTrue(app.buttons["video.action.\(action)"].exists, "\(action) must be in the sheet")
        }
        app.buttons["video.actions.cancel"].tap()
        XCTAssertTrue(app.buttons["video.actions.cancel"].waitForNonExistence(timeout: 5), "Cancel closes the sheet")
        XCTAssertFalse(app.staticTexts["player.titleLabel"].exists, "Nothing plays")
    }

    func testLongPressListsTheSameActions() {
        showResults(for: "swift programming")
        longPressFirstCard()
        for title in [
            "Share", "Open Channel", "Save to Watch Later", "Copy to Playlist", "Add to Queue", "Play Next",
            "Play Incognito", "Not Interested", "Don't Recommend Channel",
        ] {
            XCTAssertTrue(app.buttons[title].firstMatch.exists, "\(title) must be in the long-press menu")
        }
        // Tap the dimmed backdrop beside the menu.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.45)).tap()
        XCTAssertTrue(app.buttons["Add to Queue"].firstMatch.waitForNonExistence(timeout: 5))
    }

    func testDontRecommendChannelAsksFirstFromTheSheet() {
        showResults(for: "swift programming")
        let channel = firstChannelTitle
        let before = channelCards(channel).count
        XCTAssertGreaterThan(before, 0)

        openSheet()
        app.buttons["video.action.dontRecommendChannel"].tap()
        XCTAssertTrue(confirmationTitle.waitForExistence(timeout: 5), "Don't Recommend Channel asks for confirmation")
        cancelConfirmation()
        XCTAssertTrue(confirmationTitle.waitForNonExistence(timeout: 5))
        XCTAssertEqual(channelCards(channel).count, before, "Cancelling keeps the channel's videos")

        openSheet()
        app.buttons["video.action.dontRecommendChannel"].tap()
        XCTAssertTrue(confirmationTitle.waitForExistence(timeout: 5))
        app.buttons["Don't Recommend Channel"].firstMatch.tap()
        let gone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "count == 0"), object: channelCards(channel))
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 5), .completed, "Confirming hides the channel's videos")
    }

    func testDontRecommendChannelAsksFirstFromLongPress() {
        showResults(for: "swift tutorial")
        let channel = firstChannelTitle
        let before = channelCards(channel).count
        XCTAssertGreaterThan(before, 0)
        longPressFirstCard()
        app.buttons["Don't Recommend Channel"].firstMatch.tap()
        XCTAssertTrue(confirmationTitle.waitForExistence(timeout: 5), "Long press confirms the same way")
        cancelConfirmation()
        XCTAssertTrue(confirmationTitle.waitForNonExistence(timeout: 5))
        XCTAssertEqual(channelCards(channel).count, before, "Cancelling keeps the channel's videos")

        longPressFirstCard()
        app.buttons["Don't Recommend Channel"].firstMatch.tap()
        XCTAssertTrue(confirmationTitle.waitForExistence(timeout: 5))
        app.buttons["Don't Recommend Channel"].firstMatch.tap()
        let gone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "count == 0"), object: channelCards(channel))
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 5), .completed, "Confirming hides the channel's videos")
    }

    /// Rows that present something close the actions sheet first, then reach their destination.
    func testSheetRowsReachTheirDestinations() {
        showResults(for: "swift concurrency")

        openSheet()
        app.buttons["video.action.share"].tap()
        XCTAssertTrue(app.buttons["video.actions.cancel"].waitForNonExistence(timeout: 5), "The sheet closes first")
        let share = app.otherElements["ActivityListView"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5), "Share opens the system share sheet")
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(share.waitForNonExistence(timeout: 5))

        openSheet()
        app.buttons["video.action.copyToPlaylist"].tap()
        XCTAssertTrue(app.buttons["video.actions.cancel"].waitForNonExistence(timeout: 5))
        let picker = app.navigationBars["Copy to Playlist"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5), "Copy to Playlist opens the playlist picker")
        picker.buttons["Cancel"].tap()
        XCTAssertTrue(picker.waitForNonExistence(timeout: 5))

        openSheet()
        app.buttons["video.action.openChannel"].tap()
        XCTAssertTrue(app.buttons["video.actions.cancel"].waitForNonExistence(timeout: 5))
        let channel = app.descendants(matching: .any)["channel.view"].firstMatch
        XCTAssertTrue(channel.waitForExistence(timeout: 10), "Open Channel navigates to the channel")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.textFields["search.bar"].waitForExistence(timeout: 5))
    }
}
// MARK: - EmptyStatesUITests (#9)

/// One empty-state component and one sign-in sheet across Home, Library and Settings; Find channels; guest
/// History and Current Queue. Guests only (`--uitesting-sign-out`); on-device stores are seeded per test.
final class EmptyStatesUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {
        app = nil
    }

    private func launch(_ extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments +=
            [
                "--uitesting", "--uitesting-reset-settings", "--uitesting-sign-out", "--uitesting-follows=none",
            ] + extra
        app.launch()
    }

    private func selectChip(_ title: String) {
        UITestHelpers.tapTab(named: "Home", in: app)
        let chipBar = app.scrollViews["home.chipBar"].firstMatch
        XCTAssertTrue(chipBar.waitForExistence(timeout: 10), "Home chip bar")
        let chip = chipBar.buttons[title].firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 5), "\(title) chip")
        UITestHelpers.scrollChipIntoView(chip, in: chipBar, app: app)
        chip.tap()
    }

    private func selectLibrarySegment(_ title: String) {
        UITestHelpers.tapTab(named: "Library", in: app)
        let segment = app.buttons["library.picker.\(title.lowercased())"].firstMatch
        XCTAssertTrue(segment.waitForExistence(timeout: 5), "\(title) segment")
        segment.tap()
    }

    /// Opens the sign-in sheet with `button`, checks it is a sheet (its own Cancel), and closes it.
    private func assertSignInSheet(from button: XCUIElement, _ origin: String) {
        XCTAssertTrue(button.waitForExistence(timeout: 10), "\(origin): Sign In button")
        button.tap()
        let signIn = app.navigationBars["Sign In"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 5), "\(origin): sign-in sheet")
        signIn.buttons["Cancel"].tap()
        XCTAssertTrue(signIn.waitForNonExistence(timeout: 5), "\(origin): sheet closes")
    }

    func testSignInIsASheetFromHomeLibraryAndSettings() {
        launch()
        selectChip("Home")
        assertSignInSheet(from: app.buttons["emptyState.signIn"].firstMatch, "Home")

        selectLibrarySegment("Playlists")
        assertSignInSheet(from: app.buttons["emptyState.signIn"].firstMatch, "Library")
        // Back on Library, not pushed anywhere: the segment picker is still there.
        XCTAssertTrue(app.segmentedControls["library.sectionPicker"].exists)

        UITestHelpers.tapTab(named: "Settings", in: app)
        assertSignInSheet(from: app.buttons["settings.signInButton"].firstMatch, "Settings")
    }

    func testSubscriptionsEmptyStateIsIdenticalInHomeAndLibrary() {
        launch()
        let title = app.staticTexts["Follow channels to see their latest videos here"]
        let help = app.staticTexts["Search for a channel and tap Follow."]
        let findChannels = app.buttons["emptyState.findChannels"]

        selectChip("Subscriptions")
        XCTAssertTrue(findChannels.waitForExistence(timeout: 15), "Home Subscriptions empty state")
        XCTAssertTrue(title.exists && help.exists)
        XCTAssertEqual(findChannels.label, "Find channels")

        selectLibrarySegment("Subs")
        XCTAssertTrue(findChannels.waitForExistence(timeout: 15), "Library Subs empty state")
        XCTAssertTrue(title.exists && help.exists)
        XCTAssertEqual(findChannels.label, "Find channels")
    }

    /// Find channels opens Search empty and focused; opening the Search tab directly never forces focus (#7).
    func testFindChannelsFocusesAnEmptySearchField() {
        launch()
        UITestHelpers.tapTab(named: "Search", in: app)
        let field = app.textFields["search.bar"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Search field")
        XCTAssertFalse(hasFocus(field), "Opening Search directly does not focus the field")
        field.tap()
        field.typeText("leftover")
        // Tapping the suggestions list unfocuses the field, so the keyboard no longer covers the tab bar.
        let suggestions = app.staticTexts["Suggestions"].firstMatch
        XCTAssertTrue(suggestions.waitForExistence(timeout: 5))
        suggestions.tap()
        XCTAssertTrue(app.tabBars.buttons["Library"].waitForExistence(timeout: 5))
        UITestHelpers.tapTab(named: "Library", in: app)

        let findChannels = app.buttons["emptyState.findChannels"]
        XCTAssertTrue(findChannels.waitForExistence(timeout: 15), "Library Subs Find channels")
        findChannels.tap()

        let focused = XCTNSPredicateExpectation(
            predicate: NSPredicate { element, _ in (element as? XCUIElement).map(self.hasFocus) ?? false },
            object: field)
        XCTAssertEqual(XCTWaiter().wait(for: [focused], timeout: 5), .completed, "The search field is focused")
        XCTAssertTrue(app.tabBars.buttons["Search"].isSelected)
        XCTAssertEqual(field.value as? String ?? "", "Search YouTube", "The query is cleared (placeholder shows)")
    }

    /// A hardware keyboard can hide the software one, so read focus from the element itself.
    private func hasFocus(_ element: XCUIElement) -> Bool {
        (element.value(forKey: "hasKeyboardFocus") as? Bool) ?? false
    }

    func testGuestHistoryShowsLocalEntriesInHomeAndLibrary() {
        launch(["--uitesting-history=seeded"])
        let entry = app.staticTexts["Fixture video"].firstMatch

        selectChip("History")
        XCTAssertTrue(entry.waitForExistence(timeout: 15), "Home History shows the local entry to a guest")
        XCTAssertFalse(app.buttons["emptyState.signIn"].exists)

        selectLibrarySegment("History")
        XCTAssertTrue(entry.waitForExistence(timeout: 15), "Library History shows the local entry to a guest")
        XCTAssertFalse(app.buttons["emptyState.signIn"].exists)
    }

    func testGuestHistoryEmptyIsLocalNotSignIn() {
        launch(["--uitesting-history=empty"])
        selectLibrarySegment("History")
        XCTAssertTrue(app.staticTexts["No watch history yet"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["emptyState.signIn"].exists)
    }

    func testHistoryDisabledHasItsOwnStateAndTurnsBackOn() {
        launch(["--uitesting-history=seeded", "--uitesting-history-disabled"])
        let turnOn = app.buttons["emptyState.turnOnHistory"]
        selectChip("History")
        XCTAssertTrue(turnOn.waitForExistence(timeout: 10), "Home History shows the History-off state")
        XCTAssertFalse(app.staticTexts["Fixture video"].exists)

        selectLibrarySegment("History")
        XCTAssertTrue(turnOn.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Watch history is off"].exists)
        XCTAssertFalse(app.staticTexts["Fixture video"].exists, "Entries stay hidden while History is off")

        turnOn.tap()
        XCTAssertTrue(app.staticTexts["Fixture video"].firstMatch.waitForExistence(timeout: 15))
    }

    func testGuestReachesCurrentQueueBesidePlaylistsSignIn() {
        launch(["--uitesting-queue=seeded"])
        selectLibrarySegment("Playlists")
        let queue = app.descendants(matching: .any)["library.currentQueueRow"].firstMatch
        XCTAssertTrue(queue.waitForExistence(timeout: 10), "Library: Current Queue row for a guest")
        XCTAssertTrue(app.buttons["emptyState.signIn"].exists, "Library: Playlists sign-in stays alongside")

        queue.tap()
        XCTAssertTrue(app.staticTexts["Fixture video"].firstMatch.waitForExistence(timeout: 10), "Queue opens")
        app.navigationBars.buttons.firstMatch.tap()

        selectChip("Playlists")
        let homeQueue = app.descendants(matching: .any)["home.currentQueueRow"].firstMatch
        XCTAssertTrue(homeQueue.waitForExistence(timeout: 10), "Home: Current Queue row for a guest")
        XCTAssertTrue(app.buttons["emptyState.signIn"].exists, "Home: Playlists sign-in stays alongside")
    }

    func testExcludedChannelsEmptyHasNoEditButton() {
        launch()
        UITestHelpers.tapTab(named: "Settings", in: app)
        // #11: Excluded Channels is on the SponsorBlock page.
        let segments = app.buttons["settings.sponsorBlockSegmentsLink"]
        UITestHelpers.scrollUntilVisible(segments, in: app.collectionViews.firstMatch)
        XCTAssertTrue(segments.waitForExistence(timeout: 5))
        segments.tap()
        XCTAssertTrue(app.navigationBars["SponsorBlock"].waitForExistence(timeout: 5))
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Excluded Channels'")).firstMatch
        let form = app.collectionViews.firstMatch
        UITestHelpers.scrollUntilVisible(row, in: form)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.staticTexts["No Excluded Channels"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["excludedChannels.findChannels"].exists, "One primary action")
        XCTAssertFalse(app.navigationBars["Excluded Channels"].buttons["Edit"].exists, "Nothing to edit")
    }
}
