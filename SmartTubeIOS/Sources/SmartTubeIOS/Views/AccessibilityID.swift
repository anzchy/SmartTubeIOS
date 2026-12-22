/// Accessibility identifiers the UI tests rely on. New identifiers go here; older raw strings move as their
/// screens are touched (WS3-T3.3).
enum AccessibilityID {
    enum TOSPlayer {
        static let moreSheetLock = "tosPlayer.moreSheet.lockRow"
        static let moreButton = "tosPlayer.moreButton"
        static let moreSheetSkip = "tosPlayer.moreSheet.skipRow"
        static let skipOffer = "tosPlayer.skipToast"
        static let undoOffer = "tosPlayer.undoAutoSkipToast"
        static let reportSegment = "tosPlayer.reportSegmentButton"
        static let reportFeedback = "tosPlayer.reportFeedback"
        static let touchLock = "tosPlayer.touchLockButton"
        static let touchUnlock = "tosPlayer.touchUnlockButton"
        static let showUnlock = "tosPlayer.showUnlockButton"
    }
}
