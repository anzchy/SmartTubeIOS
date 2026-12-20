import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// Design-system color tokens. Values: docs/design/smarttube-ios-design-style.md §2 ("Color tokens").
// Code constants rather than an asset catalog because the package is multi-platform (§7).
// Contrast guarantees are pinned by DesignSystemContrastTests.

/// A light/dark pair of raw values for one token.
struct ColorToken: Equatable, Sendable {
    let light: PaletteColor
    let dark: PaletteColor

    func value(dark isDark: Bool) -> PaletteColor { isDark ? dark : light }
}

/// Raw token values. Views use `AppColor`; this type exists so the values can be tested without UIKit/AppKit.
enum AppPalette {
    static let canvas = ColorToken(light: .init(hex: 0xFFFFFF), dark: .init(hex: 0x0F0F0F))
    static let groupedCanvas = ColorToken(light: .init(hex: 0xF2F2F2), dark: .init(hex: 0x0F0F0F))
    static let surfaceElevated = ColorToken(light: .init(hex: 0xFFFFFF), dark: .init(hex: 0x212121))
    static let surfaceContainer = ColorToken(light: .init(hex: 0xF2F2F2), dark: .init(hex: 0x272727))
    static let thumbPlaceholder = ColorToken(light: .init(hex: 0xE5E5E5), dark: .init(hex: 0x272727))
    static let borderSubtle = ColorToken(
        light: .init(hex: 0x000000, alpha: 0x14 / 255),
        dark: .init(hex: 0xFFFFFF, alpha: 0x1A / 255)
    )
    static let separator = ColorToken(light: .init(hex: 0xE5E5E5), dark: .init(hex: 0x3F3F3F))
    static let textPrimary = ColorToken(light: .init(hex: 0x0F0F0F), dark: .init(hex: 0xF1F1F1))
    static let textSecondary = ColorToken(light: .init(hex: 0x606060), dark: .init(hex: 0xAAAAAA))
    static let accent = ColorToken(light: .init(hex: 0x065FD4), dark: .init(hex: 0x3EA6FF))
    static let ctaFill = ColorToken(light: .init(hex: 0x0F0F0F), dark: .init(hex: 0xF1F1F1))
    static let ctaText = ColorToken(light: .init(hex: 0xFFFFFF), dark: .init(hex: 0x0F0F0F))
    static let chipSelected = ColorToken(light: .init(hex: 0x0F0F0F), dark: .init(hex: 0xF1F1F1))
    static let chipSelectedText = ColorToken(light: .init(hex: 0xFFFFFF), dark: .init(hex: 0x0F0F0F))
    static let chipUnselected = ColorToken(light: .init(hex: 0xF2F2F2), dark: .init(hex: 0x272727))
    static let chipUnselectedText = ColorToken(light: .init(hex: 0x0F0F0F), dark: .init(hex: 0xF1F1F1))
    /// Media-state graphics only (watch-progress bar, Shorts glyph); never text, a button or a link color.
    /// `#FF0033` is 3.96:1 on white, which is why it carries no text.
    static let brandRed = ColorToken(light: .init(hex: 0xFF0033), dark: .init(hex: 0xFF0033))
    /// LIVE badge fill behind white text (`#CC0000`, 5.89:1 with white in both modes).
    static let liveBadge = ColorToken(light: .init(hex: 0xCC0000), dark: .init(hex: 0xCC0000))
    static let destructive = ColorToken(light: .init(hex: 0xCC0000), dark: .init(hex: 0xFF4E45))
    /// Behind white badge text (duration) on thumbnails.
    static let scrim = ColorToken(
        light: .init(hex: 0x000000, alpha: 0xCC / 255),
        dark: .init(hex: 0x000000, alpha: 0xD9 / 255)
    )
}

/// Dynamic SwiftUI colors that follow the current light/dark appearance.
enum AppColor {
    static let canvas = Color(token: AppPalette.canvas)
    static let groupedCanvas = Color(token: AppPalette.groupedCanvas)
    static let surfaceElevated = Color(token: AppPalette.surfaceElevated)
    static let surfaceContainer = Color(token: AppPalette.surfaceContainer)
    static let thumbPlaceholder = Color(token: AppPalette.thumbPlaceholder)
    static let borderSubtle = Color(token: AppPalette.borderSubtle)
    static let separator = Color(token: AppPalette.separator)
    static let textPrimary = Color(token: AppPalette.textPrimary)
    static let textSecondary = Color(token: AppPalette.textSecondary)
    /// Default interactive color; `AccentColorChoice.system` resolves to this.
    static let accent = Color(token: AppPalette.accent)
    static let ctaFill = Color(token: AppPalette.ctaFill)
    static let ctaText = Color(token: AppPalette.ctaText)
    static let chipSelected = Color(token: AppPalette.chipSelected)
    static let chipSelectedText = Color(token: AppPalette.chipSelectedText)
    static let chipUnselected = Color(token: AppPalette.chipUnselected)
    static let chipUnselectedText = Color(token: AppPalette.chipUnselectedText)
    static let brandRed = Color(token: AppPalette.brandRed)
    static let liveBadge = Color(token: AppPalette.liveBadge)
    static let destructive = Color(token: AppPalette.destructive)
    static let scrim = Color(token: AppPalette.scrim)
}

extension Color {
    init(token: ColorToken) {
        #if canImport(UIKit)
        self.init(
            uiColor: UIColor { traits in
                UIColor(palette: token.value(dark: traits.userInterfaceStyle == .dark))
            })
        #elseif canImport(AppKit)
        self.init(
            nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                return NSColor(palette: token.value(dark: isDark))
            })
        #endif
    }
}

#if canImport(UIKit)
extension UIColor {
    fileprivate convenience init(palette: PaletteColor) {
        self.init(red: palette.red, green: palette.green, blue: palette.blue, alpha: palette.alpha)
    }
}
#elseif canImport(AppKit)
extension NSColor {
    fileprivate convenience init(palette: PaletteColor) {
        self.init(srgbRed: palette.red, green: palette.green, blue: palette.blue, alpha: palette.alpha)
    }
}
#endif

// MARK: - Secondary text (#14)

extension ShapeStyle where Self == AnyShapeStyle {
    /// Secondary text. iOS uses the `textSecondary` token, which keeps ≥ 4.5:1 on every surface (the system
    /// `.secondary` is 3.44:1 on white); tvOS and native macOS keep the system `.secondary`.
    static var secondaryText: AnyShapeStyle {
        #if os(iOS)
        AnyShapeStyle(AppColor.textSecondary)
        #else
        AnyShapeStyle(.secondary)
        #endif
    }

    /// Error text: the `destructive` token on iOS (system red is 3.55:1 on white), system red elsewhere (#14).
    static var destructiveText: AnyShapeStyle {
        #if os(iOS)
        AnyShapeStyle(AppColor.destructive)
        #else
        AnyShapeStyle(.red)
        #endif
    }

    /// The LIVE badge fill behind white text: the `liveBadge` token on iOS, system red elsewhere (#14).
    static var liveBadgeFill: AnyShapeStyle {
        #if os(iOS)
        AnyShapeStyle(AppColor.liveBadge)
        #else
        AnyShapeStyle(.red)
        #endif
    }
}
