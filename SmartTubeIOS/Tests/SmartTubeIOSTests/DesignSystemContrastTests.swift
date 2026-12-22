import Testing

@testable import SmartTubeIOS

@Suite("Design-system color contrast (WCAG 2.x)")
struct DesignSystemContrastTests {

    @Test("Contrast ratio matches WCAG reference values")
    func wcagReferenceValues() {
        let black = PaletteColor(hex: 0x000000)
        let white = PaletteColor(hex: 0xFFFFFF)
        #expect(abs(WCAG.contrastRatio(black, white) - 21) < 0.01)
        #expect(abs(WCAG.contrastRatio(white, white) - 1) < 0.01)
        // Order of arguments does not matter.
        #expect(WCAG.contrastRatio(white, black) == WCAG.contrastRatio(black, white))
        // #606060 on white is 6.29:1 (design style doc §2).
        #expect(abs(WCAG.contrastRatio(PaletteColor(hex: 0x606060), white) - 6.29) < 0.01)
    }

    #if os(iOS)
    @Test("White Unlock on its translucent fill reads on the player's black (#40)")
    func unlockFill() {
        let fill = PaletteColor(hex: 0xFFFFFF, alpha: TOSDMetrics.unlockFillOpacity)
            .composited(over: PaletteColor(hex: 0x000000))
        #expect(abs(WCAG.contrastRatio(PaletteColor(hex: 0xFFFFFF), fill) - 5.74) < 0.01)
    }
    #endif

    /// A documented pair: foreground and background tokens, the appearance, and the ratio published in the
    /// "Checked ratios" table of docs/design/smarttube-ios-design-style.md §2.
    struct DocumentedPair: CustomTestStringConvertible, Sendable {
        let name: String
        let foreground: ColorToken
        let background: ColorToken
        let dark: Bool
        let ratio: Double
        var testDescription: String { "\(name) (\(dark ? "dark" : "light"))" }
    }

    static let documentedPairs: [DocumentedPair] = [
        .init(
            name: "textPrimary on canvas", foreground: AppPalette.textPrimary, background: AppPalette.canvas,
            dark: false, ratio: 19.17),
        .init(
            name: "textPrimary on canvas", foreground: AppPalette.textPrimary, background: AppPalette.canvas,
            dark: true, ratio: 16.97),
        .init(
            name: "textSecondary on canvas", foreground: AppPalette.textSecondary, background: AppPalette.canvas,
            dark: false, ratio: 6.29),
        .init(
            name: "textSecondary on canvas", foreground: AppPalette.textSecondary, background: AppPalette.canvas,
            dark: true, ratio: 8.25),
        .init(
            name: "textSecondary on surfaceContainer", foreground: AppPalette.textSecondary,
            background: AppPalette.surfaceContainer, dark: false, ratio: 5.62),
        .init(
            name: "textSecondary on surfaceContainer", foreground: AppPalette.textSecondary,
            background: AppPalette.surfaceContainer, dark: true, ratio: 6.43),
        .init(
            name: "textSecondary on surfaceElevated", foreground: AppPalette.textSecondary,
            background: AppPalette.surfaceElevated, dark: true, ratio: 6.93),
        .init(
            name: "accent on canvas", foreground: AppPalette.accent, background: AppPalette.canvas, dark: false,
            ratio: 5.84),
        .init(
            name: "accent on canvas", foreground: AppPalette.accent, background: AppPalette.canvas, dark: true,
            ratio: 7.40),
        .init(
            name: "accent on surfaceElevated", foreground: AppPalette.accent, background: AppPalette.surfaceElevated,
            dark: true, ratio: 6.21),
        .init(
            name: "ctaText on ctaFill", foreground: AppPalette.ctaText, background: AppPalette.ctaFill, dark: false,
            ratio: 19.17),
        .init(
            name: "ctaText on ctaFill", foreground: AppPalette.ctaText, background: AppPalette.ctaFill, dark: true,
            ratio: 16.97),
        .init(
            name: "destructive on canvas", foreground: AppPalette.destructive, background: AppPalette.canvas,
            dark: false, ratio: 5.89),
        .init(
            name: "destructive on surfaceElevated", foreground: AppPalette.destructive,
            background: AppPalette.surfaceElevated, dark: true, ratio: 4.93),
        .init(
            name: "brandRed on canvas", foreground: AppPalette.brandRed, background: AppPalette.canvas, dark: true,
            ratio: 4.84),
        // Filled blue button. The doc's 7.40 for black on dark accent is a typo: #000 on #3EA6FF is 8.10.
        .init(name: "white on accent", foreground: white, background: AppPalette.accent, dark: false, ratio: 5.84),
        .init(name: "black on accent", foreground: black, background: AppPalette.accent, dark: true, ratio: 8.10),
    ]

