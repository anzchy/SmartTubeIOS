# iOS Simulator verification: #12, #13, #14 (spec #15) and player variant D

Branch `test/12-14-sim-verification`, from `origin/master` 264e004 (contains all the features below).
Scope: iPhone only (iPhone 17 simulator, iOS 26.2, Xcode 27.3, guest/signed-out). iPad was not run. No tvOS work.
Screenshots: `docs/screenshots/verification/` (36 PNGs, landscape ones upright, each under 600 KB).

## What was run

| Item | How | Result |
|---|---|---|
| Accessibility audits (#14) | `AccessibilityAuditUITests` (`SmartTubeApp/UITests/LibraryHistoryUITests.swift`, rules in `LibraryPlaylistsUITests.swift`; both are existing project files because UI-test files cannot be added without editing `project.pbxproj`), `performAccessibilityAudit(for: .all)` per screen at the default size and at AX-XXXL (`-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`). One test per screen and size, each asserting a ready state first | 21 tests (20 screen and size audits, 1 AX swipe check): 21 pass, 0 skipped in the final run |
| Tab-bar hit map (#12) | `TabBarHitMapUITests` (`SmartTubeApp/UITests/MiniPlayerUITests.swift`), **opt-in** (about 27 minutes): grid of taps over the tab buttons with and without the mini player, plus a vertical sweep per tab. Each probe starts from the tab farthest from the point and verifies the baseline | 3 tests, all pass in the final run with `TEST_RUNNER_RUN_TAB_HIT_MAP=1` (about 27 minutes), each recording the strict expected failure (Search/Library height); skipped without the variable |
| Player suites (#13) | AudioAndLandscapePlayerUITests, LandscapeAutoHideUITests, TOSPlayerIOSUITests, TOSPlayerSwipeNavigationUITests, PlayerDoubleTapUITests, PlayerLiveSwipeUITests (file `PlayerNavigationUITests.swift`), PlayerControlsUITests, PlayerAndMiniPlayerUITests | 49 passed, 10 skipped, 0 failed |
| Reduce Transparency | simulator preference + scratch capture (not committed), light and dark | working method found and verified, see below |
| Variant D screenshots | scratch capture (not committed): native and TOS, default and AX-XXXL, light and dark | 36 screenshots kept |

The reports' numbers come from the final run after the audit review fixes. Tests were run one `xcodebuild` at a time (two concurrent runs share the same simulator clone and corrupt each other; a first
hit-map and player run that overlapped was discarded and repeated).

After the last player change (clean-landscape video surface hidden from VoiceOver, scrub-bar VoiceOver guard) the final run repeated AudioAndLandscape plus LandscapeAutoHide (13 pass, 0 skipped; `testLandscapeControlsAutoHideWhilePlaying` now asserts the clean state through `player.revealControlsButton` and taps the window centre) and PlayerControls (1 pass, 2 skipped: caption cue, PiP; both environmental); the other player classes were not rerun. Earlier run, per class (passed / skipped): AudioAndLandscape 12/0, LandscapeAutoHide 1/0, TOSPlayerIOS 9/2, TOSPlayerSwipeNavigation 2/2,
PlayerDoubleTap 4/0, PlayerLiveSwipe 2/3, PlayerControls 1/2, PlayerAndMiniPlayer 18/1.

## Results per ticket and criterion

### #12 tab-bar hit area

| Criterion | Result |
|---|---|
| Reproduce on a real iPhone, iOS 26, glass on/off, Reduce Transparency, with and without mini player | **Blocked in simulator** (needs a device). Simulator synthetic taps measured instead, see hit map. |
| Configurator (`TabBarLiquidGlassConfigurator.swift`) or the system floating bar responsible? | **Pass (simulator evidence)**: with `updateUIView` temporarily returning immediately (not committed), the hit map and vertical extents were identical. The configurator is not the cause of what the simulator shows. Real-finger behaviour is still unknown. |
| Variant B (opaque bar, distinct mini-player boundary) | **Partly**: with Reduce Transparency the bar is solid and legible; the mini player is a flat bar 695 to 757 pt, the tab buttons start at 795 pt (bar frame 791), so there is no overlap and a 34 pt gap. The device comparison is blocked. |
| List content does not show through the bar, last rows scroll clear | **Not verified**: the default (glass) bar lets rows show through (Search recent/recommended list, audit contrast issues N2); scroll-to-end clearance was not tested. |
| Each tab's hit region at least 44 pt wide and high, no dead or wrong-tab zones | **Fail (simulator), see map**: Search and Library respond for about 40 pt (bottom row dead), below 44. Widths are fine, no wrong-tab zones. The "dead strip between Home and Search" of the first run **did not reproduce** (see below) |

Measured map (iPhone 17, 402 pt wide; tab bar frame y 791..874, button frames y 795..849; buttons are 98 pt wide at x 25, 109.7, 194.3, 279, so
neighbouring accessibility frames overlap by about 13 pt). Taps every 12 pt at three heights (15, 50, 85 percent of the button). Each probe
selects the tab farthest from the probed x first, verifies it is selected, taps the point and waits until the selection settles (a missing
selection fails the test). `Hom`/`Sea`/`Lib`/`Set` = Home, Search, Library, Settings; `!` = dead point (the baseline stayed selected).

```
x:     26   38   50   62   74   86   98   110  122  134  146  158  170  182  194  206  218  230  242  254  266  278  290  302  314  326  338  350  362  374
y=803: Hom  Hom  Hom  Hom  Hom  Hom  Hom  Hom  Hom  Sea  Sea  Sea  Sea  Sea  Sea  Sea  Lib  Lib  Lib  Lib  Lib  Lib  Lib  Set  Set  Set  Set  Set  Set  Set
y=822: Hom  Hom  Hom  Hom  Hom  Hom  Hom  Hom  Hom  Sea  Sea  Sea  Sea  Sea  Sea  Sea  Lib  Lib  Lib  Lib  Lib  Lib  Lib  Set  Set  Set  Set  Set  Set  Set
y=841: Hom  Hom  Hom  Hom  Hom  Hom  Hom  Hom  Set! Set! Set! Set! Set! Set! Set! Hom! Hom! Hom! Hom! Hom! Hom! Hom! Lib  Set  Set  Set  Set  Set  Set  Set
```

(The raw maps are attached to the test result as `hitmap-no-miniplayer` and `hitmap-miniplayer`; with and without the mini player they are identical.)

| Tab | Horizontal hit region (sampled, rows 1 and 2) | Vertical hit region (span between confirmed hits, sweep through the button centre in 4 pt steps, bottom edge refined to 1 pt) |
|---|---|---|
| Home | x 26..122 | at least 56 pt (y 795 to 851, the button's own frame) |
| Search | x 134..206 | 39 pt (y 795 to 834, edge refined to 1 pt) |
| Library | x 218..290 | 39 pt (y 795 to 834, edge refined to 1 pt) |
| Settings | x 302..374 | at least 56 pt (y 795 to 851) |

Findings: (1) The bottom of the Search and Library buttons (y about 835..851) is dead; Home and Settings respond there. So Search and Library are
about 40 pt tall, below the 44 pt target. This is the one `XCTExpectFailure(strict: true)` in `TabBarHitMapUITests`. Its measured bounds are also asserted outside the expected failure, per tab and per mini-player state: the vertical span of Search and Library must stay within 38 to 40 pt, and neither may respond inside its bottom row away from the button edges (the one responding sample, Library at x 290, y 840, is on the edge). Sizes use the span between confirmed hits, never padded by a sampling step. So the test fails when either tab improves or worsens (fixed: remove the exception). (2) The first run reported a 12 to 35 pt dead strip between Home and Search at
x 110..122. That came from probing from an adjacent tab: a valid hit on the neighbour looked like a dead tap. With a baseline far from the probe,
x 110 and 122 select Home and x 134 selects Search, so there is no dead strip. (3) Taps at x=206 select Search and at x=290 select Library, inside
those tabs' accessibility frames: not wrong-tab zones. Cause not found; the configurator is not responsible. Needs a real finger on a device before any
follow-up ticket is cut (synthetic taps were the original #12 observation too). The mini-player test also checks that the bar sits above the buttons, fails if Back does not show it, asserts it stays visible during every probe, and repeats the vertical sweep.

### #13 player variant D

| Criterion | Result |
|---|---|
| S18/S22 portrait: title/channel above video; symmetric seek; row 2 Return, CC, Landscape, More; rewind over CC, forward over Landscape | **Pass** native `testPortraitVariantDRowsExist`; TOS `testTOSPlayerPortraitRowsAreBelowTheVideo` |
| S23/S24 landscape: Return to list and Portrait top right; rail with signed seek, CC, lock under CC, More; tap toggles all together | **Pass** `testLandscapeVariantDShowsRail`, `testLandscapeTapTogglesCleanViewing`; TOS band tests (`...LandscapeBandDoesNotTouchTheVideo`, `...HidesInCleanViewing`) |
| About 3 s inactivity returns clean viewing, no persistent collapse button | **Pass** `LandscapeAutoHideUITests.testLandscapeControlsAutoHideWhilePlaying` |
| S25 More opens settings, usable with auto-hide | **Pass** native menu; TOS `testTOSPlayerMoreOpensASheet` (portrait sheet below the embed, landscape cover) |
| S26 touch lock: only a centred open lock; taps, double taps, scrubs change nothing; unlock restores; state preserved | **Pass** native `testLandscapeTouchLockOnlyUnlockResponds`, `testTouchLockSurvivesRotationToPortrait`. TOS has no lock by design: `testTOSPlayerHasNoTouchLock` passes |
| Position and play state preserved across rotation | **Unverified**: the native tests (`testOrientationButtonRotatesAndReturns`, lock survives rotation) check geometry, controls, foreground state and lock persistence, never the playhead or play state before and after. TOS `testTOSPlayerRotationKeepsPlayerAlive` is **skipped** (the playhead never advanced in the simulator). Covered by device checklist item 4 |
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
| Dynamic Type to the largest accessibility size: one-column cards, chips not truncated, Library segment readable | **Unverified for browse screens**: the AX-XXXL audits have no untriaged issue, but no test asserts column count, chip truncation or the Library segment, and they were not inspected visually. **Fail for the native player** (D1, D2, D3). The native portrait AX layout does scroll: `testNativePlayerPortraitAXSwipeReachesQuickAccess` swipes up and the quick-access row (initially at y 805..875 on an 874 pt screen) moves 52 pt up and stays hittable, so the lower controls are reachable, just not visible at first |
| Reduce Transparency | **Pass**, see below. Increase Contrast was **not run** |
| VoiceOver order and labels for card, channel, `...`, filter, tab bar | **Blocked in simulator** (needs VoiceOver); element descriptions audited |
| Player D under VoiceOver (hidden controls leave focus, unlock the only action when locked) | **Blocked in simulator**; XCUI shows the unlock is the only reachable button when locked (`testLandscapeTouchLockOnlyUnlockResponds`) |
| Light and dark, simulator plus one real device | Simulator done; **device blocked** |
| Acceptance: no text contrast item below 4.5:1 | **Not met**: known contrast defects remain (D5 Channel Follow, D7 feed-card text, D8 player controls over video), plus the filtered system cases below. The audit is heuristic: confirm with a contrast tool on device |
| Acceptance: every control at least 44 x 44 pt | **Observed, not asserted**: the audit reports no `hitRegion` issue on the native screens at either size (the only ones are inside the YouTube embed, rule N1); no test measures every control. Search/Library tab hit regions are about 40 pt tall in the synthetic hit map (#12) |

## Audit issue triage

The audit fails on any issue that matches no rule of `AuditRules.table` (`SmartTubeApp/UITests/LibraryPlaylistsUITests.swift`). A rule matches only
when screen, text size, audit type, element and (where set) the symptom text all match; there is no per-type or per-screen blanket ignore. Elements are
matched by accessibility identifier, or by exact label where the element has none; disabled-control contrast rules also require `isEnabled == false`.
Issues with no located element must pin screen, size, type, symptom text and the measured count per audit (one more fails).

**The audit is not deterministic.** The same issue is sometimes reported with its element and sometimes without (Settings headers, the CC label), and
contrast on controls drawn over the playing video depends on the frame. Rules therefore cover both attributions, and each full run can surface a
variant not seen before; it then fails and is triaged here, never ignored. Unattributed issues without a verified cause are listed as known defects (D9 to D13), not as non-defects. The rule table was tuned to the issues observed over several full runs.

Fixed (commits `a753a76` and the follow-up): `player.progressBar` (seek bar) and `player.videoSurface` had no description. The seek bar is one element
labelled Seek with the position as its value ("1:23 of 3:33") and, on the iPhone variant D only, VoiceOver increment/decrement actions that seek by
the configured seek step (clamped to the video). With an unknown, zero or non-finite duration the bar exposes no value (no "0:00 of 0:00") and no adjustable action, and the step never moves the position. The iPad legacy overlay is unchanged. The inert video frame is hidden from VoiceOver in landscape
clean viewing, where the full-screen "Show controls" button covers it.

Non-defects (system or third-party content, or false positives verified against the AX-XXXL run of the same screen):

| Rule | Screen, size, type | Element | Why it is not ours to fix |
|---|---|---|---|
| N1 | `tos-portrait`, any size, any type | descendants of the YouTube embed web view only (hit area of its 12 pt controls, its labels). The wrapper element is not exempt | Third-party embed DOM; the rule checks the element against `app.webViews` descendants |
| N2 | contrast, `home`, `search-empty`, `search-results`, `library`, `channel`, `settings-root`, `settings-layout`, any size | an identified element (identifier or label) whose frame intersects the tab bar and whose centre lies at or below the bar's top edge (mostly occluded), never a tab button | Rows scrolled under the Liquid Glass bar: the audit samples the glass. Visible text that merely touches the bar is not exempt (see D7d, D11, D14, D15). Shares its per-audit budget with U9 |
| N3 | contrast "nearly passed", `settings-root`, default | labels Account, Appearance, Feed (at most 3 per audit, shared with U8) | System section header colour in the grouped form |
| N4a-e | Dynamic Type, default size only | `library`: `emptyState.refresh`, `emptyState.findChannels`, two empty-state labels; `settings-root`: label Playback; `channel`: `video.card.channelName`; `native-portrait`: `player.currentTimeLabel`, `player.durationLabel` | Text-style fonts flagged at the default size; the AX-XXXL run of those screens does not report them |
| N5 | clipped text, `search-empty`, `search-results`, any size | `search.bar` | The audit flags every UITextField; it grows to 64 pt at AX-XXXL |
| N6 | contrast, `home`, default | label History, only when it extends past the window edge | Chip under the trailing fade mask |
| N8 | Dynamic Type and clipped text, `native-landscape`, AX only | `player.titleLabel`, `player.channelName` | Capped at xxxLarge and one line by design (`OptionalTextSizeCap`, #13) |
| N9 | contrast, native portrait and landscape, any size | `player.channelName`, only while disabled | The deep-linked video has no channel id, so the button is disabled (inactive component, WCAG 1.4.3). Not confirmed on a video with a channel id |
| N10a | contrast, native portrait and landscape | label Auto (quality chip), only while disabled | Dimmed while no formats are loaded (inactive component) |
| N10b | contrast, `tos-portrait`, default | label CC, only while disabled | Dimmed without caption tracks (inactive component). The native Captions button was not flagged in any run |
| U1, U3, U4, U8, U9, U10 | contrast, see list below | none located | Status bar, glass chrome, unlabeled layers: nothing to fix by element; counts are exact. U8 and U9 share one budget with N3 and N2, so an element-attributed and an unattributed report of the same row cannot add up to twice the count. U2, U5, U6, U7 and U11 were removed (no verified cause; see D9, D10, D3u, D12, D13) |

Unlocated non-defects (screen, size, type, symptom, maximum per audit): U1 home any contrast "Contrast failed" 1; U3 search-empty default contrast 2;
U4 search-results default contrast 1; U8 settings-root default contrast "nearly passed" 3 (the three headers, shared with N3); U9 settings-root default
contrast failed 3 (the rows under the tab bar, shared with N2); U10 settings-root AX contrast failed 1. Unlocated defects D1u, D3u, D9, D10, D12, D13 are
listed below. Screenshots were reviewed for these by eye, not exhaustively.

Known defects (listed, not fixed; each is a rule, remove the rule when fixed):

| ID | Defect | Rule: screen, size, type, element |
|---|---|---|
| D1 | Native player at AX-XXXL (portrait): title still clipped; the quick-access chips (speed, quality, sleep) truncate and run off the bottom. The layout does scroll (one swipe moves the row 52 pt) but starts below the fold | `native-portrait` AX clipped text, `player.titleLabel`; D1u: up to 5 clipped-text issues without element |
| D2 | Native player at AX-XXXL (landscape): the rail overflows and the Return to list pill is clipped (`native-landscape-controls-ax-*.png`). The audit did not flag these in the recorded runs, so no rule exists; seen in the screenshot only | none |
| D3 | Default size: title (portrait and landscape), channel name (landscape) and the Normal (speed), Auto (quality) and Off (Sleep Timer) pills are fixed single-line frames flagged "may be clipped at larger sizes" | D3a `player.titleLabel` clipped, D3b labels Normal/Auto/Off (Dynamic Type, clipped), D3c landscape title and channel (Dynamic Type, clipped); D3u: 1 "Text clipped" issue without element on `native-portrait`; all default size |
| D4 | `tosPlayer.stateLabel`: an invisible (clear) text readable by VoiceOver ("unstarted", "playing"), a test hook that leaks into the accessibility tree | `tos-portrait` any size, Dynamic Type, `tosPlayer.stateLabel` |
| D5 | Channel Follow button contrast "nearly passed" | `channel` default, contrast, label Follow |
| D6 | Search and Library tab hit regions about 40 pt tall | #12, `TabBarHitMapUITests` (not an audit rule) |
| D7 | Feed-card text: secondary metadata (views, age) contrast on Home (default); card contrast and Dynamic Type/clipped on Channel; Home card at AX-XXXL | D7a `channel` contrast (any size) and D7b `channel` default Dynamic Type and clipped on a feed card (structural match), D7c `home` default contrast `video.card.metadata`, D7d `home` AX contrast on a feed card (max 2, measured 1) |
| D8 | Native landscape controls drawn over the playing video: contrast of the time labels, the Portrait button and the Sleep Timer pill (label Off; not the CC button, whose icon-only label is Captions) depends on the video frame (intermittent, not reported in every run) | D8a `player.durationLabel`/`player.currentTimeLabel`, D8b labels Portrait/Off; `native-landscape` any size, contrast |
| D9 | Channel: 1 "Potentially inaccessible text" element-detection issue with no element (cause not identified) | `channel` any size, element detection, max 1 |
| D10 | 1 "Contrast failed" issue with no element at AX-XXXL (cause not identified; intermittent) | `search-empty`, `library`, `native-portrait`, AX, contrast, max 1 |
| D11 | Settings row SponsorBlock (last visible row) flagged for contrast; its centre is above the tab bar, so it is not occluded | `settings-root` default, contrast, label SponsorBlock, max 1 |
| D12, D13 | TOS player default size: 1 unattributed "Contrast failed" and 1 "Text clipped" issue (the dimmed CC label was not verified as the source, so the former U11 and U6 are no longer exempt) | `tos-portrait` default, D12 contrast max 1, D13 clipped text max 1 |
| D14 | Settings row Accent Color at AX-XXXL flagged for contrast; centre above the tab bar top | `settings-root` AX, contrast, label Accent Color, max 1 |
| D15 | Search suggestion "workout" (last visible row) just above the tab bar flagged for contrast (intermittent) | `search-empty` default, contrast, label workout, max 1 |

Not fixed because they are larger than a small, clearly local change (D1 to D3 need a layout decision for the player at accessibility sizes; D5, D7, D8 a
design-token or scrim decision).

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

With `just` (the repository's entry point; it hardcodes 3 workers, override with `just workers=1 ...`):

- Build once: `just build-for-testing`.
- Audits: `just workers=1 test-ui-only SmartTubeUITests/AccessibilityAuditUITests`. The issue list of each audit is attached to the result as
  `audit-issues` (export with `xcrun xcresulttool export attachments`).
- Tab-bar hit map (opt-in, about 20 minutes): `TEST_RUNNER_RUN_TAB_HIT_MAP=1 just workers=1 test-ui-only SmartTubeUITests/TabBarHitMapUITests`.
  Without the variable the class skips.

`just` is not installed on the machine used for this report, so the same `xcodebuild` calls the recipes wrap were run directly through scratch scripts:
`xcodebuild build-for-testing -workspace SmartTube.xcworkspace -scheme SmartTube -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath <dd> -xcconfig SmartTubeApp/Config/DevLoop.xcconfig CODE_SIGNING_ALLOWED=NO`
and `xcodebuild test-without-building ... -parallel-testing-enabled YES -maximum-parallel-testing-workers 1 -only-testing:<id>` (with
`TEST_RUNNER_RUN_TAB_HIT_MAP=1` in the environment for the hit map).

- Player suites: the class names listed under "What was run". Run one `xcodebuild` at a time (two concurrent runs share the simulator clone and corrupt each other).
- Screenshots: `docs/screenshots/verification/native-portrait-std-{light,dark}.png` were recaptured with `xcrun simctl ui <udid> appearance light|dark` set
  before each launch (`--uitesting --uitesting-reset-settings --uitesting-sign-out --uitesting-disable-tos-player-on-ios --uitesting-deeplink-video=dQw4w9WgXcQ --uitesting-show-controls`,
  `xcrun simctl io <udid> screenshot`). The earlier pair were byte-identical (the appearance had not been switched). The recaptured pair differ only in the
  video frame: the native player chrome is dark in both appearances, so there is no independent light-mode player evidence.
