import Foundation
import Testing

@testable import SmartTubeIOSCore

// Rules under test: issue #34 §5 and §7.

/// A clock the test moves by hand.
private final class FakeClock: @unchecked Sendable {
    var now: TimeInterval = 100
}

@Suite("SponsorBlock prompt state machine (#37)")
struct SponsorPromptMachineTests {

    private let clock = FakeClock()
    private let intro = SponsorSegment(start: 10, end: 60, category: .intro)
    private let sponsor = SponsorSegment(start: 10, end: 30, category: .sponsor)

    private var settings: AppSettings {
        var settings = AppSettings()
        settings.sponsorBlockEnabled = true
        settings.sponsorBlockActions = [.sponsor: .skip, .selfPromo: .skip, .intro: .showToast, .outro: .showToast]
        return settings
    }

    private func machine(_ rules: SponsorPromptRules = .phone) -> SponsorPromptMachine {
        let clock = clock
        return SponsorPromptMachine(rules: rules, now: { clock.now })
    }

    @discardableResult
    private func tick(
        _ machine: inout SponsorPromptMachine, _ time: Double, _ segments: [SponsorSegment],
        duration: Double = 600
    ) -> SponsorPromptMachine.TickAction {
        machine.tick(at: time, segments: segments, settings: settings, duration: duration)
    }

    /// Plays from `start` for `seconds`, one tick every 250 ms.
    private func play(
        _ machine: inout SponsorPromptMachine, from start: Double, seconds: Double, _ segments: [SponsorSegment]
    ) {
        for step in 1...Int(seconds * 4) {
            clock.now += 0.25
            tick(&machine, start + Double(step) * 0.25, segments)
        }
    }

    // MARK: Skip offer

    @Test("Bug 1: ticks inside the segment never re-arm the skip offer")
    func skipOfferExpiresDespiteTicks() {
        var prompt = machine()
        tick(&prompt, 11, [intro])
        #expect(prompt.offer == .skip(intro))
        play(&prompt, from: 11, seconds: 4.75, [intro])
        #expect(prompt.offer == .skip(intro))
        play(&prompt, from: 15.75, seconds: 10, [intro])
        #expect(prompt.offer == nil, "5 s on screen is all it gets")
        #expect(prompt.skippableSegment == intro, "More still lists the skip")
    }

    @Test("Expiry needs no tick: a refresh at nextWake is enough")
    func skipOfferExpiresOnRefresh() {
        var prompt = machine()
        tick(&prompt, 11, [intro])
        #expect(prompt.nextWake == clock.now + 5)
        clock.now += 5
        prompt.refresh()
        #expect(prompt.offer == nil)
        #expect(prompt.nextWake == nil)
    }

    @Test("Lock and cover pause the skip budget", arguments: [true, false])
    func hiddenTimeDoesNotCount(locked: Bool) {
        func setHidden(_ hidden: Bool, _ prompt: inout SponsorPromptMachine) {
            if locked { prompt.setLocked(hidden) } else { prompt.setCovered(hidden) }
        }
        var prompt = machine()
        tick(&prompt, 11, [intro])
        play(&prompt, from: 11, seconds: 2, [intro])
        setHidden(true, &prompt)
        #expect(prompt.offer == nil)
        play(&prompt, from: 13, seconds: 20, [intro])
        setHidden(false, &prompt)
        #expect(prompt.offer == .skip(intro))
        #expect(prompt.nextWake == clock.now + 3)
    }

    @Test("Leaving the segment discards the offer; re-entry is a new one")
    func reentryIsANewOffer() {
        var prompt = machine()
        tick(&prompt, 11, [intro])
        play(&prompt, from: 11, seconds: 6, [intro])
        tick(&prompt, 70, [intro])
        #expect(prompt.skippableSegment == nil)
        tick(&prompt, 12, [intro])
        #expect(prompt.offer == .skip(intro))
        #expect(prompt.nextWake == clock.now + 5)
    }

    @Test("A refetched copy of the same segment is not a new offer")
    func identityIgnoresLocalID() {
        var prompt = machine()
        tick(&prompt, 11, [intro])
        play(&prompt, from: 11, seconds: 6, [intro])
        tick(&prompt, 18, [SponsorSegment(start: 10, end: 60, category: .intro)])
        #expect(prompt.offer == nil)
    }

