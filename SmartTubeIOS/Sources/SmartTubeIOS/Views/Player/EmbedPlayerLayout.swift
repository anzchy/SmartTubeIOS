import CoreGraphics

/// Frame math for the iPhone YouTube embed player (variant D, docs/design/smarttube-ios-design-style.md §11, #13).
///
/// YouTube's embedded-player requirements forbid app drawn controls over the embed, so the video is a
/// 16:9 rectangle and every app control lives in the regions around it:
///  - Portrait: header (title, channel) above, controls below.
///  - Landscape: the video against the leading edge at full height, a control band on the right.
///
/// All rectangles are in the container's coordinate space; the caller passes the safe-area size.
public struct EmbedPlayerLayout: Equatable, Sendable {
    public static let aspectRatio: CGFloat = 16.0 / 9.0

    public let isLandscape: Bool
    /// The embedded player. Nothing the app draws may intersect it.
    public let video: CGRect
    /// Portrait: the title block above the video. Zero in landscape.
    public let header: CGRect
    /// Portrait: everything below the video. Landscape: the band to its right.
    public let controls: CGRect

    /// Every region the app owns, i.e. where app gestures may start (portrait: header and controls).
    public var appRegions: [CGRect] {
        isLandscape ? [controls] : [header, controls].filter { !$0.isEmpty }
    }

    /// - Parameters:
    ///   - container: size of the area available to the player (the safe area).
    ///   - headerHeight: portrait title block height.
    ///   - controlBandWidth: the narrowest landscape band that still fits the controls.
    public init(container: CGSize, headerHeight: CGFloat, controlBandWidth: CGFloat) {
        let width = max(0, container.width)
        let height = max(0, container.height)
        isLandscape = width > height
        if isLandscape {
            let videoHeight = min(height, max(0, width - controlBandWidth) / Self.aspectRatio)
            let videoWidth = videoHeight * Self.aspectRatio
            video = CGRect(x: 0, y: (height - videoHeight) / 2, width: videoWidth, height: videoHeight)
            header = .zero
            controls = CGRect(x: videoWidth, y: 0, width: width - videoWidth, height: height)
        } else {
            let headerHeight = min(headerHeight, height)
            let videoHeight = min(width / Self.aspectRatio, height - headerHeight)
            header = CGRect(x: 0, y: 0, width: width, height: headerHeight)
            video = CGRect(x: 0, y: headerHeight, width: width, height: videoHeight)
            controls = CGRect(
                x: 0, y: headerHeight + videoHeight, width: width, height: height - headerHeight - videoHeight)
        }
    }
}

/// Spacing of the TOS player's own controls around the embed (#34 §1, §3). Pure, so narrow and short screens
/// are covered by unit tests.
enum TOSControlSpacing {
    static let seekOffset: CGFloat = 90
    /// Below this width the seek buttons move in, so they never crowd Back and More.
    static let fullSeekOffsetWidth: CGFloat = 375

    /// Distance from the centre of play or pause to the centre of each seek button in the portrait row.
    static func portraitSeekOffset(width: CGFloat) -> CGFloat {
        seekOffset * min(1, max(0, width) / fullSeekOffsetWidth)
    }

    static let bandTarget: CGFloat = AppMetrics.minTouchTarget
    /// Between 44 pt targets, which leaves 31 pt between the 38 pt circles.
    static let bandGroupSpacing: CGFloat = 25
    /// Least room between the centred group and the controls at the band's ends.
    static let bandEndGap: CGFloat = 8

    /// Shortest band that holds six targets without scrolling: return, seek, play, seek, lock, More.
    static let minimumBandHeight = 6 * bandTarget + 2 * bandEndGap

    /// Spacing inside the four-button group. Shrinks evenly on short bands; nil when the band must scroll.
    static func bandGroupSpacing(height: CGFloat) -> CGFloat? {
        guard height >= minimumBandHeight else { return nil }
        return min(bandGroupSpacing, (height - minimumBandHeight) / 3)
    }
}

/// The four columns the native player's portrait transport row and action row share (variant D, #13), so each
/// seek button sits over the control below it.
///
/// The inner columns are wider than the outer ones so the seek buttons keep clear of the centred
/// play button on a 375 pt phone, where four equal columns would put them within 2 pt of it.
enum PlayerControlColumns {
    /// Back, CC, Landscape, More.
    static let weights: [CGFloat] = [0.8, 1.2, 1.2, 0.8]

    static func widths(total: CGFloat) -> [CGFloat] {
        let sum = weights.reduce(0, +)
        return weights.map { total * $0 / sum }
    }

    /// Centre x of each column, measured from the row's leading edge.
    static func centres(total: CGFloat) -> [CGFloat] {
        var x: CGFloat = 0
        return widths(total: total).map { width in
            defer { x += width }
            return x + width / 2
        }
    }
}
