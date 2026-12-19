import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - Home sections (#6)

@Suite("Home sections: guest default and visibility (#6)")
struct HomeSectionPolicyTests {
    private let defaults = BrowseSection.defaultSections.map(\.type)

    private func types(_ sections: [BrowseSection]) -> [BrowseSection.SectionType] { sections.map(\.type) }

    @Test("Guests always get a Recommended chip, right after Home")
    func guestSeesRecommended() {
        let visible = HomeSectionPolicy.visibleSections(enabled: defaults, isSignedIn: false, hideShorts: false)
        #expect(types(visible) == [.home, .recommended, .subscriptions, .history, .playlists, .channels])
    }

    @Test("Guests without a Home chip get Recommended first")
    func guestWithoutHome() {
        let visible = HomeSectionPolicy.visibleSections(
            enabled: [.subscriptions, .history], isSignedIn: false, hideShorts: false)
        #expect(types(visible) == [.recommended, .subscriptions, .history])
    }

    @Test("Guests keep Recommended even when a signed-in preference hides it")
    func guestIgnoresSignedInHide() {
        let visible = HomeSectionPolicy.visibleSections(
            enabled: defaults, isSignedIn: false, hideShorts: false, recommendedWhenSignedIn: false)
        #expect(types(visible).contains(.recommended))
    }

    @Test("Signed-in users keep today's Recommended chip after Home")
    func signedInDefault() {
        let visible = HomeSectionPolicy.visibleSections(enabled: defaults, isSignedIn: true, hideShorts: false)
        #expect(types(visible) == [.home, .recommended, .subscriptions, .history, .playlists, .channels])
    }

    @Test("Signed-in users can hide Recommended without changing the saved section list")
    func signedInHidden() {
        let enabled: [BrowseSection.SectionType] = [.home, .recommended, .subscriptions]
        let visible = HomeSectionPolicy.visibleSections(
            enabled: enabled, isSignedIn: true, hideShorts: false, recommendedWhenSignedIn: false)
        #expect(types(visible) == [.home, .subscriptions])
    }

    @Test("A saved Recommended position is kept")
    func savedOrderKept() {
        let visible = HomeSectionPolicy.visibleSections(
            enabled: [.subscriptions, .home, .recommended], isSignedIn: false, hideShorts: false)
        #expect(types(visible) == [.subscriptions, .home, .recommended])
    }

    @Test("Hide Shorts removes the Shorts chip")
    func hideShorts() {
        let enabled: [BrowseSection.SectionType] = [.home, .shorts, .history]
        #expect(
            !types(HomeSectionPolicy.visibleSections(enabled: enabled, isSignedIn: true, hideShorts: true))
                .contains(.shorts))
        #expect(
            types(HomeSectionPolicy.visibleSections(enabled: enabled, isSignedIn: true, hideShorts: false))
                .contains(.shorts))
    }

    @Test("When filtering removes every chip, Home remains")
    func neverEmpty() {
        let visible = HomeSectionPolicy.visibleSections(
            enabled: [.shorts], isSignedIn: true, hideShorts: true, recommendedWhenSignedIn: false)
        #expect(types(visible) == [.home])
        let reconciled = HomeSectionPolicy.reconciled(BrowseSection(type: .recommended), in: visible)
        #expect(reconciled.type == .home)
    }

    @Test("Without the fallback (tvOS and native macOS) an emptied strip stays empty, as before")
    func emptyWithoutFallback() {
        let visible = HomeSectionPolicy.visibleSections(
            enabled: [.shorts], isSignedIn: true, hideShorts: true, recommendedWhenSignedIn: false, neverEmpty: false)
        #expect(visible.isEmpty)
    }

    @Test("An empty saved list falls back to the default sections")
    func emptyFallsBack() {
        let visible = HomeSectionPolicy.visibleSections(enabled: [], isSignedIn: true, hideShorts: false)
        #expect(visible.first?.type == .home)
    }

    @Test("Guests start on Recommended; signed-in users start on the first chip")
    func initialSection() {
        let guest = HomeSectionPolicy.visibleSections(enabled: defaults, isSignedIn: false, hideShorts: false)
        #expect(HomeSectionPolicy.initialSection(in: guest, isSignedIn: false).type == .recommended)
        let member = HomeSectionPolicy.visibleSections(enabled: defaults, isSignedIn: true, hideShorts: false)
        #expect(HomeSectionPolicy.initialSection(in: member, isSignedIn: true).type == .home)
    }

    @Test("Signing in keeps the active section when it is still visible")
    func signInKeepsSection() {
        let member = HomeSectionPolicy.visibleSections(enabled: defaults, isSignedIn: true, hideShorts: false)
        let current = BrowseSection(type: .recommended)
        #expect(HomeSectionPolicy.reconciled(current, in: member) == current)
    }

    @Test("Signing in when the active guest section is hidden selects the first section for the new state")
    func signInHiddenSection() {
        let member = HomeSectionPolicy.visibleSections(
            enabled: [.subscriptions, .home], isSignedIn: true, hideShorts: false, recommendedWhenSignedIn: false)
        #expect(HomeSectionPolicy.reconciled(BrowseSection(type: .recommended), in: member).type == .subscriptions)
    }
}

