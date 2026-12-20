import CoreGraphics

/// Frame math for the iPhone YouTube embed player (variant D, docs/design/player-controls-spec.md, #13).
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
