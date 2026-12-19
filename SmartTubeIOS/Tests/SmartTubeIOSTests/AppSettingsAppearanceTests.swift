import Foundation
import Testing

@testable import SmartTubeIOSCore

@Suite("AppSettings accent color and grid columns")
struct AppSettingsAppearanceTests {

    private func decode(_ json: String) throws -> AppSettings {
        try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
    }

    @Test("Missing keys fall back to defaults")
    func missingKeysUseDefaults() throws {
        let settings = try decode("{}")
        #expect(settings.accentColor == .system)
        // #4: portrait columns stay unset so the UI can pick a per-device default.
        #expect(settings.gridColumnsPortrait == nil)
        #expect(settings.gridColumnsLandscape == 3)
    }

    @Test("Unset portrait columns use the device default; saved values win (#4)")
    func portraitColumnsDefault() throws {
        let unset = try decode("{}")
        #expect(unset.gridColumnsPortrait(phone: true) == 1)
        #expect(unset.gridColumnsPortrait(phone: false) == 2)

        let saved = try decode(#"{"gridColumnsPortrait": 2}"#)
        #expect(saved.gridColumnsPortrait(phone: true) == 2)
        #expect(saved.gridColumnsPortrait(phone: false) == 2)
    }

    @Test("Unset portrait columns are not written back (#4)")
    func portraitColumnsUnsetRoundTrip() throws {
        let data = try JSONEncoder().encode(AppSettings())
        let json = String(decoding: data, as: UTF8.self)
        #expect(!json.contains("gridColumnsPortrait"))
        #expect(try JSONDecoder().decode(AppSettings.self, from: data).gridColumnsPortrait == nil)
    }

    @Test("Accent color round-trips", arguments: AppSettings.AccentColorChoice.allCases)
    func accentColorRoundTrip(choice: AppSettings.AccentColorChoice) throws {
        var settings = AppSettings()
        settings.accentColor = choice
        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.accentColor == choice)
    }

    @Test("Unknown accent color falls back to system")
    func unknownAccentColor() throws {
        #expect(try decode(#"{"accentColor": "chartreuse"}"#).accentColor == .system)
    }

    @Test("Column counts are clamped to the selectable range")
    func columnsClamped() throws {
        let settings = try decode(#"{"gridColumnsPortrait": 0, "gridColumnsLandscape": 9}"#)
        #expect(settings.gridColumnsPortrait == 1)
        #expect(settings.gridColumnsLandscape == 3)
    }

    @Test("Valid column counts are preserved")
    func columnsPreserved() throws {
        let settings = try decode(#"{"gridColumnsPortrait": 1, "gridColumnsLandscape": 2}"#)
        #expect(settings.gridColumnsPortrait == 1)
        #expect(settings.gridColumnsLandscape == 2)
    }

    @Test("High-res thumbnails default off and decode when present")
    func highResThumbnails() throws {
        #expect(try decode("{}").highResThumbnails == false)
        #expect(try decode(#"{"highResThumbnails": true}"#).highResThumbnails == true)
    }

    @Test("High-res fallback chain starts at hq720 and ends at mqdefault")
    func highResFallbackChain() {
        let names = Video(id: "abc", title: "t", channelTitle: "c").highResThumbnailFallbackURLs.map(\.lastPathComponent)
        #expect(names == ["hq720.jpg", "sddefault.jpg", "hqdefault.jpg", "mqdefault.jpg"])
    }
}
