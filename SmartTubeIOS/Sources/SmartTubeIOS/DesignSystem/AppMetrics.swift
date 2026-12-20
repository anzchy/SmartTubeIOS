import CoreGraphics
import Foundation

// Design-system metrics. Values: docs/design/smarttube-ios-design-style.md §4 ("Spacing, radius, size").
enum AppMetrics {
    /// The spacing scale: 4 · 8 · 12 · 16 · 24.
    enum Spacing {
        static let xSmall: CGFloat = 4
        static let small: CGFloat = 8
        static let medium: CGFloat = 12
        static let large: CGFloat = 16
        static let xLarge: CGFloat = 24
    }

    enum Radius {
        static let badge: CGFloat = 4
        /// Cards and thumbnails.
        static let card: CGFloat = 12
        /// Text fields such as the Search bar.
        static let field: CGFloat = 10
    }

    /// Horizontal inset for cards and lists.
    static let screenInset: CGFloat = 14
    /// Horizontal inset for empty states.
    static let emptyStateInset: CGFloat = 32
    /// Symbol size in an empty state.
    static let emptyStateSymbolSize: CGFloat = 40

    /// Minimum hit area for any control, in points (Apple HIG).
    static let minTouchTarget: CGFloat = 44
    /// Visual chip height; the hit area is still `minTouchTarget`.
    static let chipHeight: CGFloat = 32
    static let chipGap: CGFloat = Spacing.small
    static let avatarSize: CGFloat = 36
    /// Settings colour dots (#11): the Accent Color list, its root-row preview, and SponsorBlock categories.
    static let swatchSize: CGFloat = 20
    static let swatchPreviewSize: CGFloat = 12
    static let categoryDotSize: CGFloat = 10
    static let borderWidth: CGFloat = 1

    /// Primary pill button horizontal padding.
    static let pillHorizontalPadding: CGFloat = Spacing.xLarge

    /// Pressed feedback shared by card and pill button styles.
    enum Press {
        static let opacity: Double = 0.85
        static let scale: CGFloat = 0.985
        /// PIN keys are small targets, so they shrink a little more visibly than cards.
        static let keyScale: CGFloat = 0.94
        /// Seconds; the doc caps press feedback at 80 ms.
        static let duration: TimeInterval = 0.08
    }

    /// PIN keypad key diameter (#10).
    static let pinKeySize: CGFloat = 72

    /// Opacity for disabled rows and buttons.
    static let disabledOpacity: Double = 0.4
}
