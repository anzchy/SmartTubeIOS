import Foundation

// MARK: - SponsorPromptMachine (#37)
//
// Owns everything about a SponsorBlock prompt that depends on time or history: how long an offer may stay,
// what outranks what, and which segment must be left alone after Undo. `SponsorBlockDecisionEngine` stays the
// one place that says what a segment's category asks for. The view model feeds ticks and visibility in and
// performs the seeks this returns; the views only read `offer` and `skippableSegment`.

/// Timing and presentation rules, which differ per layout.
public struct SponsorPromptRules: Equatable, Sendable {
    /// Seconds a skip offer may be on screen. Nil: as long as playback is inside the segment.
    public let skipVisibleSeconds: TimeInterval?
    /// Seconds an undo offer lives after the auto-skip, visible or not.
    public let undoSeconds: TimeInterval
    /// A manual skip into the last moments of the video lets it play out instead of seeking, as auto-skip does.
    public let manualSkipPlaysToEnd: Bool

    /// iPhone TOS player.
    public static let phone = SponsorPromptRules(skipVisibleSeconds: 5, undoSeconds: 5, manualSkipPlaysToEnd: true)
    /// iPad and macOS, which keep their earlier presentation and timing.
    public static let legacy = SponsorPromptRules(skipVisibleSeconds: nil, undoSeconds: 4, manualSkipPlaysToEnd: false)
}

/// What the player offers the viewer: skip the current segment, or go back to one that was auto-skipped.
public enum SponsorOffer: Equatable, Sendable {
    case skip(SponsorSegment)
    case undo(SponsorSegment)

    public var segment: SponsorSegment {
        switch self {
        case .skip(let segment), .undo(let segment): segment
        }
    }
}

public struct SponsorPromptMachine: Sendable {
    public enum TickAction: Equatable, Sendable {
        case none
        case skip(to: Double, segment: SponsorSegment)
        /// The segment runs to the end of the video: let it play out.
        case playToEnd(SponsorSegment)
    }

    public enum SkipAction: Equatable, Sendable {
        case seek(to: Double)
        case playToEnd
    }

    /// An Undo seek that has not landed by now is treated as lost.
    static let undoSeekTimeout: TimeInterval = 4
    /// Ticks this soon after Undo may still describe the position before the seek.
    static let undoSettleTime: TimeInterval = 1
    /// How far before the segment a seek may land (keyframe snapping) and still count as being in it.
    static let preStartTolerance: TimeInterval = 1
    /// The furthest playback can advance in a second, above the fastest speed on offer. A larger step is a seek.
    static let maximumRate = 4.0

    private struct SkipOffer {
        var segment: SponsorSegment
        /// Visible seconds left; nil when the rules set no limit.
        var remaining: TimeInterval?
        var number: Int
    }

    private struct UndoOffer {
        var segment: SponsorSegment
        var deadline: TimeInterval
        var number: Int
    }

    private struct Undone {
        var segment: SponsorSegment
        var since: TimeInterval
        /// The last position reported inside the segment, and when.
        var lastInside: (time: Double, at: TimeInterval)?
        /// Playback is past `start` for certain, so a position before it means the viewer went back.
        var hasEntered = false
    }

    private let rules: SponsorPromptRules
    private let now: @Sendable () -> TimeInterval

    private var skipOffer: SkipOffer?
    private var undoOffer: UndoOffer?
    /// A newer Undo, waiting for the focused one to be released.
    private var queuedUndo: UndoOffer?
    /// An auto-skip whose seek has not passed the segment's end yet.
    private var skipping: SponsorSegment?
    /// The segment the viewer asked to watch after all; not auto-skipped until playback leaves it.
    private var undone: Undone?
    /// A segment already skipped by hand; not offered again until playback leaves it.
    private var consumed: SponsorSegment?
    private var offersMade = 0
    private var isLocked = false
    private var isCovered = false
    private var focused: SponsorOffer?
    private var lastUpdate: TimeInterval

