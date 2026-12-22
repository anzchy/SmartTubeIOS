/// When the unlock control of the TOS player's touch lock is on screen (#40).
///
/// The view owns the timer: while `autoHides` is true it waits `hideDelay` seconds, restarting whenever
/// `activity` changes, and then calls `timeElapsed()`. Hiding Unlock never ends the lock.
public struct UnlockVisibility: Equatable, Sendable {
    /// Seconds without interaction before Unlock hides.
    public static let hideDelay = 2.0

    public private(set) var isVisible = true
    /// Changes whenever the wait must start over.
    public private(set) var activity = 0
    /// VoiceOver or Switch Control is on, so Unlock must always be reachable.
    private var assistiveTechnologyIsOn = false
    /// Unlock has keyboard or accessibility focus.
    private var isFocused = false
    /// Unlock was brought back by assistive input (Voice Control, Full Keyboard Access), which may need longer
    /// than 2 s to act on it. Lasts until the next lock.
    private var wasRevealedByAssistiveInput = false

    public init() {}

    public var autoHides: Bool {
        isVisible && !assistiveTechnologyIsOn && !isFocused && !wasRevealedByAssistiveInput
    }

    /// The player was locked: show Unlock for its first two seconds.
    public mutating func lock() {
        wasRevealedByAssistiveInput = false
        reveal()
    }

    /// A tap on the locked player, a return to the foreground, or a new video under the same lock.
    public mutating func reveal() {
        isVisible = true
        activity += 1
    }

    public mutating func revealByAssistiveInput() {
        wasRevealedByAssistiveInput = true
        reveal()
    }

    /// Rotation keeps a hidden Unlock hidden and gives a visible one its full time again.
    public mutating func rotate() {
        if isVisible { activity += 1 }
    }

    public mutating func timeElapsed() {
        if autoHides { isVisible = false }
    }

    public mutating func setAssistiveTechnology(isOn: Bool) {
        guard isOn != assistiveTechnologyIsOn else { return }
        assistiveTechnologyIsOn = isOn
        if isOn { isVisible = true }
        activity += 1
    }

    public mutating func setFocused(_ focused: Bool) {
        guard focused != isFocused else { return }
        isFocused = focused
        activity += 1
    }
}
