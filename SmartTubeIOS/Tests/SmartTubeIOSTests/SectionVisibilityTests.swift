import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - Visible Sections editor (#11)

/// The editor shows what Home shows, and edits the saved preference without one sign-in state overwriting the other.
@Suite("Visible Sections: editor and Home agree (#11)")
struct SectionVisibilityTests {
    private func homeTypes(_ settings: AppSettings, signedIn: Bool) -> [BrowseSection.SectionType] {
        HomeSectionPolicy.visibleSections(
            enabled: settings.enabledSections,
            isSignedIn: signedIn,
            hideShorts: false,
            recommendedWhenSignedIn: settings.recommendedWhenSignedIn
        ).map(\.type)
    }

    @Test("Defaults: the editor lists Recommended as visible, as Home does, for guests and signed-in users")
    func editorMatchesHomeByDefault() {
        let settings = AppSettings()
        for signedIn in [false, true] {
            let rows = SectionVisibility.rows(for: settings, isSignedIn: signedIn)
            #expect(rows.visible == homeTypes(settings, signedIn: signedIn))
            #expect(rows.visible.contains(.recommended))
            #expect(!rows.hidden.contains(.recommended))
            #expect(Set(rows.visible).isDisjoint(with: rows.hidden))
            #expect(Set(rows.visible + rows.hidden) == Set(BrowseSection.allSections.map(\.type)))
        }
    }

    @Test("Recommended is locked visible for guests only")
    func recommendedLockedForGuests() {
        #expect(SectionVisibility.isLocked(.recommended, isSignedIn: false))
        #expect(!SectionVisibility.isLocked(.recommended, isSignedIn: true))
        #expect(!SectionVisibility.isLocked(.home, isSignedIn: false))
    }

    @Test("A signed-in user can hide Recommended; Home agrees, and guests still see it")
    func signedInHidesRecommended() {
        var settings = AppSettings()
        SectionVisibility.hide(.recommended, in: &settings, isSignedIn: true)

        #expect(!homeTypes(settings, signedIn: true).contains(.recommended))
        let rows = SectionVisibility.rows(for: settings, isSignedIn: true)
        #expect(rows.hidden.contains(.recommended))
        #expect(rows.visible == homeTypes(settings, signedIn: true))
        // Signing out does not rewrite the preference: guests see Recommended, and signing back in hides it again.
        #expect(homeTypes(settings, signedIn: false).contains(.recommended))
        #expect(SectionVisibility.rows(for: settings, isSignedIn: false).visible.contains(.recommended))
        #expect(!settings.recommendedWhenSignedIn)
    }

    @Test("Showing Recommended again brings it back after Home")
    func signedInShowsRecommended() {
        var settings = AppSettings()
        SectionVisibility.hide(.recommended, in: &settings, isSignedIn: true)
        SectionVisibility.show(.recommended, in: &settings, isSignedIn: true)
        #expect(settings.recommendedWhenSignedIn)
        #expect(Array(homeTypes(settings, signedIn: true).prefix(2)) == [.home, .recommended])
    }

    @Test("A guest cannot hide Recommended")
    func guestCannotHideRecommended() {
        var settings = AppSettings()
        SectionVisibility.hide(.recommended, in: &settings, isSignedIn: false)
        #expect(settings.recommendedWhenSignedIn)
        #expect(settings.enabledSections == AppSettings().enabledSections)
    }

    @Test("Hiding and showing another section edits the saved list; a shown section goes to the end")
    func hideAndShowOtherSection() {
        var settings = AppSettings()
        SectionVisibility.hide(.history, in: &settings, isSignedIn: true)
        #expect(!homeTypes(settings, signedIn: true).contains(.history))
        #expect(SectionVisibility.rows(for: settings, isSignedIn: true).hidden.contains(.history))

        SectionVisibility.show(.music, in: &settings, isSignedIn: true)
        #expect(homeTypes(settings, signedIn: true).last == .music)
    }

    @Test("The last visible section cannot be hidden")
    func lastSectionStays() {
        var settings = AppSettings()
        settings.enabledSections = [.home]
        settings.recommendedWhenSignedIn = false
        #expect(!SectionVisibility.canHide(.home, in: settings, isSignedIn: true))
        SectionVisibility.hide(.home, in: &settings, isSignedIn: true)
        #expect(homeTypes(settings, signedIn: true) == [.home])
    }

    @Test("Reordering the visible list is what Home shows")
    func moveReordersHome() {
        var settings = AppSettings()
        let before = SectionVisibility.rows(for: settings, isSignedIn: true).visible
        // Move the last visible section to the top.
        SectionVisibility.move(
            fromOffsets: IndexSet(integer: before.count - 1), toOffset: 0, in: &settings, isSignedIn: true)
        let after = homeTypes(settings, signedIn: true)
        #expect(after.first == before.last)
        #expect(after == SectionVisibility.rows(for: settings, isSignedIn: true).visible)
        #expect(Set(after) == Set(before))
    }

    @Test("recommendedWhenSignedIn persists and defaults to true for older stores")
    func recommendedFlagPersists() throws {
        var settings = AppSettings()
        settings.recommendedWhenSignedIn = false
        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        #expect(!decoded.recommendedWhenSignedIn)

        let legacy = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(legacy.recommendedWhenSignedIn)
    }
}
