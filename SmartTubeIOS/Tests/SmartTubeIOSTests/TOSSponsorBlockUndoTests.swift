#if !os(tvOS)
import Foundation
import Testing

@testable import SmartTubeIOSCore
@testable import SmartTubeIOS

// MARK: - TOSSponsorBlockUndoTests (#20)
//
// The rules live in SponsorPromptMachine (see SponsorPromptMachineTests). This suite covers the view-model
// wiring: an auto-skip populates `recentAutoSkip`, and `undoAutoSkip()` clears it without the segment being
// skipped again.

@Suite("TOS SponsorBlock undo-auto-skip (#20)", .serialized)
@MainActor
struct TOSSponsorBlockUndoTests {

    private func makeVM(segments: [SponsorSegment]) -> TOSPlayerViewModel {
        let vm = TOSPlayerViewModel(videoId: "test_undo_skip", api: InnerTubeAPI())
        var settings = AppSettings()
        settings.sponsorBlockEnabled = true
        settings.sponsorBlockActions = [.sponsor: .skip]
        vm.updateSettings(settings)
        vm.sponsorSegments = segments
        return vm
    }

    @Test("an auto-skip populates recentAutoSkip with the skipped segment")
    func autoSkipPopulatesRecentAutoSkip() {
        let seg = SponsorSegment(start: 10, end: 30, category: .sponsor)
        let vm = makeVM(segments: [seg])

        vm.checkSponsorSkip(at: 15)

        #expect(vm.recentAutoSkip == seg)
        #expect(vm.activeSkipEnd == 30)
    }

    @Test("undoAutoSkip clears recentAutoSkip without touching activeSkipEnd")
    func undoClearsToastButKeepsSkipInProgressFlag() {
        let seg = SponsorSegment(start: 10, end: 30, category: .sponsor)
        let vm = makeVM(segments: [seg])
        vm.checkSponsorSkip(at: 15)
        #expect(vm.recentAutoSkip != nil)

        vm.undoAutoSkip()

        #expect(vm.recentAutoSkip == nil, "the undo toast must dismiss once tapped")
        #expect(
            vm.activeSkipEnd == 30,
            "undo must NOT clear activeSkipEnd — that's the flag isSkipInProgress reads to stop the engine re-triggering a skip the instant the undone seek lands back inside the segment"
        )
    }

    @Test("re-checking at the undone position does not re-trigger a skip")
    func recheckAfterUndoDoesNotReskip() {
        let seg = SponsorSegment(start: 10, end: 30, category: .sponsor)
        let vm = makeVM(segments: [seg])
        vm.checkSponsorSkip(at: 15)
        vm.undoAutoSkip()

        // Simulate the "tick" handler re-checking once playback resumes from the
        // undone position (back inside the segment, e.g. t=10).
        vm.checkSponsorSkip(at: 10)

        #expect(
            vm.activeSkipEnd == 30,
            "a fresh .skip decision would reset activeSkipEnd to the same value, so this alone doesn't prove no re-skip — the real proof is recentAutoSkip below"
        )
        // If checkSponsorSkip had re-triggered `.skip`, it would call
        // showUndoAutoSkipToast again and recentAutoSkip would be non-nil again.
        #expect(
            vm.recentAutoSkip == nil,
            "re-entering the segment right after undo must not immediately re-skip and re-show the undo toast — the user just asked to watch this part"
        )
    }

    @Test("Regression (#37): a tick from before the Undo seek landed does not bring the skip back")
    func staleTickAfterUndoDoesNotReskip() {
        let seg = SponsorSegment(start: 10, end: 30, category: .sponsor)
        let vm = makeVM(segments: [seg])
        vm.checkSponsorSkip(at: 10.1)
        vm.checkSponsorSkip(at: 30)
        vm.undoAutoSkip()

        for time in [30.2, 10.0, 10.25, 20.0] {
            vm.checkSponsorSkip(at: time)
            #expect(vm.recentAutoSkip == nil, "re-skipped at \(time)")
        }
    }

    @Test("An offer is announced once, even after a panel hid it (#41)")
    func offerIsAnnouncedOnce() {
        let vm = makeVM(segments: [SponsorSegment(start: 10, end: 30, category: .sponsor)])
        #expect(vm.takeSponsorOfferToAnnounce() == nil)
        vm.checkSponsorSkip(at: 15)
        vm.updateSponsorPrompt { $0.setCovered(true) }
        #expect(vm.takeSponsorOfferToAnnounce() == nil, "Nothing is announced behind a panel")
        vm.updateSponsorPrompt { $0.setCovered(false) }
        #expect(vm.takeSponsorOfferToAnnounce() != nil)
        vm.updateSponsorPrompt { $0.setCovered(true) }
        vm.updateSponsorPrompt { $0.setCovered(false) }
        #expect(vm.takeSponsorOfferToAnnounce() == nil)
    }

    @Test("reportIncorrectSegment returns false for a segment with no apiUUID")
    func reportIncorrectSegmentSkipsWithoutApiUUID() async {
        // No apiUUID (nil default) — e.g. a UI-test-injected synthetic segment that
        // doesn't exist on SponsorBlock's servers to vote on.
        let seg = SponsorSegment(start: 10, end: 30, category: .sponsor)
        let vm = makeVM(segments: [seg])

        let ok = await vm.reportIncorrectSegment(seg)

        #expect(!ok)
    }

    @Test("checkSponsorSkip does nothing when SponsorBlock is disabled")
    func disabledSponsorBlockDoesNotSetRecentAutoSkip() {
        let seg = SponsorSegment(start: 10, end: 30, category: .sponsor)
        let vm = TOSPlayerViewModel(videoId: "test_undo_skip_disabled", api: InnerTubeAPI())
        var settings = AppSettings()
        settings.sponsorBlockEnabled = false
        settings.sponsorBlockActions = [.sponsor: .skip]
        vm.updateSettings(settings)
        vm.sponsorSegments = [seg]

        vm.checkSponsorSkip(at: 15)

        #expect(vm.recentAutoSkip == nil)
    }
}
#endif
