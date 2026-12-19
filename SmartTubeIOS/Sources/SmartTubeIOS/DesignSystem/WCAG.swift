import Foundation

/// An sRGB color with straight (non-premultiplied) alpha, used as the raw value of a design token.
struct PaletteColor: Equatable, Sendable {
    let red: Double
    let green: Double
    let blue: Double
    let alpha: Double

    /// `hex` is `0xRRGGBB`; `alpha` is 0...1.
    init(hex: UInt32, alpha: Double = 1) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
        self.alpha = alpha
    }

    private init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
        alpha = 1
    }

    /// Source-over composite of this color onto an opaque `background`.
    func composited(over background: PaletteColor) -> PaletteColor {
        PaletteColor(
            red: red * alpha + background.red * (1 - alpha),
            green: green * alpha + background.green * (1 - alpha),
            blue: blue * alpha + background.blue * (1 - alpha)
        )
    }
}

/// WCAG 2.x relative luminance and contrast ratio.
enum WCAG {
    static func relativeLuminance(_ color: PaletteColor) -> Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
    }

    /// Contrast ratio (1...21) between two colors. A translucent `foreground` is composited over `background`
    /// first; `background` is treated as opaque.
    static func contrastRatio(_ foreground: PaletteColor, _ background: PaletteColor) -> Double {
        let fg = relativeLuminance(foreground.composited(over: background))
        let bg = relativeLuminance(background)
        return (max(fg, bg) + 0.05) / (min(fg, bg) + 0.05)
    }
}
