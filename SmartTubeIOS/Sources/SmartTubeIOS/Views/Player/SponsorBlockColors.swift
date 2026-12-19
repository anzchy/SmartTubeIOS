import SmartTubeIOSCore
import SwiftUI

// MARK: - SponsorSegment.Category + SwiftUI color
//
// Maps each SponsorBlock category to its canonical colour.
// Mirrors the colour values used in Android's SponsorBlockData.

extension SponsorSegment.Category {
    /// The representative SwiftUI Color for this category.
    var color: Color {
        switch self {
        case .sponsor: return Color(red: 0.00, green: 0.83, blue: 0.00)  // #00d400
        case .selfPromo: return Color(red: 1.00, green: 1.00, blue: 0.00)  // #ffff00
        case .interaction: return Color(red: 0.80, green: 0.00, blue: 1.00)  // #cc00ff
        case .intro: return Color(red: 0.00, green: 1.00, blue: 1.00)  // #00ffff
        case .outro: return Color(red: 0.01, green: 0.01, blue: 0.93)  // #0202ed
        case .preview: return Color(red: 0.00, green: 0.56, blue: 0.84)  // #008fd6
        case .filler: return Color(red: 0.45, green: 0.00, blue: 0.67)  // #7300ab
        case .musicOfftopic: return Color(red: 1.00, green: 0.60, blue: 0.00)  // #ff9900
        case .poiHighlight: return Color(red: 1.00, green: 0.09, blue: 0.52)  // #ff1684
        }
    }

    /// The Settings dot (#11): the canonical colour, lightened in dark mode where it would fall below 3:1 on a
    /// dark row (Outro/Credits and Filler). The player timeline keeps `color`. Pinned by SettingsRestructureTests.
    var dotToken: ColorToken {
        switch self {
        case .sponsor: ColorToken(light: .init(hex: 0x00D400), dark: .init(hex: 0x00D400))
        case .selfPromo: ColorToken(light: .init(hex: 0xFFFF00), dark: .init(hex: 0xFFFF00))
        case .interaction: ColorToken(light: .init(hex: 0xCC00FF), dark: .init(hex: 0xCC00FF))
        case .intro: ColorToken(light: .init(hex: 0x00FFFF), dark: .init(hex: 0x00FFFF))
        case .outro: ColorToken(light: .init(hex: 0x0202ED), dark: .init(hex: 0x6B6BFF))
        case .preview: ColorToken(light: .init(hex: 0x008FD6), dark: .init(hex: 0x008FD6))
        case .filler: ColorToken(light: .init(hex: 0x7300AB), dark: .init(hex: 0xB266E6))
        case .musicOfftopic: ColorToken(light: .init(hex: 0xFF9900), dark: .init(hex: 0xFF9900))
        case .poiHighlight: ColorToken(light: .init(hex: 0xFF1684), dark: .init(hex: 0xFF1684))
        }
    }

    var dotColor: Color { Color(token: dotToken) }

    /// Human-readable label shown in the skip toast and settings UI.
    var displayName: String {
        switch self {
        case .sponsor: return String(localized: "Sponsor", bundle: .module)
        case .selfPromo: return String(localized: "Self-Promotion", bundle: .module)
        case .interaction: return String(localized: "Interaction Reminder", bundle: .module)
        case .intro: return String(localized: "Intro/Recap", bundle: .module)
        case .outro: return String(localized: "Outro/Credits", bundle: .module)
        case .preview: return String(localized: "Preview/Hook", bundle: .module)
        case .filler: return String(localized: "Filler Tangent", bundle: .module)
        case .musicOfftopic: return String(localized: "Music (Off-Topic)", bundle: .module)
        case .poiHighlight: return String(localized: "Highlight", bundle: .module)
        }
    }
}