    @Test("Token values reproduce the documented ratios", arguments: documentedPairs)
    func documentedRatios(pair: DocumentedPair) {
        let ratio = WCAG.contrastRatio(pair.foreground.value(dark: pair.dark), pair.background.value(dark: pair.dark))
        #expect(abs(ratio - pair.ratio) < 0.01, "got \(ratio)")
    }

    /// Minimums from issue #2 and the design style doc: body text AA 4.5:1; inverse-neutral CTAs and selected
    /// chips ≥ 7:1 so they stay legible whatever accent the user picks.
    struct MinimumPair: CustomTestStringConvertible, Sendable {
        let name: String
        let foreground: ColorToken
        let background: ColorToken
        let minimum: Double
        var testDescription: String { name }
    }

    static let minimumPairs: [MinimumPair] = [
        .init(
            name: "textPrimary on canvas", foreground: AppPalette.textPrimary, background: AppPalette.canvas,
            minimum: 4.5),
        .init(
            name: "textPrimary on surfaceElevated", foreground: AppPalette.textPrimary,
            background: AppPalette.surfaceElevated, minimum: 4.5),
        .init(
            name: "textSecondary on canvas", foreground: AppPalette.textSecondary, background: AppPalette.canvas,
            minimum: 4.5),
        .init(
            name: "textSecondary on groupedCanvas", foreground: AppPalette.textSecondary,
            background: AppPalette.groupedCanvas, minimum: 4.5),
        .init(
            name: "textSecondary on surfaceElevated", foreground: AppPalette.textSecondary,
            background: AppPalette.surfaceElevated, minimum: 4.5),
        .init(
            name: "textSecondary on surfaceContainer", foreground: AppPalette.textSecondary,
            background: AppPalette.surfaceContainer, minimum: 4.5),
        .init(name: "accent on canvas", foreground: AppPalette.accent, background: AppPalette.canvas, minimum: 4.5),
        .init(name: "ctaText on ctaFill", foreground: AppPalette.ctaText, background: AppPalette.ctaFill, minimum: 7),
        .init(
            name: "chipSelectedText on chipSelected", foreground: AppPalette.chipSelectedText,
            background: AppPalette.chipSelected, minimum: 7),
        .init(
            name: "chipUnselectedText on chipUnselected", foreground: AppPalette.chipUnselectedText,
            background: AppPalette.chipUnselected, minimum: 4.5),
        .init(
            name: "destructive on canvas", foreground: AppPalette.destructive, background: AppPalette.canvas,
            minimum: 4.5),
        .init(
            name: "destructive on surfaceContainer", foreground: AppPalette.destructive,
            background: AppPalette.surfaceContainer, minimum: 4.5),
        .init(
            name: "white on scrim over white", foreground: white, background: AppPalette.scrimOverWhite, minimum: 4.5),
        .init(name: "white on liveBadge", foreground: white, background: AppPalette.liveBadge, minimum: 4.5),
        // Graphics (progress bar, Shorts glyph) need 3:1 against the canvas.
        .init(name: "brandRed on canvas", foreground: AppPalette.brandRed, background: AppPalette.canvas, minimum: 3),
    ]

    @Test("Pairs meet their minimum in light and dark", arguments: minimumPairs, [false, true])
    func minimums(pair: MinimumPair, dark: Bool) {
        let ratio = WCAG.contrastRatio(pair.foreground.value(dark: dark), pair.background.value(dark: dark))
        #expect(ratio >= pair.minimum, "got \(ratio)")
    }
}

private let white = ColorToken(light: .init(hex: 0xFFFFFF), dark: .init(hex: 0xFFFFFF))
private let black = ColorToken(light: .init(hex: 0x000000), dark: .init(hex: 0x000000))

extension AppPalette {
    /// Worst case for the duration badge: the translucent scrim over a pure-white thumbnail frame.
    fileprivate static var scrimOverWhite: ColorToken {
        let white = PaletteColor(hex: 0xFFFFFF)
        return ColorToken(light: scrim.light.composited(over: white), dark: scrim.dark.composited(over: white))
    }
}
