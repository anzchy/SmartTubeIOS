# iOS Simulator verification: #12, #13, #14 (spec #15) and player variant D

Branch `test/12-14-sim-verification`, from `origin/master` 264e004 (contains all the features below).
Scope: iPhone only (iPhone 17 simulator, iOS 26.2, Xcode 27.3, guest/signed-out). iPad was not run. No tvOS work.
Screenshots: `docs/screenshots/verification/` (36 PNGs, landscape ones upright, each under 600 KB).

## What was run

| Item | How | Result |
|---|---|---|
| Accessibility audits (#14) | `AccessibilityAuditUITests` (in `SmartTubeApp/UITests/SettingsUITests.swift`), `performAccessibilityAudit(for: .all)` per screen at the default size and at AX-XXXL (`-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`) | 8 tests, 20 audits (10 screens x 2 sizes), 8 pass, 0 skipped |
| Tab-bar hit map (#12) | `TabBarHitMapUITests`: grid of taps over the tab buttons, with and without the mini player, plus a vertical sweep per tab | 3 tests; pass with documented non-strict expected failures (see below) |
| Player suites (#13) | AudioAndLandscapePlayerUITests, LandscapeAutoHideUITests, TOSPlayerIOSUITests, TOSPlayerSwipeNavigationUITests, PlayerDoubleTapUITests, PlayerLiveSwipeUITests (file `PlayerNavigationUITests.swift`), PlayerControlsUITests, PlayerAndMiniPlayerUITests | 49 passed, 10 skipped, 0 failed |
| Reduce Transparency | simulator preference + scratch capture (not committed), light and dark | working method found and verified, see below |
| Variant D screenshots | scratch capture (not committed): native and TOS, default and AX-XXXL, light and dark | 36 screenshots kept |

Tests were run one `xcodebuild` at a time (two concurrent runs share the same simulator clone and corrupt each other; a first
hit-map and player run that overlapped was discarded and repeated).

Player suites per class (passed / skipped): AudioAndLandscape 12/0, LandscapeAutoHide 1/0, TOSPlayerIOS 9/2, TOSPlayerSwipeNavigation 2/2,
PlayerDoubleTap 4/0, PlayerLiveSwipe 2/3, PlayerControls 1/2, PlayerAndMiniPlayer 18/1.

## Results per ticket and criterion

### #12 tab-bar hit area

| Criterion | Result |
|---|---|
| Reproduce on a real iPhone, iOS 26, glass on/off, Reduce Transparency, with and without mini player | **Blocked in simulator** (needs a device). Simulator synthetic taps measured instead, see hit map. |
| Configurator (`TabBarLiquidGlassConfigurator.swift`) or the system floating bar responsible? | **Pass (simulator evidence)**: with `updateUIView` temporarily returning immediately (not committed), the hit map and vertical extents were identical. The configurator is not the cause of what the simulator shows. Real-finger behaviour is still unknown. |
| Variant B (opaque bar, distinct mini-player boundary) | **Partly**: with Reduce Transparency the bar is solid and legible; the mini player is a flat bar 695 to 757 pt, the tab buttons start at 795 pt (bar frame 791), so there is no overlap and a 34 pt gap. The device comparison is blocked. |
| List content does not show through the bar, last rows scroll clear | **Not verified**: the default (glass) bar lets rows show through (Search recent/recommended list, audit contrast issues N2); scroll-to-end clearance was not tested. |
| Each tab's hit region at least 44 pt wide and high, no dead or wrong-tab zones | **Fail (simulator), see map**: Search and Library are about 40 pt tall (below 44), there is a dead strip between Home and Search. No wrong-tab zones. |

Measured map (iPhone 17, 402 pt wide; tab bar frame y 791..874, button frames y 795..849; buttons are 98 pt wide at x 25, 109.7, 194.3, 279, so
neighbouring accessibility frames overlap by about 13 pt). Taps every 12 pt at three heights (15, 50, 85 percent of the button), each starting
from a different tab so a dead point cannot look like a hit. `Ho`/`Se`/`Li`/`Se` = Home, Search, Library, Settings; `!` = differs from the nearest
button centre. `Se` at x>=302 is Settings, the first `Se` run is Search.

```
x:     26 38 50 62 74 86 98 110 122 134 146 158 170 182 194 206 218 230 242 254 266 278 290 302 314 326 338 350 362 374
y=803: Ho Ho Ho Ho Ho Ho Ho Se! Ho! Se  Se  Se  Se  Se  Se  Se! Li  Li  Li  Li  Li  Li  Li! Se  Se  Se  Se  Se  Se  Se
y=822: Ho Ho Ho Ho Ho Ho Ho Se! Ho! Se  Se  Se  Se  Se  Se  Se! Li  Li  Li  Li  Li  Li  Li! Se  Se  Se  Se  Se  Se  Se
y=841: Ho Ho Ho Ho Ho Ho Ho Se! Ho! Ho! Ho! Ho! Ho! Ho! Ho! Ho! Ho! Ho! Ho! Ho! Ho! Ho! Li! Se  Se  Se  Se  Se  Se  Se
```

Reading it (the same map with and without the mini player, and with the configurator disabled):

| Tab | Horizontal hit region (sampled) | Vertical hit region (sweep through the button centre, 4 pt steps) |
|---|---|---|
| Home | x 26..98 (to about 110) | y 795..851, about 56 pt |
| Search | x 134..206 (to about 212) | y 795..831, about 40 pt |
| Library | x 218..290 (to about 296) | y 795..831, about 40 pt |
| Settings | x 302..374 (to about 380) | y 795..851, about 56 pt |

Findings: (1) at x 110..122, every row, taps leave the previous tab selected: a dead strip of 12 to 35 pt between Home and Search (the
sample at x=110 starts from Search and the one at x=122 from Home, so at least one is a dead point; Search is first hit at x=134).
(2) The bottom 8 to 20 pt of the Search and Library buttons (y 835..851) is dead; Home and Settings respond there. So Search and Library
are about 40 pt tall, below the 44 pt target. (3) Taps at x=206 select Search and at x=290 select Library, inside those tabs' accessibility
frames: not wrong-tab zones. Mini-player tests only add the geometry above. These are encoded as non-strict `XCTExpectFailure`s
(`TabBarHitMapUITests`), so they pass today and start passing silently when fixed. Cause not found; not caused by the configurator.
Needs a real finger on a device before any follow-up ticket is cut (synthetic taps were the original #12 observation too).

### #13 player variant D

| Criterion | Result |
|---|---|
| S18/S22 portrait: title/channel above video; symmetric seek; row 2 Return, CC, Landscape, More; rewind over CC, forward over Landscape | **Pass** native `testPortraitVariantDRowsExist`; TOS `testTOSPlayerPortraitRowsAreBelowTheVideo` |
| S23/S24 landscape: Return to list and Portrait top right; rail with signed seek, CC, lock under CC, More; tap toggles all together | **Pass** `testLandscapeVariantDShowsRail`, `testLandscapeTapTogglesCleanViewing`; TOS band tests (`...LandscapeBandDoesNotTouchTheVideo`, `...HidesInCleanViewing`) |
| About 3 s inactivity returns clean viewing, no persistent collapse button | **Pass** `LandscapeAutoHideUITests.testLandscapeControlsAutoHideWhilePlaying` |
| S25 More opens settings, usable with auto-hide | **Pass** native menu; TOS `testTOSPlayerMoreOpensASheet` (portrait sheet below the embed, landscape cover) |
| S26 touch lock: only a centred open lock; taps, double taps, scrubs change nothing; unlock restores; state preserved | **Pass** native `testLandscapeTouchLockOnlyUnlockResponds`, `testTouchLockSurvivesRotationToPortrait`. TOS has no lock by design: `testTOSPlayerHasNoTouchLock` passes |
| Position and play state preserved across rotation | **Pass** native (`testOrientationButtonRotatesAndReturns`, lock survives rotation). **Skipped** TOS `testTOSPlayerRotationKeepsPlayerAlive`: the playhead never advanced in the simulator |
| Double tap seek, swipe navigation | **Pass** PlayerDoubleTapUITests 4/4. Swipe navigation: 2 TOS tests skipped (no feed cards for a guest), 3 live-swipe skipped (related videos or timing) |
| VoiceOver focus when controls hidden or locked | **Blocked in simulator** (VoiceOver cannot run). Audit-level checks only: seek bar and video surface had no description (fixed, `a753a76`) |
| TOS: supported iframe visibility, centred unlock, suppression of embedded controls | **Blocked in simulator**: YouTube's own controls and timer events differ per load (`...IframeTimerEventNeverMovesTheBand` skipped: the embed's hide timer never reported) |
| Safe areas, small viewports | iPhone 17 only; SE/mini are on the device checklist |

Skipped player tests (10, all environmental): PlayerControls `testCaptionCuePositionedAboveScrubBar` (no caption cue), `testPiPButtonStartsPiP`
(simulator has no PiP); TOSPlayerSwipeNavigation x2 (no feed cards, signed-out simulator); PlayerLiveSwipe x3 (related videos or swipe timing, network);
TOSPlayerIOS `...IframeTimerEventNeverMovesTheBand` and `...RotationKeepsPlayerAlive` (embed behaviour in the simulator);
PlayerAndMiniPlayer `testNextVideoButtonLoadsNewVideo` (related videos not loaded).

### #14 accessibility and large text

| Criterion | Result |
|---|---|
| Dynamic Type to the largest accessibility size: one-column cards, chips not truncated, Library segment readable | **Pass for browse screens by audit** (AX-XXXL run has no untriaged issue; one-column cards, chip rows and the Library segment were not re-inspected visually in this pass); **Fail for the native player**, see defects D1 and D2 |
| Reduce Transparency | **Pass**, see below. Increase Contrast was **not run** |
| VoiceOver order and labels for card, channel, `...`, filter, tab bar | **Blocked in simulator** (needs VoiceOver); element descriptions audited |
| Player D under VoiceOver (hidden controls leave focus, unlock the only action when locked) | **Blocked in simulator**; XCUI shows the unlock is the only reachable button when locked (`testLandscapeTouchLockOnlyUnlockResponds`) |
| Light and dark, simulator plus one real device | Simulator done; **device blocked** |
| Acceptance: no text contrast item below 4.5:1 | **Not fully met**: the audit still reports 2 low-contrast elements (Channel Follow "nearly passed"; AX Auto chip while disabled), plus filtered system cases below. The audit is heuristic: confirm with a contrast tool on device |
| Acceptance: every control at least 44 x 44 pt | **Pass by audit**: no `hitRegion` issue on any audited screen at either size. Exception: Search/Library tab hit regions are about 40 pt tall in the synthetic hit map (#12) |

## Audit issue triage

60 issues were recorded across the 20 audits: 52 filtered as non-defects, 8 known defects (unfixed), 0 untriaged. The test fails on any
issue that matches no rule (`AccessibilityAuditUITests.classify`). Real defects found first were fixed (below).

Fixed (commit `a753a76`): `player.progressBar` (seek bar) and `player.videoSurface` had no description (`PlayerView+ScrubAndQuickAccess.swift:183`,
`PlayerView+VariantD.swift:136`): the seek bar is now one element labelled Seek with the position as its value.

Filter rules (non-defects: system or third-party, or heuristic false positives). Each is narrow and justified in code:

| Rule | Issues | Why it is not ours to fix |
|---|---|---|
| N1 web view and its descendants | none hit this run | YouTube embed DOM |
| N2 contrast on content intersecting the tab bar | Search list rows ("workout", "movie trailer") scrolled under the glass | The audit samples the Liquid Glass bar over scrolled rows |
| N3 contrast or clipped text with no element | many (Home, Library, Search, Settings, TOS, player) | Reported without an element (status bar, glass chrome): nothing to locate or fix; screenshots spot-checked, not exhaustively |
| N3b Settings section headers, contrast | Account, Appearance, Feed | System grouped-form header colour |
| N4 Dynamic Type "partially unsupported" at the default size | all default-size ones | False positives for text-style fonts; the AX-XXXL run of the same screen is unfiltered and clean |
| N5 `search.bar` text clipped | Search, both states and sizes | The audit flags every `UITextField`; it grows to 64 pt at AX-XXXL |
| N6 contrast on a chip beyond the screen edge | Home "History" chip under the trailing fade | Fade mask over a partly off-screen chip |
| N7 `emptyState.findChannels` contrast | Library at AX | White on near-black pill by design token; audit misreads the pill |
| N8 landscape title and channel name at AX | Dynamic Type and clipped | Deliberately capped at xxxLarge and one line (`OptionalTextSizeCap`, #13) |
| N9 `player.channelName` contrast | player portrait and landscape | Plain button disabled (dimmed) for the deep-linked video, which has no channel id in the harness; not confirmed on a video with a channel id |
| N10 "Auto" and "CC" contrast in the players | players | Inactive (disabled) controls are exempt from contrast (WCAG 1.4.3) |

Known defects (listed, not fixed, rules K1 to K4 in the test; remove a rule when its defect is fixed):

| ID | Defect | Where |
|---|---|---|
| D1 | Native player at AX-XXXL (portrait): the quick-access chips (speed, quality, sleep) truncate their labels to an ellipsis and run off the bottom of the screen; the screen does not scroll. Seen in `native-portrait-ax-*.png` | quick-access row, `PlayerView+ScrubAndQuickAccess.swift:197` (`PlayerQuickAccessRow`) and the portrait layout in `PlayerView+VariantD.swift` |
| D2 | Native player at AX-XXXL (landscape): the rail and the top buttons overflow and the Return to list pill is clipped (`native-landscape-controls-ax-*.png`) | `PlayerView+VariantD.swift` landscape layout |
| D3 | Default size: title and the speed/quality/sleep chips flagged "may be clipped at larger sizes" (fixed single-line frames) | same |
| D4 | `tosPlayer.stateLabel`: an invisible (clear) text readable by VoiceOver ("unstarted", "paused"), a test hook that leaks into the accessibility tree | `TOSPlayerView.swift:391-401` |
| D5 | Channel "Follow" button contrast "nearly passed" | `ChannelView.swift:317-325` |
| D6 | Search and Library tab hit regions about 40 pt tall, dead strip between Home and Search | see #12 (system TabView; not the configurator) |

Not fixed because they are larger than a small, clearly local change (D1 to D3 need a layout decision for the player at accessibility sizes; D5 a
design-token decision).

## Reduce Transparency

Method that works (verified): on the simulator, with the device booted,
`xcrun simctl spawn <udid> defaults write com.apple.Accessibility EnhancedBackgroundContrastEnabled -bool true`, then
`xcrun simctl shutdown <udid>` and `xcrun simctl boot <udid>`, then run the tests serially on that device (parallel clones do not inherit it).
Verified from the UI-test process: `UIAccessibility.isReduceTransparencyEnabled == true` (attached as `rt-flag-*`), and visually (the tab bar capsule is
a solid grey/white). Reset with `-bool false` and a reboot. Light/dark came from `xcrun simctl ui <udid> appearance light|dark`
(the `-AppleInterfaceStyle` launch argument did not switch the app, so earlier "dark" captures made that way were discarded).

Findings (screens `rt-*-light.png` and `rt-*-dark.png`, both appearances):

| Surface | Result |
|---|---|
| Tab bar | Solid capsule, icons and labels legible in light and dark; the selected pill is clear. Rows scrolling under it are cut off at its edge instead of showing through (the glass case) |
| Mini player | Flat opaque bar above the tab bar, no overlap, controls legible |
| Video actions sheet | Opaque sheet, legible; the dimmed feed behind it stays readable |
| Player More menu | Opaque dark list, legible |
| Search (dark), Settings (light) | Viewed: no translucency issues. Library and the other appearance were captured but not individually inspected |
| Home chip bar and sign-in banner | Legible; the trailing chip fade is unchanged |

## Variant D screenshots

`docs/screenshots/verification/` (36 PNGs). Names are `<engine>-<state>-<size>-<scheme>.png` with engine `native` or `tos`, size `std` (default) or `ax`
(AX-XXXL), scheme `light` or `dark`.

- Native: portrait, landscape controls, landscape clean, landscape locked, portrait locked at default size in light and dark; portrait and landscape controls at AX in light and dark.
- TOS: portrait, landscape controls, landscape clean, More sheet portrait and landscape at default size in light; portrait, landscape controls and More portrait in dark; portrait and landscape controls at AX in light; portrait at AX in dark.
- `rt-*`: the Reduce Transparency journey (Home, video actions sheet, mini player, Library or Search, Settings, plus the player More menu in dark).

The capture class is a scratch test and is not committed; the state-by-state assertions live in the committed player suites.

## Known environmental skips

- Signed-out simulator: Home feed cards load (Recommended), but tests that expect subscriptions or signed-in state skip.
- Simulator cannot run PiP, decode VP9/AV1, or start the YouTube embed playhead reliably (TOS rotation and iframe timer tests skip).
- Network-dependent related videos and swipe timing (5 tests skip).
- VoiceOver, real touch, haptics and the Taptic feel are not available.
- iPad was not run.

## Device checklist (real iPhone only)

Run on an iPhone 17 or similar (iOS 26) and also on a small phone (SE or mini). Install a build from this branch.

1. **Tab bar finger feel (#12).** Tap each tab with a thumb at the centre, at the bottom edge of the capsule (lower 15 pt) and at the seams
   between Home and Search. Expected: every tap selects the tab under the finger; Search and Library respond at the bottom edge; no dead strip
   between Home and Search. Repeat with Settings > Layout > Disable Liquid Glass on and off, with Reduce Transparency, and with the mini
   player showing. Record real-touch behaviour in #12. If the simulator dead zones do not reproduce, close them as simulator-only.
2. **Player rail finger feel (#13).** In landscape, tap CC, the lock, More and the seek buttons with a thumb: no mis-taps between CC, lock
   and More; More does not hit the scrubber. Expected: each tap activates only its own control.
3. **VoiceOver gestures and focus order, per D state.** With VoiceOver on, for each state swipe through the focus order:
   native portrait (title, channel, video, seek bar, transport, Back, CC, Landscape, More); landscape controls; clean viewing (controls hidden
   and out of focus; a two-finger tap or a tap reveals them); touch locked (only Unlock controls is focusable; double-tap it, controls return);
   portrait locked. The seek bar should read "Seek, 1:23 of 3:33". TOS portrait and the More sheet. Expected: nothing unlabeled, no hidden
   control focusable, no "unstarted" or "paused" read from the invisible TOS state label (D4).
4. **Real TOS playback.** Play a video in the TOS player: rotate portrait to landscape and back mid-playback: the same player instance
   continues, position and play/pause are kept, the embed resizes without a black frame. Open More in landscape (full-screen cover) and
   Done: playback is unaffected, the band returns.
5. **WebContent crash recovery.** While the TOS player is playing, force a WebContent process termination (Safari Develop menu > the device >
   the web view, or a memory-pressure sequence), expected: the player reloads or shows its error state; the app does not freeze; Back still works.
6. **Small versus standard iPhone.** On an SE or mini, check every D state in portrait and landscape: all controls inside the safe area, the
   More sheet and the rail not overlapping the scrubber, the portrait rows not wrapping. Expected: no clipped or overlapping controls.
7. **Dynamic Type on device.** Settings > Display & Brightness > Text Size and Accessibility > Larger Text > AX-XXXL: open Home, Search,
   Library, Settings and both players. Expected: browse screens one column and scrollable; the native player shows the known D1/D2 overflow
   until fixed (note whether it is reachable); TOS rows still reachable.
8. **Landscape always play.** With the setting "Landscape always play" (if present in this build) or by rotating the phone while a video plays:
   playback continues and the landscape layout appears without restarting the video; rotating back restores portrait. Expected: no restart,
   no stuck lock.
9. **Reduce Transparency and Increase Contrast.** Turn both on in Accessibility > Display & Text Size, then walk Home, the video actions sheet,
   the mini player and Settings in light and dark. Expected: bars and sheets are opaque and legible, text contrast at least 4.5:1.
10. **Contrast on device.** Measure the Channel Follow button and the disabled CC and Auto chips with Accessibility Inspector: the Follow label
    must reach 4.5:1 (D5).

## Reproducing

- `xcodebuild build-for-testing` then `xcodebuild test-without-building -only-testing:SmartTubeUITests/AccessibilityAuditUITests` (and `TabBarHitMapUITests`);
  run one `xcodebuild` at a time. The hit-map tests take about 7 minutes each.
- Player suites: the eight class names listed under "What was run".
