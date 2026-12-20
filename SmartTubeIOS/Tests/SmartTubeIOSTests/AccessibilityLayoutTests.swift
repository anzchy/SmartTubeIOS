import Testing

@testable import SmartTubeIOS

#if os(iOS)
/// #14: at accessibility text sizes, video grids drop to one column so titles and metadata stay readable.
@Suite("Accessibility layout")
@MainActor
struct AccessibilityLayoutTests {
    @Test("Standard text sizes keep the configured column count")
    func standardSizesKeepConfiguredColumns() {
        #expect(videoGridColumnCount(configured: 1, isAccessibilitySize: false) == 1)
        #expect(videoGridColumnCount(configured: 2, isAccessibilitySize: false) == 2)
        #expect(videoGridColumnCount(configured: 4, isAccessibilitySize: false) == 4)
    }

    @Test("Accessibility text sizes use one column")
    func accessibilitySizesUseOneColumn() {
        #expect(videoGridColumnCount(configured: 1, isAccessibilitySize: true) == 1)
        #expect(videoGridColumnCount(configured: 2, isAccessibilitySize: true) == 1)
        #expect(videoGridColumnCount(configured: 4, isAccessibilitySize: true) == 1)
    }
}
#endif
