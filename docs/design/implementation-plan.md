# UI polish: implementation plan

Source material: [Codex + Agy review](research/ui-review/README.md) · [design style](smarttube-ios-design-style.md) · [official YouTube reference](research/youtube-ios-reference.md) · [B-direction journey prototype](https://github.com/anzchy/SmartTubeIOS/blob/3e72cc5c48acfff655bc5364b216b33de3529f36/docs/design/prototypes/journey-b.html) (retired; pinned copy).

**Issues (created 2026-12-19 on `anzchy/SmartTubeIOS`):** epic #15; children in order: #2 design-system foundation · #3 Settings nav bar + confirmations · #4 video card · #5 thumbnail states · #6 Home · #7 Search · #8 overflow sheet · #9 empty state / Library / RSS / sign-in · #10 PIN keypad · #11 Settings restructure · #12 tab-bar spike · #13 watch-page and landscape-player spike · #14 accessibility pass. The `#A1…#A13` markers in the text below are placeholders for these numbers (A1 = #2 … A13 = #14).

This file is the **source text for the GitHub issues**. Each `## Issue N` section below is one issue body; the epic is `## Epic`. Once the issues exist, they are the plan of record and this file only points at them.

Ground rules that apply to every issue (from AGENTS.md): Swift 6 strict concurrency; no `ObservableObject`/Combine in new code; `SmartTubeIOSCore` stays Foundation-only; SF Symbols via `AppSymbol`; accessibility identifiers via `AccessibilityID`; never hand-edit `project.pbxproj`; wrap UIKit-only API in `#if os(iOS)` and keep tvOS/macOS branches compiling; Conventional Commits with the issue number; run `just ci` before commit (note: `swift test` currently fails to build on native macOS for a pre-existing reason, see AGENTS.md).

Line numbers below are from commit `5a0d5b1` of branch `worktree-ui-journey` and will drift; search by symbol.

## Epic

**Title:** UI polish: video-card affordance, dark mode and design system

**Body:**

Goal: in dark mode, make it obvious what to tap to open a video; fix the button/layout problems found in the journey review; adopt a small design system derived from the official YouTube palette.

Evidence: [review](research/ui-review/README.md), [design style](smarttube-ios-design-style.md), [official app reference](research/youtube-ios-reference.md) (dark values sampled from the official app), [redrawn journey](https://github.com/anzchy/SmartTubeIOS/blob/3e72cc5c48acfff655bc5364b216b33de3529f36/docs/design/prototypes/journey-b.html).

Child issues (order = suggested delivery order):
- [ ] #A1 Design-system foundation (colors, metrics, button styles)
- [ ] #A2 Settings: restore iOS nav bar; confirm destructive actions
- [ ] #A3 Video card: real button, pressed state, merged metadata, `···` target
- [ ] #A4 Thumbnail placeholder and load-failure states
- [ ] #A5 Home: guest default, Shorts shelf in scroll, chip behaviour
- [ ] #A6 Search: external Filter, quick chips, filter sheet
- [ ] #A7 Overflow bottom sheet for video actions
- [ ] #A8 Unified empty state; Library/RSS cleanup; one sign-in presentation
- [ ] #A9 Fix PIN keypad tint and contrast
- [ ] #A10 Settings restructure (groups, SponsorBlock sub-page, Visible Sections, Accent picker)
- [ ] #A11 Spike: tab-bar hit area (P01) and glass vs opaque
- [ ] #A12 Spike: watch page and player sheets scope
- [ ] #A13 Accessibility and large-text verification pass

Out of scope: signed-in screens, iPad/landscape layouts, real thumbnails in the simulator (see #A4), anything in `PlaybackViewModel+Fallback.swift`.

Decisions still open (resolve before the dependent issue starts): chip radius 8–10 vs pill; 1-column vs 2-column default on iPhone; neutral pill vs accent-filled primary CTA; opaque vs glass tab bar (#A11); keep native grouped `Form` vs flat list in Settings (recommendation: keep native).

## Issue 1

**Title:** Design-system foundation: colors, metrics, button styles

**Labels:** enhancement

**Body:**

Create the shared tokens other issues depend on. See "Color tokens" and "Where it lives in code" in the design style doc.

Scope
- New folder `SmartTubeIOS/Sources/SmartTubeIOS/DesignSystem/` (synchronized folder, picked up automatically).
  - `AppColor.swift`: dynamic colors (`UIColor` trait provider on iOS/tvOS, `NSColor` dynamic provider on macOS) for `canvas`, `groupedCanvas`, `surfaceElevated`, `surfaceContainer`, `thumbPlaceholder`, `borderSubtle`, `separator`, `textPrimary`, `textSecondary`, `accent`, `ctaFill/ctaText`, `chipSelected/Unselected` (+text), `brandRed`, `destructive`, `scrim`.
  - `AppMetrics.swift`: spacing 4/8/12/16/24, radii (badge 4, chip 8–10, card 12), `minTouchTarget = 44`.
  - `AppComponents.swift`: `VideoCardButtonStyle` (pressed: opacity 0.85, scale 0.985), `PrimaryPillButtonStyle` (min height 44, horizontal padding 24).
- Map `AccentColorChoice.system` to `AppColor.accent` (see `ViewHelpers.swift` ~L35 and `RootView.swift` ~L47). User-chosen accents still win for `.tint`; CTAs and chips do not follow the accent.
- Nothing in `SmartTubeIOSCore`.

Acceptance
- [ ] Light and dark values match the table in the design style doc.
- [ ] Swift Testing test computes WCAG ratios for the listed pairs and asserts the documented minimums (e.g. `textSecondary` on `canvas` ≥ 4.5; `ctaText` on `ctaFill` ≥ 7). No simulator needed.
- [ ] iOS, tvOS and macOS Catalyst targets still compile (`just build`, `just build-tvos`).
- [ ] No view migrated yet (that is the job of the other issues).

## Issue 2

**Title:** Settings: restore iOS navigation bar; confirm destructive actions

**Labels:** bug, enhancement

**Body:**

Problems (journey P02, review item 5)
- Settings scrolls under the status bar because the navigation bar is hidden on iOS. `SettingsView.swift` ~L61–63 hides it for `#if !os(macOS)`; the comment says the hide is only needed for tvOS (#102).
- `Reset All Settings` calls `store.reset()` with no confirmation (~L473). `Clear Watch History on This Device` also acts on one tap.

Scope
- Hide the nav bar only on tvOS; on iOS use `.navigationTitle("Settings")` with large title.
- Add `.confirmationDialog` for both actions; the history dialog says "this device only".
- Disabled rows (e.g. `Send Diagnostic Report` when analytics is off) are dimmed and show the reason.

Acceptance
- [ ] Scrolling Settings never draws content over the status bar (light and dark).
- [ ] Cancel keeps settings and history; confirm clears.
- [ ] tvOS Settings unchanged (compare screenshots).
- [ ] UI smoke test updated or added using `AccessibilityID`s; no `sleep`.

## Issue 3

**Title:** Video card: real button, pressed state, merged metadata

**Labels:** enhancement, accessibility

**Body:**

Problem (the owner's main complaint): in dark mode it is unclear what to tap to open a video. Causes: bare `.onTapGesture` with no pressed feedback (`BrowseView.swift` ~L231/283/325, `ShortsCardView.swift` ~L65); channel name has a hidden second tap target (`VideoCardView.swift` ~L457/513); upload-date badge competes with the duration badge on the thumbnail (~L439/500); views use `.tertiary` (about 2.2:1 dark, 1.7:1 light, ~L471/526); the only secondary actions are in a long-press `contextMenu` (~L155).

Depends on: Design-system foundation.

Scope (iOS only; **do not change the tvOS branch**; its modifier order is deliberate, see the comment above `body` in `VideoCardView.swift`)
- Thumbnail + title become one `Button` styled with `VideoCardButtonStyle`.
- Channel name/avatar and `···` are separate controls, each ≥ 44×44 pt with their own accessibility labels.
- Thumbnail shows only the duration badge; date moves to the metadata line `Channel · views · age`, all `textSecondary`.
- Cards in the 2-column grid get `surfaceElevated` + `borderSubtle`.
- Same treatment for `ShortsCardView`.

Acceptance
- [ ] Tapping thumbnail, title or card padding opens the video; tapping channel opens the channel; tapping `···` does neither.
- [ ] Pressed state visible in light and dark.
- [ ] `.tertiary` removed from metadata; contrast ≥ 4.5:1 in both modes.
- [ ] tvOS focus/select behaviour unchanged.
- [ ] Existing UI tests keep passing; identifiers come from `AccessibilityID`.

## Issue 4

**Title:** Thumbnail placeholder and load-failure states

**Labels:** bug, enhancement

**Body:**

Problem (journey P07, review): in the simulator most thumbnails stay on a spinner or end as a blank gray rectangle, on Home as well as Search. A blank card does not read as playable. The cause of the missing images is **not established** (could be simulator networking, the image URL fallback chain, or the loader).

Depends on: Design-system foundation.

Scope
1. Investigate why images do not load (nil URL / slow request / fallbacks exhausted): add a debug log through `os.Logger`, reproduce on a real device, record findings in the issue.
2. Placeholder = `thumbPlaceholder` + 1 pt border + centered `play.fill`; stable 16:9 (Shorts 9:16) so layout does not jump; the card stays tappable in every state.
3. Cover both paths: `VideoCardView`'s own `AsyncImage` and `ThumbnailFillView` (Shorts). Remove the white spinner tint that disappears on light backgrounds (`ThumbnailFillView.swift` ~L43).

Acceptance
- [ ] nil URL, in-flight and failed states each render the placeholder and remain tappable.
- [ ] Root cause of the simulator failure is written down (fix it if it is ours).
- [ ] Verified in light and dark.

## Issue 5

**Title:** Home: guest default, Shorts shelf in the scroll, chip behaviour

**Labels:** enhancement

**Body:**

Problems (review S01–S03)
- Guests land on a Home page that only offers `Sign In`, while `Recommended` is one chip away (`HomeView.swift`).
- `ShortsRowSection` is pinned outside the main `ScrollView` (~L539–567) and has no title, costing about 230 pt of vertical space.
- The chip strip re-centers on every selection (`proxy.scrollTo(..., anchor: .center)` ~L198–200), so the tapped chip jumps and the strip is clipped at the right edge.
- `Recommended` is force-inserted after `Home` (~L60–64) although the Visible Sections editor lists it as Hidden (see #A10).

Scope
- Guest default = `Recommended`; sign-in becomes a dismissible compact banner.
- Move Shorts into the scroll flow with a "Shorts" header.
- Scroll to a chip only when it is not fully visible; add a trailing fade mask; chip 32–36 pt visual height with a 44 pt hit area.
- Keep the user's `Hide Shorts` setting.

Acceptance
- [ ] First launch as guest shows videos without extra taps.
- [ ] Tapping a visible chip does not move the strip.
- [ ] Shorts scroll away with the feed.

## Issue 6

**Title:** Search: external Filter, quick chips, filter sheet

**Labels:** enhancement, accessibility

**Body:**

Problems (review S07–S09, `SearchView.swift`)
- Clear (`×`) and Filter sit inside the field, 8 pt apart, no 44 pt hit areas (~L97–117).
- Filter is only reachable via a small icon; common filters need a sheet + Apply.
- Filter sheet opens at `.medium`, so only the first group is fully visible; `Reset` is a floating bottom-bar glass pill over the options (~L427–430).
- Outer `.onTapGesture { isSearchFocused = false }` on the results scroll view (~L207) competes with card taps.
- Suggestions include a hard-coded year (`music 2025`) and the fill arrow has no 44 pt target (~L249–255 area).

Scope
- Filter as a separate 44×44 button outside the field (dot badge when filters are active).
- Quick filter chips on the results page (All / Videos / Shorts / Today / This week).
- Sheet opens `.large`; `Reset` inside the form; `Apply` enabled only when something changed.
- Remove the outer tap gesture and rely on `.scrollDismissesKeyboard`.
- Suggestions without year; fill arrow as its own 44 pt control.

Acceptance
- [ ] Clear and Filter cannot be confused (≥ 44 pt each, separated).
- [ ] Opening a result is unaffected by the keyboard-dismiss change.
- [ ] Sheet shows all filter groups without scrolling on iPhone 17.

## Issue 7

**Title:** Overflow bottom sheet for video actions

**Labels:** enhancement, accessibility

**Body:**

The card actions (Share, Watch Later, Queue, Open Channel, Hide channel) exist only in a long-press `contextMenu` (`VideoCardView.swift` ~L155, `ShortsCardView.swift` ~L66), so they are undiscoverable. The official app exposes them through a visible `···` that opens a bottom sheet.

Depends on: Video card issue.

Scope (iOS only)
- Visible `···` (horizontal; page-level menus use vertical `⋮`) opening a sheet on `surfaceElevated`: video preview + title, icon rows, divider, explicit `Cancel` row.
- Rows reuse the existing actions and `AppSymbol`s; add missing symbols to `AppSymbol` (no raw strings).
- Keep the long-press menu as a shortcut.

Acceptance
- [ ] Every action in the old context menu is reachable from the sheet.
- [ ] VoiceOver reads `···` as "More actions".
- [ ] tvOS keeps the context menu only.

## Issue 8

**Title:** Unified empty state; Library/RSS cleanup; one sign-in presentation

**Labels:** enhancement

**Body:**

Problems
- Home › Subscriptions and Library › Subs show the same empty state in two different styles, with text touching the screen edges (`HomeView.swift` ~L748–788, `LibraryView.swift` ~L305–319).
- `LibraryView` pushes `SignInView` with `NavigationLink` (~L341) although `SignInView` wraps its own `NavigationStack` (`SignInView.swift` ~L26). This nests stacks (forbidden by AGENTS.md); Home and Settings present it as a sheet.
- `RSSFeedsView` draws its own "RSS Feeds" header under the Library segment, and the empty state has both a top `+` and a central `Add RSS Feed` (~L26–47).
- Excluded Channels shows `Edit` when empty and renders its empty view inside a `List` (`SettingsView.swift` ~L628–636).

Depends on: Design-system foundation.

Scope
- One `AppEmptyStateView(symbol:title:message:primary:secondary:)` with 32 pt horizontal padding and a single primary CTA; use it everywhere above.
- Sign-in always via `.sheet`.
- RSS: remove the duplicate header; with zero feeds show only the central CTA; toolbar actions (44×44) appear once feeds exist.
- `Find channels` opens Search and focuses the field.
- Excluded Channels: hide `Edit` when empty; centered `ContentUnavailableView` outside the `List`.

Acceptance
- [ ] No nested `NavigationStack` remains (grep `SignInView` call sites).
- [ ] Identical empty-state component and copy in Home Subs and Library Subs.
- [ ] Smoke test for sign-in sheet from Home, Library and Settings.

## Issue 9

**Title:** Fix PIN keypad tint and contrast

**Labels:** bug, accessibility

**Body:**

`PINKeypadView.swift` ~L95–102: the digit buttons set no foreground style, so labels inherit `.tint` (blue, or whatever Accent Color the user picked), and the key background `Circle().fill(.secondary.opacity(0.15))` blends with the sheet (about 1.1:1). With some accents (e.g. yellow) the keypad becomes hard to read. This is from one reviewer's reading of the code plus the screenshot; confirm by running with several Accent Colors first.

Scope
- Digits and delete icon `textPrimary`; keys `surfaceContainer` + 1 pt `borderSubtle`; 72 pt keys; pressed state; `Delete` accessibility label.
- Add "Step 1 of 2" / "Step 2 of 2" and announce it to VoiceOver.
- Sheet gets a `Set PIN` title.

Acceptance
- [ ] Legible with every Accent Color in light and dark.
- [ ] Existing PIN unit/UI tests still pass.

## Issue 10

**Title:** Settings restructure: groups, SponsorBlock sub-page, Visible Sections, Accent picker

**Labels:** enhancement

**Body:**

Problems (review S14–S16, S20)
- One 6-screen flat list; SponsorBlock's nine categories sit on the root page; `Show Toast`/`Nothing` need the footer to be understood.
- Visible Sections lists `Recommended` as Hidden but Home still shows it (`SettingsView.swift` ~L545–615 vs `HomeView.swift` ~L60–64); the header says "drag to reorder" but no handles show.
- Accent Color is an 11-item pop-up menu in which `Default` and `Blue` look identical.

Depends on: Design-system foundation, Settings nav-bar issue.

Scope (keep native `Form`/`Toggle`/`Picker`; this is regrouping, not a restyle)
- Groups: Account · Appearance · Feed · SponsorBlock · Privacy · Danger zone. Optional shortcut tiles on top, as in the B prototype.
- SponsorBlock: summary row on the root, categories on a sub-page; rename actions to `Show skip button` / `Play through` with a footnote.
- Visible Sections: show `Recommended` as a locked row with explanation (or make it truly hideable; pick one and make editor and Home use the same effective list); `Edit`/`Done` for drag handles; 44 pt add/remove targets.
- Accent Color: pushed selection list with color dots and a checkmark; `Default` is `accent` (YouTube blue), no longer duplicate of `Blue`.
- `Outro/Credits` dot color must remain visible on dark surfaces.

Acceptance
- [ ] Root Settings fits in ≤ 2 screens on iPhone 17.
- [ ] Editor and Home agree about which sections are visible.
- [ ] Accent options all distinguishable.

## Issue 11

**Title:** Spike: tab-bar hit area (P01) and glass vs opaque

**Labels:** bug

**Body:**

Observation (not yet root-caused): in the simulator, a synthetic click on the tab bar's icon row in Settings opened the Accent Color menu beneath it, while the label row worked. Real-finger behavior is unknown. Reviewers disagree: one blames `TabBarLiquidGlassConfigurator.swift` rewriting `UITabBarAppearance` on every update; the other says the source does not prove that.

Scope (time-boxed)
1. Reproduce on a real iPhone running iOS 26 with Liquid Glass on and off, and with Reduce Transparency.
2. Find out whether the configurator or the system floating bar is responsible; record the result here.
3. Decide: keep system glass, or move to an opaque bar (official YouTube iOS uses an opaque bar with a hairline top edge and filled selected icon).
4. Check that list content does not show through the bar and that the last rows can scroll clear of it.

Output: a decision + a follow-up issue with a fix, or "not reproducible".

## Issue 12

**Title:** Spike: watch-page and player-sheet scope

**Labels:** enhancement

**Body:**

The redesigned journey (S18 watch page, S21 video menu, S22 player settings) follows the official order: player → title → meta → action row → comments card → recommended. The app has **two player implementations**: native `PlayerView` (and its `PlayerView+*` files) and the web-based `TOSPlayerView`, selected in `RootView.swift` (~L91, ~L275–295, ~L437–453). The prototype does not say which one the redesign applies to, and the simulator player is black, so the current layout was never reviewed.

Scope
1. Capture the current player UI on a device (both implementations) and list what exists.
2. Map each element of the proposed watch page to the implementation(s); mark what is feasible in the web player.
3. Split into implementation issues, or decide to leave the player as is.

Output: a written scope decision; no production code.

## Issue 13

**Title:** Accessibility and large-text verification pass

**Labels:** accessibility

**Body:**

After the issues above land, verify:
- Dynamic Type up to the largest accessibility size: cards switch to one column, chip rows do not truncate to `His…`, Library segment still readable.
- Reduce Transparency and Increase Contrast.
- VoiceOver order and labels for card (play), channel, `···`, filter, tab bar.
- Light and dark, iPhone 17 simulator plus one real device.
- Re-capture the journey with the same scripts used for the baseline and replace the screenshots in `docs/screenshots/`.

Acceptance
- [ ] No text-contrast item in the review remains below 4.5:1.
- [ ] Every control from the review has a ≥ 44×44 pt target.