    /// The one prompt to present now, if any.
    public private(set) var offer: SponsorOffer?
    /// Identifies the presented offer: hiding and showing it again keeps the number, a re-entry gets a new one.
    public var offerNumber: Int? {
        switch offer {
        case .skip: skipOffer?.number
        case .undo: undoOffer?.number
        case nil: nil
        }
    }
    /// The segment More may offer to skip: playback is inside it, whether or not its prompt has expired.
    public var skippableSegment: SponsorSegment? { skipOffer?.segment }

    // iPad and macOS show both prompts side by side and know no lock or cover.
    public var skipOfferSegment: SponsorSegment? { isExpired(skipOffer) ? nil : skipOffer?.segment }
    public var undoSegment: SponsorSegment? { undoOffer?.segment }

    /// The segment auto-skip leaves alone at the moment, because its skip is in flight or was undone.
    public var heldSegment: SponsorSegment? { undone?.segment ?? skipping }

    public init(
        rules: SponsorPromptRules,
        now: @escaping @Sendable () -> TimeInterval = SponsorPromptMachine.monotonicNow
    ) {
        self.rules = rules
        self.now = now
        lastUpdate = now()
    }

    private static let clockStart = ContinuousClock.now

    /// Seconds on a clock that never jumps and keeps running while the device sleeps.
    public static let monotonicNow: @Sendable () -> TimeInterval = {
        let elapsed = (ContinuousClock.now - clockStart).components
        return TimeInterval(elapsed.seconds) + TimeInterval(elapsed.attoseconds) / 1e18
    }

    // MARK: Inputs

    /// The playhead moved to `time`. The caller performs the returned action.
    @discardableResult
    public mutating func tick(
        at time: Double, segments: [SponsorSegment], settings: AppSettings, duration: Double
    ) -> TickAction {
        advance()
        defer { present() }

        if let skipped = skipping, time >= skipped.end || time < skipped.start { skipping = nil }
        if let segment = consumed, !segment.contains(time) { consumed = nil }
        if waitsForUndo(at: time) { return .none }

        let decision = SponsorBlockDecisionEngine.decide(
            at: time,
            segments: segments.filter { segment in undone.map { !$0.segment.isSame(as: segment) } ?? true },
            settings: settings,
            isSkipInProgress: skipping != nil,
            duration: duration)

        switch decision {
        case .clearToast:
            skipOffer = nil
            return .none
        case .none:
            return .none
        case .skipToPlaybackEnd(let segment):
            skipOffer = nil
            return .playToEnd(segment)
        case .skip(let target, let segment):
            skipOffer = nil
            skipping = segment
            offersMade += 1
            let undo = UndoOffer(segment: segment, deadline: now() + rules.undoSeconds, number: offersMade)
            if let undoOffer, isFocused(.undo(undoOffer.segment)) { queuedUndo = undo } else { undoOffer = undo }
            return .skip(to: target, segment: segment)
        case .showToast(let segment):
            if consumed?.isSame(as: segment) == true {
                skipOffer = nil
            } else if skipOffer?.segment.isSame(as: segment) != true {
                offersMade += 1
                skipOffer = SkipOffer(segment: segment, remaining: rules.skipVisibleSeconds, number: offersMade)
            }
            return .none
        }
    }

    /// The viewer chose Skip for `expected`. Nil when playback is no longer inside that segment.
    public mutating func skip(_ expected: SponsorSegment, duration: Double) -> SkipAction? {
        advance()
        defer { present() }
        guard let segment = skipOffer?.segment, segment.isSame(as: expected) else { return nil }
        skipOffer = nil
        consumed = segment
        if rules.manualSkipPlaysToEnd, SponsorBlockDecisionEngine.reachesEnd(segment, duration: duration) {
            return .playToEnd
        }
        return .seek(to: segment.end)
    }

    /// The viewer chose Undo. Returns where to seek, or nil when the offer has expired.
    public mutating func undo() -> Double? {
        advance()
        defer { present() }
        guard let segment = undoOffer?.segment, !isUndoExpired || isFocused(.undo(segment)) else { return nil }
        undoOffer = nil
        queuedUndo = nil
        // It belongs to the place playback is about to leave.
        skipOffer = nil
        skipping = nil
        undone = Undone(segment: segment, since: now())
        return segment.start
    }

    public mutating func setLocked(_ locked: Bool) {
        update { $0.isLocked = locked }
    }

