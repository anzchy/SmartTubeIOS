import SmartTubeIOSCore
import SwiftUI
import Testing

@testable import SmartTubeIOS

// MARK: - Settings restructure (#11)

@Suite("Settings restructure: accent, SponsorBlock dots and summary (#11)")
@MainActor
struct SettingsRestructureTests {
    private func rgb(_ color: Color, dark: Bool) -> (Float, Float, Float) {
        var environment = EnvironmentValues()
        environment.colorScheme = dark ? .dark : .light
        let resolved = color.resolve(in: environment)
        return (resolved.red, resolved.green, resolved.blue)
    }

    #if os(iOS)
    // iOS only: tvOS and native macOS keep the system default (`nil`) for Default.
    @Test("Every Accent Color option is distinguishable from every other, in light and dark", arguments: [false, true])
    func accentOptionsDistinct(dark: Bool) throws {
        let choices = AppSettings.AccentColorChoice.allCases
        for (i, a) in choices.enumerated() {
            for b in choices[(i + 1)...] {
                let ca = try #require(a.color)
                let cb = try #require(b.color)
                let (r1, g1, b1) = rgb(ca, dark: dark)
                let (r2, g2, b2) = rgb(cb, dark: dark)
                let distance = ((r1 - r2) * (r1 - r2) + (g1 - g2) * (g1 - g2) + (b1 - b2) * (b1 - b2)).squareRoot()
                #expect(distance > 0.1, "\(a) and \(b) look the same (\(distance))")
            }
        }
    }

    @Test("Default is the design-system accent, not Blue")
    func defaultIsDesignAccent() throws {
        let system = try #require(AppSettings.AccentColorChoice.system.color)
        let accent = rgb(AppColor.accent, dark: false)
        let resolved = rgb(system, dark: false)
        #expect(accent == resolved)
    }
    #endif

    @Test(
        "Every SponsorBlock category dot is visible (3:1) on a dark grouped row",
        arguments: SponsorSegment.Category.allCases)
    func sponsorDotsVisibleOnDark(category: SponsorSegment.Category) {
        // The design token, and the native grouped-row colour the Settings form actually draws (#1C1C1E).
        for row in [AppPalette.surfaceElevated.dark, PaletteColor(hex: 0x1C1C1E)] {
            let ratio = WCAG.contrastRatio(category.dotToken.dark, row)
            #expect(ratio >= 3, "\(category) dot is \(ratio):1 on dark")
        }
    }

    @Test("SponsorBlock summary counts each action, and says Off when disabled")
    func sponsorBlockSummary() {
        var settings = AppSettings()
        // Defaults: sponsor and self-promotion skip; four categories show a button; three play through.
        #expect(SponsorBlockSummary.text(for: settings) == "2 skipped, 4 with a skip button")
        settings.sponsorBlockActions = [:]
        #expect(SponsorBlockSummary.text(for: settings) == "All segments play through")
        settings.sponsorBlockEnabled = false
        #expect(SponsorBlockSummary.text(for: settings) == "Off")
    }
}