    @Test("Skip seeks to the end, and stale ticks do not bring the offer back")
    func manualSkip() {
        var prompt = machine()
        tick(&prompt, 11, [intro])
        #expect(prompt.skip(intro, duration: 600) == .seek(to: 60))
        tick(&prompt, 11.25, [intro])
        #expect(prompt.offer == nil)
        #expect(prompt.skippableSegment == nil)
        tick(&prompt, 60, [intro])
        #expect(prompt.skip(intro, duration: 600) == nil, "Nothing to skip outside the segment")
        tick(&prompt, 12, [intro])
        #expect(prompt.offer == .skip(intro))
    }

    @Test("Manual skip near the video's end lets it play out; iPad and macOS keep seeking")
    func manualSkipNearEnd() {
        var phone = machine()
        tick(&phone, 11, [intro], duration: 61)
        #expect(phone.skip(intro, duration: 61) == .playToEnd)
        #expect(phone.offer == nil)
        var legacy = machine(.legacy)
        tick(&legacy, 11, [intro], duration: 61)
        #expect(legacy.skip(intro, duration: 61) == .seek(to: 60))
    }

    @Test("Accessibility focus holds an offer past its time")
    func focusHoldsOffer() {
        var prompt = machine()
        tick(&prompt, 11, [intro])
        prompt.setFocused(true)
        play(&prompt, from: 11, seconds: 8, [intro])
        #expect(prompt.offer == .skip(intro))
        #expect(prompt.nextWake == nil)
        prompt.setFocused(false)
        #expect(prompt.offer == nil)
    }

    // MARK: Undo

    @Test("Bug 2: after Undo the segment plays through, even with a stale tick and keyframe undershoot")
    func undoIsNotReskipped() {
        var prompt = machine()
        #expect(tick(&prompt, 10.1, [sponsor]) == .skip(to: 30, segment: sponsor))
        clock.now += 0.25
        #expect(tick(&prompt, 30, [sponsor]) == .none)
        #expect(prompt.offer == .undo(sponsor))
        #expect(prompt.undo() == 10)
        #expect(prompt.offer == nil)
        clock.now += 0.25
        #expect(tick(&prompt, 30.2, [sponsor]) == .none, "Stale tick from before the seek landed")
        clock.now += 0.25
        #expect(tick(&prompt, 9.6, [sponsor]) == .none, "The seek snapped to an earlier keyframe")
        for step in 0..<80 {
            clock.now += 0.25
            #expect(tick(&prompt, 9.85 + Double(step) * 0.25, [sponsor]) == .none)
        }
        #expect(prompt.offer == nil)
    }

    @Test("Undo tapped before the skip itself landed is still honoured")
    func undoBeforeSkipLanded() {
        var prompt = machine()
        tick(&prompt, 10.1, [sponsor])
        _ = prompt.undo()
        for time in [10.2, 30.0, 10.0, 10.25, 12] {
            clock.now += 0.25
            #expect(tick(&prompt, time, [sponsor]) == .none)
        }
    }

    @Test("Late stale ticks, inside the segment and then past it, do not cancel the Undo")
    func undoSurvivesLateStaleTicks() {
        var prompt = machine()
        tick(&prompt, 10.1, [sponsor])
        #expect(prompt.undo() == 10)
        clock.now += 0.25
        #expect(tick(&prompt, 10.2, [sponsor]) == .none)
        clock.now += 0.85
        #expect(tick(&prompt, 30, [sponsor]) == .none)
        for step in 0..<40 {
            clock.now += 0.25
            #expect(tick(&prompt, 9.7 + Double(step) * 0.25, [sponsor]) == .none)
        }
    }

    @Test("A short undone segment that plays out hands over to the next one at once")
    func shortUndoneSegmentPlaysOut() {
        let short = SponsorSegment(start: 10, end: 12, category: .sponsor)
        let next = SponsorSegment(start: 12, end: 40, category: .intro)
        var prompt = machine()
        tick(&prompt, 10.1, [short, next])
        tick(&prompt, 12, [short, next])
        _ = prompt.undo()
        play(&prompt, from: 9.75, seconds: 2.5, [short, next])
        #expect(prompt.offer == .skip(next))
    }