    /// A sheet or panel covers the prompt's place.
    public mutating func setCovered(_ covered: Bool) {
        update { $0.isCovered = covered }
    }

    /// The presented prompt is being pressed or has accessibility focus, which keeps it from expiring.
    public mutating func setFocused(_ hasFocus: Bool) {
        update { $0.focused = hasFocus ? $0.offer : nil }
    }

    /// Applies the passage of time; call at `nextWake`.
    public mutating func refresh() {
        update { _ in }
    }

    /// When `refresh()` is next needed, on the machine's clock.
    public var nextWake: TimeInterval? {
        var wakes: [TimeInterval] = []
        // Also when the deadline has just passed: nothing else would remove the offer while playback is paused.
        if let undoOffer, !isFocused(.undo(undoOffer.segment)) { wakes.append(undoOffer.deadline) }
        if case .skip = offer, let remaining = skipOffer?.remaining, remaining > 0 {
            wakes.append(lastUpdate + remaining)
        }
        return wakes.min()
    }

    // MARK: Internals

    private mutating func update(_ change: (inout Self) -> Void) {
        advance()
        change(&self)
        present()
    }

    /// Charges the time since the last call to the skip offer, if it was on screen.
    private mutating func advance() {
        let current = now()
        defer { lastUpdate = current }
        guard case .skip = offer, let remaining = skipOffer?.remaining else { return }
        skipOffer?.remaining = remaining - (current - lastUpdate)
    }

    /// Picks the prompt: validity, then lock and cover, then accessibility focus, then Undo, then Skip.
    private mutating func present() {
        if let queued = queuedUndo, !isFocused(undoOffer.map { .undo($0.segment) }) {
            undoOffer = queued
            queuedUndo = nil
        }
        if isUndoExpired, !isFocused(undoOffer.map { .undo($0.segment) }) { undoOffer = nil }
        let undo = undoOffer.map { SponsorOffer.undo($0.segment) }
        var skip = skipOffer.map { SponsorOffer.skip($0.segment) }
        if isExpired(skipOffer), !isFocused(skip) { skip = nil }

        if isLocked || isCovered {
            offer = nil
        } else if isFocused(skip) {
            offer = skip
        } else {
            offer = undo ?? skip
        }
        if focused != nil, !isFocused(offer) { focused = nil }
    }

    private func isFocused(_ candidate: SponsorOffer?) -> Bool {
        candidate != nil && candidate == focused
    }

    private var isUndoExpired: Bool { undoOffer.map { now() >= $0.deadline } ?? false }

    private func isExpired(_ offer: SkipOffer?) -> Bool { (offer?.remaining).map { $0 <= 0 } ?? false }

    /// Tracks the undone segment. True while the Undo seek may still be in flight and ticks cannot be trusted.
    ///
    /// Ticks from before the seek look like any other, and one may even fall inside the segment. So until the
    /// timeout, only playback running out of the segment counts as leaving it; a jump out is taken as stale.
    private mutating func waitsForUndo(at time: Double) -> Bool {
        guard var current = undone else { return false }
        let present = now()
        let elapsed = present - current.since
        let tolerance = current.hasEntered ? 0 : Self.preStartTolerance
        if current.segment.contains(time, tolerance: tolerance) {
            current.lastInside = (time, present)
            if elapsed >= Self.undoSettleTime, time >= current.segment.start { current.hasEntered = true }
            undone = current
            return false
        }
        let playedOut =
            elapsed >= Self.undoSettleTime && time >= current.segment.end
            && current.lastInside.map { time - $0.time <= (present - $0.at) * Self.maximumRate } ?? false
        if playedOut || elapsed >= Self.undoSeekTimeout {
            undone = nil
            return false
        }
        return true
    }
}

extension SponsorSegment {
    /// The same SponsorBlock segment, however often it was fetched (`id` is new each time).
    public func isSame(as other: SponsorSegment) -> Bool {
        if let apiUUID, let otherUUID = other.apiUUID { return apiUUID == otherUUID }
        return category == other.category && start == other.start && end == other.end
    }

    fileprivate func contains(_ time: Double, tolerance: Double = 0) -> Bool {
        time >= start - tolerance && time < end
    }
}
