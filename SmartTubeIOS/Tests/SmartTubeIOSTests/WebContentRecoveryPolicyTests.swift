import Foundation
import Testing

@testable import SmartTubeIOSCore

/// The embed player reloads once after its WebContent process dies, then gives up for 30 s (#13).
@Suite("Web content recovery policy")
struct WebContentRecoveryPolicyTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    /// A crash of `videoId` `seconds` after `start`.
    private func crash(_ policy: inout WebContentRecoveryPolicy, _ videoId: String, at seconds: TimeInterval) -> Bool {
        policy.shouldReload(videoId: videoId, now: start.addingTimeInterval(seconds))
    }

    @Test("The first crash of a video reloads")
    func firstCrashReloads() {
        var policy = WebContentRecoveryPolicy()
        let reloads = crash(&policy, "a", at: 0)
        #expect(reloads)
    }

    @Test("A second crash inside the window does not reload")
    func secondCrashInsideWindowIsRefused() {
        var policy = WebContentRecoveryPolicy()
        _ = crash(&policy, "a", at: 0)
        let at10 = crash(&policy, "a", at: 10)
        let at29 = crash(&policy, "a", at: 29.9)
        #expect(!at10)
        #expect(!at29)
    }

    @Test("A refused crash does not extend the window")
    func refusalKeepsWindow() {
        var policy = WebContentRecoveryPolicy()
        _ = crash(&policy, "a", at: 0)
        _ = crash(&policy, "a", at: 20)
        let at30 = crash(&policy, "a", at: 30)
        #expect(at30)
    }

    @Test("After the window a crash reloads again")
    func crashAfterWindowReloads() {
        var policy = WebContentRecoveryPolicy()
        _ = crash(&policy, "a", at: 0)
        let at31 = crash(&policy, "a", at: 31)
        #expect(at31)
    }

    @Test("The limit is per video")
    func perVideo() {
        var policy = WebContentRecoveryPolicy()
        _ = crash(&policy, "a", at: 0)
        let other = crash(&policy, "b", at: 1)
        #expect(other)
    }
}
