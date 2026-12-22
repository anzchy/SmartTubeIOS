import Foundation

/// What the iPhone player shows around the video (variant D, docs/design/smarttube-ios-design-style.md §11, #13).
public enum PlayerChromeMode: Equatable, Sendable {
    /// Navigation, transport and settings are on screen.
    case controls
    /// Only the video; a tap on the video brings the controls back.
    case clean
    /// Pocket lock: only the centred unlock responds.
    case locked
}

/// The player's control states and their transitions, independent of the playback engine.
///
/// The view owns the inactivity timer: it waits while `autoHides` is true and then calls `inactivityElapsed()`.
/// Locking never changes playback; `isPlaying` only records what the engine reports.
public struct PlayerChrome: Equatable, Sendable {
    public private(set) var mode: PlayerChromeMode = .controls
    public private(set) var isPlaying = false
    /// A settings sheet is open, a control has focus or the viewer is scrubbing.
    public private(set) var isHoldingControls = false

    public init() {}

    public var showsControls: Bool { mode == .controls }

    /// Player gestures and controls act only when the player is unlocked.
    public var acceptsPlayerActions: Bool { mode != .locked }

    /// Whether the view should run the inactivity timer.
    public var autoHides: Bool { mode == .controls && isPlaying && !isHoldingControls }

    /// A tap on the unobstructed video area. Controls give way to clean viewing only while playing and not
    /// held: a paused player never emits a new transition that would bring them back.
    public mutating func tapVideo() {
        switch mode {
        case .controls: if isPlaying && !isHoldingControls { mode = .clean }
        case .clean: mode = .controls
        case .locked: break
        }
    }

    public mutating func inactivityElapsed() {
        if autoHides { mode = .clean }
    }

    public mutating func setPlaying(_ playing: Bool) {
        isPlaying = playing
        // Controls stay available while paused.
        if !playing, mode == .clean { mode = .controls }
    }

    public mutating func setHoldingControls(_ holding: Bool) {
        isHoldingControls = holding
        if holding, mode == .clean { mode = .controls }
    }

    /// Leaving landscape: clean viewing returns to controls. A lock is kept (rotation never unlocks).
    public mutating func resetToControls() {
        if mode == .clean { mode = .controls }
    }

    public mutating func lock() { mode = .locked }

    public mutating func unlock() {
        if mode == .locked { mode = .controls }
    }
}
