import Foundation

/// Decides whether the embed player may reload itself after its WebContent process was terminated
/// (a WebKit crash, or the system reclaiming memory). One automatic reload per video per `window`, so a
/// page that crashes every time cannot spin: the second crash shows the player error instead.
public struct WebContentRecoveryPolicy: Sendable {
    /// Seconds a video must go without a recovery before it may have another.
    public static let window: TimeInterval = 30

    private var lastReload: [String: Date] = [:]

    public init() {}

    /// True when `videoId` may reload now; records the reload so the next crash inside the window is refused.
    public mutating func shouldReload(videoId: String, now: Date) -> Bool {
        if let last = lastReload[videoId], now.timeIntervalSince(last) < Self.window { return false }
        lastReload[videoId] = now
        return true
    }
}