// MARK: - Shorts shelf placement (#6)

@Suite("Home feed: Shorts shelf placement (#6)")
struct HomeFeedLayoutTests {
    private func videos(_ ids: [String], short: Bool = false) -> [Video] {
        ids.map { Video(id: $0, title: $0, channelTitle: "C", isShort: short) }
    }

    private func ids(_ videos: [Video]) -> [String] { videos.map(\.id) }

    @Test("The shelf sits after the third ordinary video")
    func afterThird() {
        let layout = HomeFeedLayout(
            regular: videos(["a", "b", "c", "d", "e"]), shorts: videos(["s1", "s2"], short: true))
        #expect(ids(layout.leading) == ["a", "b", "c"])
        #expect(ids(layout.shelf) == ["s1", "s2"])
        #expect(ids(layout.trailing) == ["d", "e"])
    }

    @Test("With fewer than three ordinary videos the shelf follows all of them")
    func fewerThanThree() {
        let layout = HomeFeedLayout(regular: videos(["a", "b"]), shorts: videos(["s1"], short: true))
        #expect(ids(layout.leading) == ["a", "b"])
        #expect(ids(layout.shelf) == ["s1"])
        #expect(layout.trailing.isEmpty)
    }

    @Test("With only Shorts the shelf comes first")
    func onlyShorts() {
        let layout = HomeFeedLayout(regular: [], shorts: videos(["s1"], short: true))
        #expect(layout.leading.isEmpty)
        #expect(ids(layout.shelf) == ["s1"])
    }

    @Test("Without Shorts there is no shelf and the feed stays in one piece")
    func noShorts() {
        let layout = HomeFeedLayout(regular: videos(["a", "b", "c", "d"]), shorts: [])
        #expect(layout.shelf.isEmpty)
        #expect(ids(layout.leading) == ["a", "b", "c", "d"])
        #expect(layout.trailing.isEmpty)
    }

    @Test("Pagination appends after the shelf; the shelf does not move")
    func stableDuringPagination() {
        let shorts = videos(["s1"], short: true)
        let firstPage = HomeFeedLayout(regular: videos(["a", "b", "c", "d"]), shorts: shorts)
        let secondPage = HomeFeedLayout(regular: videos(["a", "b", "c", "d", "e", "f"]), shorts: shorts)
        #expect(ids(firstPage.leading) == ids(secondPage.leading))
        #expect(ids(secondPage.trailing) == ["d", "e", "f"])
    }

    @Test("Shorts are deduplicated by video ID, including against the ordinary videos")
    func deduplicates() {
        let regular = videos(["a", "b", "a", "c"])
        let shorts = videos(["s1", "s1", "b", "s2"], short: true)
        let layout = HomeFeedLayout(regular: regular, shorts: shorts)
        #expect(ids(layout.leading + layout.trailing) == ["a", "b", "c"])
        #expect(ids(layout.shelf) == ["s1", "s2"])
    }

    @Test("Multi-column grids move the shelf to the end of a full row")
    func fullRows() {
        let layout = HomeFeedLayout(
            regular: videos(["a", "b", "c", "d", "e"]), shorts: videos(["s1"], short: true), columns: 2)
        #expect(ids(layout.leading) == ["a", "b", "c", "d"])
        #expect(ids(layout.trailing) == ["e"])
    }
}

// MARK: - Device-local preferences (#6)

@Suite("Guest sign-in banner dismissal (#6)")
struct DeviceLocalPreferencesTests {
    /// Runs `body` with an empty, uniquely named defaults domain and removes the domain afterwards.
    private func withFreshDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let name = "DeviceLocalPreferencesTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }

    @Test("The banner shows until it is dismissed, and the dismissal is stored on the device")
    func dismissalPersists() throws {
        try withFreshDefaults { defaults in
            #expect(!DeviceLocalPreferences.isSignInBannerDismissed(in: defaults))
            DeviceLocalPreferences.dismissSignInBanner(in: defaults)
            #expect(DeviceLocalPreferences.isSignInBannerDismissed(in: defaults))
        }
    }

    @Test("Reset All Settings brings the banner back")
    func resetClears() throws {
        try withFreshDefaults { defaults in
            DeviceLocalPreferences.dismissSignInBanner(in: defaults)
            DeviceLocalPreferences.reset(in: defaults)
            #expect(!DeviceLocalPreferences.isSignInBannerDismissed(in: defaults))
        }
    }
}