    @Test("Undo withdraws the Skip of the segment playback had reached")
    func undoClearsFollowingSkip() {
        let next = SponsorSegment(start: 30, end: 90, category: .intro)
        var prompt = machine()
        tick(&prompt, 10.1, [sponsor, next])
        tick(&prompt, 30, [sponsor, next])
        #expect(prompt.skippableSegment == next)
        #expect(prompt.undo() == 10)
        #expect(prompt.offer == nil)
        #expect(prompt.skippableSegment == nil)
        clock.now += 0.25
        tick(&prompt, 30.2, [sponsor, next])
        #expect(prompt.skip(next, duration: 600) == nil, "Would defeat the Undo")
    }

    @Test("A deadline that passes just before the wake is booked still gets a wake")
    func overdueUndoStillWakes() {
        var prompt = machine()
        tick(&prompt, 10.1, [sponsor])
        let deadline = clock.now + 5
        clock.now += 5.01
        #expect(prompt.nextWake == deadline)
        prompt.refresh()
        #expect(prompt.offer == nil)
        #expect(prompt.nextWake == nil)
    }

    @Test("A focused Undo is not replaced; the newer one follows with its own deadline", arguments: [2.0, 6.0])
    func focusedUndoStays(heldFor: Double) {
        let next = SponsorSegment(start: 40, end: 60, category: .selfPromo)
        var prompt = machine()
        tick(&prompt, 10.1, [sponsor, next])
        tick(&prompt, 30, [sponsor, next])
        prompt.setFocused(true)
        #expect(tick(&prompt, 40, [sponsor, next]) == .skip(to: 60, segment: next))
        let deadline = clock.now + 5
        #expect(prompt.offer == .undo(sponsor))
        clock.now += heldFor
        prompt.refresh()
        #expect(prompt.offer == .undo(sponsor))
        prompt.setFocused(false)
        #expect(prompt.offer == (heldFor < 5 ? .undo(next) : nil))
        #expect(prompt.nextWake == (heldFor < 5 ? deadline : nil))
    }

    @Test("Skip acts only on the segment it was offered for")
    func skipChecksItsSegment() {
        let preview = SponsorSegment(start: 60, end: 90, category: .outro)
        var prompt = machine()
        tick(&prompt, 11, [intro, preview])
        tick(&prompt, 60, [intro, preview])
        #expect(prompt.skip(intro, duration: 600) == nil)
        #expect(prompt.offer == .skip(preview))
    }

    @Test("Leaving the undone segment ends the suppression: re-entry skips again with a new Undo")
    func undoneSegmentSkipsAgainAfterExit() {
        var prompt = machine()
        tick(&prompt, 10.1, [sponsor])
        tick(&prompt, 30, [sponsor])
        _ = prompt.undo()
        tick(&prompt, 10, [sponsor])
        clock.now += 19.9
        tick(&prompt, 30, [sponsor])
        #expect(tick(&prompt, 12, [sponsor]) == .skip(to: 30, segment: sponsor))
        #expect(prompt.offer == .undo(sponsor))
        #expect(prompt.nextWake == clock.now + 5)
    }

    @Test("An Undo seek that never lands stops suppressing after the timeout")
    func undoSeekTimeout() {
        var prompt = machine()
        tick(&prompt, 10.1, [sponsor])
        tick(&prompt, 30, [sponsor])
        _ = prompt.undo()
        clock.now += SponsorPromptMachine.undoSeekTimeout
        tick(&prompt, 34, [sponsor])
        #expect(tick(&prompt, 12, [sponsor]) == .skip(to: 30, segment: sponsor))
    }

