import Testing

@testable import SmartTubeIOSCore

/// Variant D player states (docs/design/smarttube-ios-design-style.md §11, #13): controls visible, clean viewing, touch locked.
@Suite("Player chrome states")
struct PlayerChromeTests {
    private func playing() -> PlayerChrome {
        var chrome = PlayerChrome()
        chrome.setPlaying(true)
        return chrome
    }

    @Test("A player opens with its controls visible")
    func opensWithControls() {
        #expect(PlayerChrome().mode == .controls)
    }

    @Test("Tapping the video toggles between controls and clean viewing")
    func tapTogglesCleanViewing() {
        var chrome = playing()
        chrome.tapVideo()
        #expect(chrome.mode == .clean)
        chrome.tapVideo()
        #expect(chrome.mode == .controls)
    }

    @Test("Inactivity while playing returns to clean viewing")
    func inactivityWhilePlayingHides() {
        var chrome = playing()
        #expect(chrome.autoHides)
        chrome.inactivityElapsed()
        #expect(chrome.mode == .clean)
    }

    @Test("Controls stay while paused")
    func pausedKeepsControls() {
        var chrome = PlayerChrome()
        chrome.setPlaying(false)
        #expect(!chrome.autoHides)
        chrome.inactivityElapsed()
        #expect(chrome.mode == .controls)
    }

    @Test("Pausing during clean viewing brings the controls back")
    func pauseRevealsControls() {
        var chrome = playing()
        chrome.inactivityElapsed()
        chrome.setPlaying(false)
        #expect(chrome.mode == .controls)
    }

    @Test("An open settings sheet or focused control holds the controls")
    func holdKeepsControls() {
        var chrome = playing()
        chrome.setHoldingControls(true)
        #expect(!chrome.autoHides)
        chrome.inactivityElapsed()
        #expect(chrome.mode == .controls)
        chrome.setHoldingControls(false)
        #expect(chrome.autoHides)
    }

    @Test("Locking shows only the unlock; taps and inactivity do nothing")
    func lockIgnoresTouches() {
        var chrome = playing()
        chrome.lock()
        #expect(chrome.mode == .locked)
        chrome.tapVideo()
        chrome.inactivityElapsed()
        chrome.setPlaying(false)
        #expect(chrome.mode == .locked)
        #expect(!chrome.autoHides)
        #expect(!chrome.acceptsPlayerActions)
    }

    @Test("Unlocking restores the controls")
    func unlockRestoresControls() {
        var chrome = playing()
        chrome.lock()
        chrome.unlock()
        #expect(chrome.mode == .controls)
        #expect(chrome.acceptsPlayerActions)
    }

    @Test("Locking keeps the play state as it was")
    func lockPreservesPlayState() {
        var paused = PlayerChrome()
        paused.setPlaying(false)
        paused.lock()
        #expect(!paused.isPlaying)
        var running = playing()
        running.lock()
        #expect(running.isPlaying)
    }

    @Test("Controls are visible only in the controls state")
    func controlsVisibility() {
        var chrome = playing()
        #expect(chrome.showsControls)
        chrome.inactivityElapsed()
        #expect(!chrome.showsControls)
        chrome.tapVideo()
        chrome.lock()
        #expect(!chrome.showsControls)
    }

    @Test("A tap while paused keeps the controls, since no new pause would bring them back")
    func tapWhilePausedKeepsControls() {
        var chrome = PlayerChrome()
        chrome.setPlaying(false)
        chrome.tapVideo()
        #expect(chrome.mode == .controls)
    }

    @Test("A tap while a sheet or focused control holds the controls keeps them")
    func tapWhileHeldKeepsControls() {
        var chrome = playing()
        chrome.setHoldingControls(true)
        chrome.tapVideo()
        #expect(chrome.mode == .controls)
        chrome.setHoldingControls(false)
        chrome.tapVideo()
        #expect(chrome.mode == .clean)
    }

    @Test("Leaving landscape resets clean viewing to controls")
    func resetToControlsLeavesCleanViewing() {
        var chrome = playing()
        chrome.inactivityElapsed()
        chrome.resetToControls()
        #expect(chrome.mode == .controls)
    }

    @Test("Resetting to controls never unlocks")
    func resetToControlsKeepsLock() {
        var chrome = playing()
        chrome.lock()
        chrome.resetToControls()
        #expect(chrome.mode == .locked)
        #expect(!chrome.acceptsPlayerActions)
    }
}
