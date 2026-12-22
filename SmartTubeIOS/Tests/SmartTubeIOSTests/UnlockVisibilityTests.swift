import Testing

@testable import SmartTubeIOSCore

// Rules under test: issue #34 §4.
@Suite("Unlock visibility while the TOS player is locked (#40)")
struct UnlockVisibilityTests {
    private func locked() -> UnlockVisibility {
        var unlock = UnlockVisibility()
        unlock.lock()
        return unlock
    }

    private func hidden() -> UnlockVisibility {
        var unlock = locked()
        unlock.timeElapsed()
        return unlock
    }

    @Test("Locking shows Unlock, which hides after the delay; a tap brings it back")
    func hidesAndReveals() {
        var unlock = locked()
        #expect(unlock.isVisible && unlock.autoHides)
        unlock.timeElapsed()
        #expect(!unlock.isVisible && !unlock.autoHides)
        unlock.reveal()
        #expect(unlock.isVisible && unlock.autoHides)
    }

    @Test("Each tap restarts the wait")
    func tapRestartsTheWait() {
        var unlock = locked()
        let before = unlock.activity
        unlock.reveal()
        #expect(unlock.activity != before)
    }

    @Test("Rotation keeps a hidden Unlock hidden and restarts a visible one")
    func rotation() {
        var unlock = hidden()
        unlock.rotate()
        #expect(!unlock.isVisible)
        unlock.reveal()
        let before = unlock.activity
        unlock.rotate()
        #expect(unlock.isVisible && unlock.activity != before)
    }

    @Test("VoiceOver or Switch Control turned on mid-lock reveals Unlock and keeps it")
    func assistiveTechnology() {
        var unlock = hidden()
        unlock.setAssistiveTechnology(isOn: true)
        unlock.timeElapsed()
        #expect(unlock.isVisible && !unlock.autoHides)
        unlock.setAssistiveTechnology(isOn: false)
        #expect(unlock.autoHides)
    }

    @Test("Unlock stays while it has focus")
    func focus() {
        var unlock = locked()
        unlock.setFocused(true)
        unlock.timeElapsed()
        #expect(unlock.isVisible)
        unlock.setFocused(false)
        unlock.timeElapsed()
        #expect(!unlock.isVisible)
    }

    @Test("Revealed by assistive input it stays until the next lock")
    func assistiveReveal() {
        var unlock = hidden()
        unlock.revealByAssistiveInput()
        unlock.reveal()
        unlock.timeElapsed()
        #expect(unlock.isVisible)
        unlock.lock()
        #expect(unlock.autoHides)
    }
}