    @Test("The Undo deadline ignores lock and cover")
    func undoIsWallClock() {
        var prompt = machine()
        tick(&prompt, 10.1, [sponsor])
        prompt.setLocked(true)
        clock.now += 3
        prompt.setCovered(true)
        prompt.setLocked(false)
        prompt.setCovered(false)
        #expect(prompt.offer == .undo(sponsor))
        #expect(prompt.nextWake == clock.now + 2)
        prompt.setLocked(true)
        clock.now += 2
        prompt.setLocked(false)
        #expect(prompt.offer == nil)
        #expect(prompt.undo() == nil, "An expired Undo does nothing")
    }

    @Test("Undo held by a press or focus still works past its deadline")
    func heldUndo() {
        var prompt = machine()
        tick(&prompt, 10.1, [sponsor])
        prompt.setFocused(true)
        clock.now += 6
        prompt.refresh()
        #expect(prompt.offer == .undo(sponsor))
        #expect(prompt.undo() == 10)
    }

    @Test("An offer keeps its number while hidden and shown again; a re-entry gets a new one")
    func offerNumbers() {
        var prompt = machine()
        tick(&prompt, 11, [intro])
        let first = prompt.offerNumber
        #expect(first != nil)
        prompt.setCovered(true)
        #expect(prompt.offerNumber == nil)
        prompt.setCovered(false)
        #expect(prompt.offerNumber == first)
        tick(&prompt, 70, [intro])
        tick(&prompt, 11, [intro])
        #expect(prompt.offerNumber != first)
    }

    // MARK: Back to back

    @Test("Undo wins over Skip, which then gets its full time")
    func undoThenSkip() {
        let next = SponsorSegment(start: 30, end: 90, category: .intro)
        var prompt = machine()
        tick(&prompt, 10.1, [sponsor, next])
        tick(&prompt, 30, [sponsor, next])
        #expect(prompt.offer == .undo(sponsor))
        play(&prompt, from: 30, seconds: 5, [sponsor, next])
        #expect(prompt.offer == .skip(next))
        #expect(prompt.nextWake == clock.now + 5)
    }

    @Test("Skip is dropped when its segment ends behind Undo")
    func undoOutlivesSkip() {
        let next = SponsorSegment(start: 30, end: 33, category: .intro)
        var prompt = machine()
        tick(&prompt, 10.1, [sponsor, next])
        play(&prompt, from: 29.75, seconds: 6, [sponsor, next])
        #expect(prompt.offer == nil)
        #expect(prompt.skippableSegment == nil)
    }

    @Test("A stale tick in the next segment while Undo seeks back does not skip that segment")
    func undoWithAdjacentAutoSkip() {
        let next = SponsorSegment(start: 30, end: 50, category: .selfPromo)
        var prompt = machine()
        tick(&prompt, 10.1, [sponsor])
        tick(&prompt, 30, [sponsor])
        _ = prompt.undo()
        clock.now += 0.25
        #expect(tick(&prompt, 30.2, [sponsor, next]) == .none)
        clock.now += 1
        tick(&prompt, 10, [sponsor, next])
        clock.now += 20
        #expect(tick(&prompt, 30, [sponsor, next]) == .skip(to: 50, segment: next))
    }

    // MARK: iPad and macOS

    @Test("Legacy rules: Skip stays for the whole segment beside Undo, and Undo lasts 4 s")
    func legacyRules() {
        let next = SponsorSegment(start: 30, end: 90, category: .intro)
        var prompt = machine(.legacy)
        tick(&prompt, 10.1, [sponsor, next])
        tick(&prompt, 30, [sponsor, next])
        #expect(prompt.undoSegment == sponsor)
        #expect(prompt.skipOfferSegment == next)
        play(&prompt, from: 30, seconds: 4, [sponsor, next])
        #expect(prompt.undoSegment == nil)
        play(&prompt, from: 34, seconds: 30, [sponsor, next])
        #expect(prompt.skipOfferSegment == next)
    }

    @Test("Turning SponsorBlock off clears the skip offer")
    func disabled() {
        var prompt = machine()
        tick(&prompt, 11, [intro])
        prompt.tick(at: 12, segments: [intro], settings: AppSettings(), duration: 600)
        var off = settings
        off.sponsorBlockEnabled = false
        prompt.tick(at: 12, segments: [intro], settings: off, duration: 600)
        #expect(prompt.offer == nil)
    }
}
