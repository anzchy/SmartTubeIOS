import XCTest

// Tests moved to PlayerAndMiniPlayerUITests.swift
// (combined with PlayerControlsUITests for a single shared app launch)
//
// This file also hosts `TabBarHitMapUITests` (#12). UI-test files are explicit project file references, so the
// class shares this existing file instead of adding a new one.

#if os(iOS)

// Taps a grid of points across the tab bar (and the mini player when shown) and records which tab each point
// selects. It takes about 21 minutes, so it is opt-in:
//
//     TEST_RUNNER_RUN_TAB_HIT_MAP=1 xcodebuild test-without-building ... -only-testing:SmartTubeUITests/TabBarHitMapUITests
//
// Every probe starts from a tab far from the probed point, verifies that this baseline is selected, taps the
// point, and waits for the selection to settle. Assertions are strict except for the one measured finding of #12
// (docs/verification/ios-sim-verification.md): the Search and Library hit regions are about 40 pt tall (bottom row
// dead), below 44 pt; floor `shortTabFloor`. It is wrapped in `XCTExpectFailure(strict: true)` so any change,
// better or worse, is noticed. The dead strip between Home and Search seen with an adjacent baseline did not
// reproduce with a far baseline (it was a measurement artefact), so no exception exists for it.
final class TabBarHitMapUITests: XCTestCase {

    private struct Tab {
        let name: String
        let frame: CGRect
    }

    private struct Sample {
        let x: CGFloat
        let y: CGFloat
        let owner: Tab
        let baseline: String
        let selected: String?
        var dead: Bool { selected == baseline }
    }

    private static let expectedTabs = ["Home", "Search", "Library", "Settings"]
    private static let horizontalStep: CGFloat = 12
    private static let verticalStep: CGFloat = 4
    private static let minimumTarget: CGFloat = 44
    /// Measured finding: Search and Library respond for about 40 pt; they must not get worse than this floor.
    private static let shortTabs: Set<String> = ["Search", "Library"]
    private static let shortTabFloor: CGFloat = 36

    private var app: XCUIApplication!
    private var sweepLog = ""

