import Foundation
import Testing

@testable import SmartTubeIOSCore

@Suite("Reset All Settings (#3)")
struct AppSettingsResetTests {

    @Test("Reset restores general defaults")
    func restoresDefaults() {
        var settings = AppSettings()
        settings.accentColor = .pink
        settings.hideShorts = true
        settings.gridColumnsLandscape = 1

        let reset = settings.resettingGeneralSettings()

        #expect(reset.accentColor == .system)
        #expect(reset.hideShorts == AppSettings().hideShorts)
        #expect(reset.gridColumnsLandscape == AppSettings().gridColumnsLandscape)
    }

    @Test("Reset keeps the parental-controls PIN, so the lock stays enforced")
    func keepsPIN() {
        var settings = AppSettings()
        settings.settingsPINHash = "abc123"
        settings.hideShorts = true

        let reset = settings.resettingGeneralSettings()

        #expect(reset.settingsPINHash == "abc123")
        #expect(reset.hideShorts == AppSettings().hideShorts)
    }

    @Test("Reset with no PIN leaves Settings unlocked")
    func noPIN() {
        #expect(AppSettings().resettingGeneralSettings().settingsPINHash == nil)
    }
}