    override func setUpWithError() throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["RUN_TAB_HIT_MAP"] == "1",
            "Opt-in (about 21 minutes): set TEST_RUNNER_RUN_TAB_HIT_MAP=1 when invoking xcodebuild.")
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launchArguments += ["--uitesting", "--uitesting-reset-settings", "--uitesting-sign-out"]
    }

    override func tearDownWithError() throws {
        attach(sweepLog, name: "sweep-log")
        app?.terminate()
        app = nil
    }

    // MARK: Probing

    private func attach(_ text: String, name: String) {
        let attachment = XCTAttachment(string: text)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// The four tab buttons with valid frames; fails the test (and returns empty) when the bar is not as expected.
    private func tabs() -> [Tab] {
        let window = app.windows.firstMatch.frame
        let found = app.tabBars.firstMatch.buttons.allElementsBoundByIndex.map { Tab(name: $0.label, frame: $0.frame) }
        XCTAssertEqual(found.map(\.name), Self.expectedTabs, "The tab bar must expose exactly the four tabs")
        let invalid = found.filter { $0.frame.isEmpty || !window.contains($0.frame) }
        XCTAssertTrue(invalid.isEmpty, "Tab buttons with invalid frames: \(invalid.map(\.name))")
        return found.map(\.name) == Self.expectedTabs && invalid.isEmpty ? found : []
    }

    private func wait(_ element: XCUIElement, _ format: String, timeout: TimeInterval) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: format), object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// The tab farthest from `x`, so the baseline is never adjacent to the probed point.
    private func baseline(for x: CGFloat, in tabs: [Tab]) -> Tab {
        tabs.max { abs($0.frame.midX - x) < abs($1.frame.midX - x) } ?? tabs[0]
    }

    /// Selects `baseline`, taps (x, y), and returns the settled selection; `nil` after recording a failure.
    private func probe(x: CGFloat, y: CGFloat, baseline: String) -> String? {
        let bar = app.tabBars.firstMatch
        let base = bar.buttons[baseline]
        base.tap()
        guard wait(base, "isSelected == true", timeout: 3) else {
            XCTFail("Baseline tab \(baseline) did not become selected before the probe at (\(Int(x)),\(Int(y)))")
            return nil
        }
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)).tap()
        // A hit leaves the baseline; a dead point never does, so this wait times out for those only.
        _ = wait(base, "isSelected == false", timeout: 0.8)
        let current = bar.buttons.matching(NSPredicate(format: "isSelected == true")).firstMatch
        guard current.waitForExistence(timeout: 2) else {
            XCTFail("No tab is selected after the tap at (\(Int(x)),\(Int(y)))")
            return nil
        }
        return current.label
    }

    private func sampleGrid(_ tabs: [Tab]) -> [Sample] {
        let top = tabs.map(\.frame.minY).min() ?? 0
        let bottom = tabs.map(\.frame.maxY).max() ?? 0
        let ys = [0.15, 0.5, 0.85].map { top + (bottom - top) * $0 }
        let start = (tabs.map(\.frame.minX).min() ?? 0) + 1
        let end = (tabs.map(\.frame.maxX).max() ?? 0) - 1
        var samples: [Sample] = []
        for y in ys {
            for x in stride(from: start, to: end, by: Self.horizontalStep) {
                let owner = tabs.min { abs($0.frame.midX - x) < abs($1.frame.midX - x) } ?? tabs[0]
                let base = baseline(for: x, in: tabs)
                let selected = probe(x: x, y: y, baseline: base.name)
                samples.append(Sample(x: x, y: y, owner: owner, baseline: base.name, selected: selected))
            }
        }
        return samples
    }

    // MARK: Analysis

    /// Contiguous runs of x positions, as (first, last) pairs.
    private func runs(_ xs: [CGFloat]) -> [(first: CGFloat, last: CGFloat)] {
        var result: [(first: CGFloat, last: CGFloat)] = []
        for x in xs.sorted() {
            if let last = result.last, x - last.last <= Self.horizontalStep + 0.5 {
                result[result.count - 1].last = x
            } else {
                result.append((x, x))
            }
        }
        return result
    }

    private func textMap(_ samples: [Sample]) -> String {
        var text =
            "x: " + samples.filter { $0.y == samples[0].y }.map { String(Int($0.x)) }.joined(separator: " ") + "\n"
        for y in Set(samples.map(\.y)).sorted() {
            text += String(format: "y=%.0f: ", y)
            text +=
                samples.filter { $0.y == y }.map {
                    ($0.selected.map { String($0.prefix(3)) } ?? "??") + ($0.dead ? "!" : "")
                }
                .joined(separator: " ") + "\n"
        }
        return text + "(! = dead point: the baseline tab stayed selected)\n"
    }

    /// The bottom sample row of Search and Library is the measured finding (their hit region ends near 40 pt).
    private func isShortBottom(tab name: String, y: CGFloat, tabs: [Tab]) -> Bool {
        Self.shortTabs.contains(name) && y >= (tabs.map(\.frame.minY).min() ?? 0) + Self.shortTabFloor
    }

    /// Per tab and row: one contiguous run at least 44 pt wide (sampling resolution added).
    private func assertWidths(_ samples: [Sample], tabs: [Tab]) {
        for tab in tabs {
            for y in Set(samples.map(\.y)).sorted() where !isShortBottom(tab: tab.name, y: y, tabs: tabs) {
                let hits = samples.filter { $0.y == y && $0.selected == tab.name && !$0.dead }.map(\.x)
                let found = runs(hits)
                XCTAssertEqual(found.count, 1, "\(tab.name) has \(found.count) hit regions at y=\(Int(y))")
                let widest = found.map { $0.last - $0.first + Self.horizontalStep }.max() ?? 0
                XCTAssertGreaterThanOrEqual(
                    widest, Self.minimumTarget, "\(tab.name) hit region at y=\(Int(y)) is too narrow")
            }
        }
    }

    /// A tap that selects a tab whose accessibility frame does not contain it is a wrong-tab zone.
    private func assertNoWrongTab(_ samples: [Sample], tabs: [Tab]) {
        let frames = Dictionary(uniqueKeysWithValues: tabs.map { ($0.name, $0.frame) })
        let wrong = samples.filter { sample in
            guard let selected = sample.selected, !sample.dead else { return false }
            return !(frames[selected]?.insetBy(dx: -1, dy: 0).contains(CGPoint(x: sample.x, y: sample.y)) ?? false)
        }
        XCTAssertTrue(
            wrong.isEmpty, "Wrong-tab points: " + wrong.map { "(\(Int($0.x)),\(Int($0.y)))" }.joined(separator: " "))
    }

    /// The only dead points allowed are the bottom row over Search and Library (the measured finding).
    private func assertDeadPoints(_ samples: [Sample], tabs: [Tab]) {
        let dead = samples.filter(\.dead)
        let known = dead.filter { isShortBottom(tab: $0.owner.name, y: $0.y, tabs: tabs) }
        let others = dead.filter { d in !known.contains { $0.x == d.x && $0.y == d.y } }
        func describe(_ list: [Sample]) -> String { list.map { "(\(Int($0.x)),\(Int($0.y)))" }.joined(separator: " ") }
        XCTAssertTrue(others.isEmpty, "Unexpected dead points: " + describe(others))
        XCTExpectFailure("#12: dead bottom row of Search and Library", strict: true) {
            XCTAssertTrue(known.isEmpty, "Dead bottom row: " + describe(known))
        }
    }

    private func assertRegions(_ samples: [Sample], tabs: [Tab], label: String) {
        attach(textMap(samples), name: "hitmap-\(label)")
        assertWidths(samples, tabs: tabs)
        assertNoWrongTab(samples, tabs: tabs)
        assertDeadPoints(samples, tabs: tabs)
    }

    /// Height of the contiguous hit run through the top of the tab's button, swept down through its centre.
    private func verticalExtent(of tab: Tab, in tabs: [Tab]) -> (height: CGFloat, contiguous: Bool) {
        let base = baseline(for: tab.frame.midX, in: tabs)
        var hits: [CGFloat] = []
        for y in stride(from: tab.frame.minY, through: tab.frame.maxY + 2, by: Self.verticalStep) {
            let selected = probe(x: tab.frame.midX, y: y, baseline: base.name)
            sweepLog += "\(tab.name) y=\(Int(y)): \(selected ?? "none")\n"
            if selected == tab.name { hits.append(y) }
        }
        guard let first = hits.first, let last = hits.last else { return (0, false) }
        let contiguous = Int((last - first) / Self.verticalStep) + 1 == hits.count
        return (last - first + Self.verticalStep, contiguous)
    }

    // MARK: Tests

    func testTabBarHitMapWithoutMiniPlayer() throws {
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 15))
        let tabs = tabs()
        guard tabs.count == Self.expectedTabs.count else { return }
        assertRegions(sampleGrid(tabs), tabs: tabs, label: "no-miniplayer")
    }

    /// Vertical extent of each tab's hit region, swept through the centre of its button.
    func testTabBarVerticalHitExtent() throws {
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 15))
        let tabs = tabs()
        guard tabs.count == Self.expectedTabs.count else { return }
        for tab in tabs {
            let (height, contiguous) = verticalExtent(of: tab, in: tabs)
            attach("\(tab.name): height \(height) contiguous=\(contiguous)", name: "hitregion-vertical-\(tab.name)")
            XCTAssertTrue(contiguous, "\(tab.name) vertical hit region is disconnected")
            if Self.shortTabs.contains(tab.name) {
                XCTAssertGreaterThanOrEqual(
                    height, Self.shortTabFloor, "\(tab.name) got worse than the measured shortfall")
                XCTExpectFailure("#12: \(tab.name) is shorter than 44 pt", strict: true) {
                    XCTAssertGreaterThanOrEqual(height, Self.minimumTarget)
                }
            } else {
                XCTAssertGreaterThanOrEqual(height, Self.minimumTarget, "\(tab.name) hit region is shorter than 44 pt")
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
        let tabs = tabs()
        guard tabs.count == Self.expectedTabs.count else { return }
        let mini = app.otherElements["miniPlayer.bar"].firstMatch.frame
        let buttonsTop = tabs.map(\.frame.minY).min() ?? 0
        XCTAssertLessThanOrEqual(mini.maxY, buttonsTop + 1, "The mini player must sit above the tab buttons")
        attach("miniPlayer.bar frame=\(mini) tab buttons top=\(buttonsTop)", name: "hitregion-miniplayer")
        assertRegions(sampleGrid(tabs), tabs: tabs, label: "miniplayer")
    }
}

#endif
