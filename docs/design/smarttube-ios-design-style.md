# SmartTube iOS — Design Style

Status: **current**. This is the single design document for SmartTube iOS: read it before any UI work.
The Swift tokens in `SmartTubeIOS/Sources/SmartTubeIOS/DesignSystem/` are the source of truth
([ADR 0010](../adr/0010-design-system-code-first.md)); this document explains them, and when the two disagree the code
wins and this document is fixed in the same pull request. Research behind it (the official-app observations and the
Codex + Agy review) is archived under [`research/`](#12-sources-and-research).

Colors are our own tokens, *inspired by* the official YouTube neutrals; they are not copied brand assets.
YouTube-layout statements come from reviewers or one account's observations; do not treat exact YouTube dimensions
as fact.

Contents: [Principles](#1-principles) · [Color](#2-color-tokens) · [Typography](#3-typography) ·
[Spacing](#4-spacing-radius-size) · [Components](#5-components) · [Interaction](#6-interaction-rules) ·
[Code](#7-where-it-lives-in-code) · [Prototypes](#8-prototypes-pick-one-per-page-or-mix) ·
[#15 decisions](#9-issue-15-design-decisions) · [Prototype selections](#10-prototype-selections-and-verification) ·
[Player controls](#11-player-controls-variant-d) · [Sources](#12-sources-and-research)

## 1. Principles

1. **Tappable things look tappable.** A video card is one primary target (thumbnail + title). Channel and `···` are separate controls. Every target ≥ 44×44 pt and has a pressed state.
2. **Neutral canvas, one accent.** Surfaces are neutral grays. Blue is the only interactive color. Red is a media accent, never a button or link color.
3. **Surfaces separate by lightness, not by black.** Dark canvas is `#0F0F0F`, not `#000`; cards and placeholders sit one step above. The player is the exception: it is `#000` with white controls in both light and dark mode ([§11](#11-player-controls-variant-d)).
4. **Text hierarchy has two levels only** (primary / secondary). No `.tertiary` for anything the user must read.
5. **Native first.** Keep system `Form`, `Toggle`, `Picker`, sheets and `TabView`. Custom styling is limited to video cards, chips, CTAs, empty states.
6. **One component per concept.** One empty-state, one primary button, one chip bar, one sign-in presentation (sheet).

## 2. Color tokens

Contrast computed with the WCAG relative-luminance formula (re-checked for this doc). AA = 4.5:1 text, 3:1 large text / meaningful graphics.

| Token | Light | Dark | Use |
|---|---|---|---|
| `canvas` | `#FFFFFF` | `#0F0F0F` | Home, Search, Library backgrounds |
| `groupedCanvas` | `#F2F2F2` | `#0F0F0F` | Settings behind grouped cards |
| `surfaceElevated` | `#FFFFFF` | `#212121` | Sheets, menus, settings cards, video cards in dense grids |
| `surfaceContainer` | `#F2F2F2` | `#272727` | Search field, unselected chip, PIN keys, secondary button |
| `thumbPlaceholder` | `#E5E5E5` | `#272727` | Thumbnail while loading / failed |
| `borderSubtle` | `#00000014` | `#FFFFFF1A` | 1 pt edge on thumbnails and cards |
| `separator` | `#E5E5E5` | `#3F3F3F` | List dividers, tab bar top edge |
| `textPrimary` | `#0F0F0F` | `#F1F1F1` | Titles, labels |
| `textSecondary` | `#606060` | `#AAAAAA` | Channel, views, age, hints, picker values |
| `accent` | `#065FD4` | `#3EA6FF` | Links, toggles on, selected check, default `.tint` |
| `ctaFill` / `ctaText` | `#0F0F0F` / `#FFFFFF` | `#F1F1F1` / `#0F0F0F` | Primary pill button (Sign In, Add RSS Feed, Find channels) |
| `chipSelected` / text | `#0F0F0F` / `#FFFFFF` | `#F1F1F1` / `#0F0F0F` | Selected chip |
| `chipUnselected` / text | `#F2F2F2` / `#0F0F0F` | `#272727` / `#F1F1F1` | Unselected chip |
| `brandRed` | `#FF0033` | `#FF0033` | Watch-progress bar, Shorts glyph. Graphics only, never behind text |
| `liveBadge` | `#CC0000` | `#CC0000` | LIVE badge fill behind white text (5.89:1) |
| `destructive` | `#CC0000` | `#FF4E45` | Clear history, reset, PIN error |
| `scrim` | `#000000CC` | `#000000D9` | Duration badge behind white text |

Checked ratios:

| Pair | Ratio |
|---|---|
| `textPrimary` on `canvas` | 19.17 light · 16.97 dark |
| `textSecondary` on `canvas` | 6.29 light · 8.25 dark |
| `textSecondary` on `surfaceContainer` | 5.62 light (`#606060`/`#F2F2F2`) · 6.43 dark (`#AAAAAA`/`#272727`) |
| `textSecondary` on `surfaceElevated` (dark) | 6.93 |
| `accent` on `canvas` | 5.84 light · 7.40 dark |
| `accent` on `surfaceElevated` (dark) | 6.21 |
| white on `accent` light / black on `accent` dark (filled blue button) | 5.84 / 8.10 |
| `ctaText` on `ctaFill` | 19.17 light · 16.97 dark |
| `destructive` on `canvas` / `surfaceElevated` | 5.89 light · 4.93 dark on `#212121` |
| `brandRed` `#FF0033` on white | **3.96, fails 4.5:1.** Graphics only, never text. |
| `brandRed` `#FF0033` on `#0F0F0F` | 4.84 |

Known limits (do not hide these):
- `thumbPlaceholder` `#272727` on `#0F0F0F` is only **1.28:1**; `surfaceElevated` on `canvas` is 1.19:1. Lightness steps alone do **not** reach 3:1. That is why placeholders also carry a **1 pt border and a centered play glyph**, and cards carry a border. Treat the border + glyph as the affordance, not the fill.
- The current system blue is below AA for white text (≈3.5–4.0:1 as measured/computed by the reviewers). Hence the CTA uses the neutral inverted pill, and accent blue is used for text/graphics on canvas, where it passes.

### Accent decision

Hybrid. **Neutral inverted** for primary CTAs and selected chips; **blue** for links, toggles, selection; **red** only for media state. The user's Accent Color setting keeps overriding `.tint`; CTAs and chips do not follow it so contrast stays guaranteed. `AccentColorChoice.system` maps to `accent`, which also fixes `Default` and `Blue` looking identical.

### Verification against the official app

The dark values `canvas #0F0F0F`, `surfaceElevated #212121` (sheets), `surfaceContainer #272727` (cards, chips) and the inverted `#F1F1F1`
selected chip/CTA were **sampled from screenshots of the official YouTube iOS app** (dark mode, 2026-12-18); see
[the official-app reference](research/youtube-ios-reference.md). Light values and text greys come from the reviewers' sources and
were not sampled by us.

## 3. Typography

System font (SF) with Dynamic Type; no custom fonts.

| Role | SwiftUI | Notes |
|---|---|---|
| Large page title | `.largeTitle.bold()` | Settings only (restore the nav bar on iOS) |
| Section header (shelf) | `.title3.bold()` | "Shorts", "Top result" |
| Video title | `.subheadline.weight(.medium)`, 2 lines | 1 column: `.callout` ok |
| Metadata | `.caption`, `textSecondary` | `Channel · 128K views · 2 years ago`, one merged line |
| Button | `.callout.weight(.semibold)` | |
| Group header (Settings) | `.footnote.weight(.semibold)`, uppercase | |

At accessibility sizes cards switch to 1 column and chip bars to wrapping lists.

## 4. Spacing, radius, size

| Token | Value |
|---|---|
| spacing | 4 · 8 · 12 · 16 · 24 |
| screen horizontal inset | 14 (cards/lists), 24–32 (empty states) |
| radius: badge | 4 |
| shape: chip | Capsule (Home and Search) |
| radius: text field | 10 |
| radius: card / thumbnail | 12 |
| radius: sheet | system |
| min touch target | 44×44 pt |
| chip visual height | 32 pt, hit area 44 pt, gap 8 |
| thumbnail aspect | 16:9 (Shorts 9:16) |
| avatar | 36 pt circle (initial fallback; `Video` has no avatar URL today) |

## 5. Components

### Video card
- Thumbnail 16:9, 1 pt `borderSubtle`, duration badge bottom-right (`scrim`, white text, radius 4). Move the date into metadata. Preserve live badges and watch progress.
- Below: avatar (36) · title (2 lines) + one merged metadata line · `···` (44×44 hit area) that opens the same actions as the current context menu.
- Thumbnail + title are a single `Button` with a pressed style (opacity 0.85, scale 0.985, ≤ 80 ms). Channel and `···` are separate controls. Ship `···` with the working action sheet.
- Placeholder: `thumbPlaceholder` + border + centered `play.fill`; failed images keep the card tappable and show the same placeholder, not a blank rectangle.
- Loaded ordinary-video covers show a small, high-contrast play glyph in a dark translucent shape at bottom left, above watch progress and clear of duration and live badges. The glyph is decorative within the single play button.
- The shared grid defaults to **one column** in iPhone portrait when no column value is saved. Keep saved column and Compact choices, and keep the existing defaults on iPad and in landscape.

### Chip bar
Selected = inverted (`chipSelected`), others `chipUnselected`. 24 pt trailing fade mask. Scroll to a chip only if it is not fully visible; never re-center on every selection.

### Primary / secondary button
Pill, min height 44, horizontal padding 24, `ctaFill`/`ctaText`. Secondary: `surfaceContainer` + `textPrimary`. Destructive: `destructive` text on `surfaceContainer`. Confirm actions that clear history, reset settings, or exclude an entire channel.

### Search field
`surfaceContainer`, at least 44 pt tall, corner radius 10 (`AppMetrics.Radius.field`). Inside: magnifier, text, clear `✕`. **Filter is outside the field** as its own 44×44 control (badge dot when filters are active). Results page shows quick filter chips; the filter sheet opens at `.large` and Reset lives inside the form, not the bottom bar.

### Shorts shelf
Titled "Shorts" row inside the main scroll (not pinned). Cards 9:16, border, gradient only over the bottom 40 %.

### Empty state
One component: symbol (40 pt), title (`.headline`, `textPrimary`), one line of help (`textSecondary`), **one** primary CTA, 32 pt horizontal padding. Used by Home Subs, Library Subs/History/Playlists/RSS, Excluded Channels.

### Settings rows
Native grouped `Form` on `groupedCanvas`/`surfaceElevated`. Group as Account · Appearance · Feed · SponsorBlock · Privacy · Danger zone. SponsorBlock categories live on a sub-page. Disabled rows are dimmed (0.4) with the reason shown. Reset / clear actions use `.confirmationDialog`.

### Overflow menu and bottom sheets
- **Icon rule (ours):** horizontal `···` for the overflow of any video card or list row; vertical `⋮` only for a page-level menu in the navigation bar. The official app is not consistent about this (see the reference doc); we pick one rule so it is predictable.
- Tapping `···` opens a **bottom sheet** (`surfaceElevated`, 16 pt top radius): video preview + title, rows of leading icon + label (`Play next`, `Add to queue`, `Save to Watch later`, `Share`, `Open channel`, `Hide this channel`), hairline divider, explicit `Cancel` row. These are the actions the current long-press `contextMenu` already offers; the sheet makes them discoverable.
- The player's `⋯` opens its own panel, not this sheet; see [§11](#11-player-controls-variant-d). The rows above are an example: the actual actions and their availability come from `VideoActionPolicy`.

### iPhone player controls

[§11](#11-player-controls-variant-d) defines portrait and landscape controls, clean viewing, and the player-session touch lock. [#13](https://github.com/anzchy/SmartTubeIOS/issues/13) owns device and engine feasibility.

### Watch page
A concept, not the current embed player: on the YouTube embed nothing may be drawn over the video ([§11](#11-player-controls-variant-d)). Order, taken from the official app (observed 2026-12-18): player (16:9, overlay controls, thin red progress line) → title (bold, up to 2 lines) → one meta line (`@channel · views · age · more`) → horizontally scrolling action row (channel avatar, inverted **Subscribe** pill, like/dislike pill, share, save) → rounded `surfaceContainer` comments preview card → recommended videos as full-bleed 16:9 cards with avatar and `···`. No equivalent of the official AI button is planned.

### Tab bar
Keep the system `TabView` (Home, Search, Library, Settings). Do not restyle `UITabBarAppearance` until the Settings hit-area bug (P01) has a device repro. Whether to go opaque is an open question below.

## 6. Interaction rules

- Press feedback on every card/row/chip (system `ButtonStyle`, not a bare `.onTapGesture`).
- One presentation for sign-in: `.sheet`. Never push a view that owns a `NavigationStack`.
- Confirmation names the data or scope affected. Single-video **Not Interested** feedback applies in one step.
- Loading: stable 16:9 box with `thumbPlaceholder`; a spinner is optional, the play glyph is not.

## 7. Where it lives in code

Code constants, not asset catalogs: the package is multi-platform and `project.pbxproj` must not be hand-edited (AGENTS.md).
Code is the source of truth and Figma is a generated mirror ([ADR 0010](../adr/0010-design-system-code-first.md)); the
consolidation, guardrails, gallery and Figma round trip are planned in
[the design-system plan](../superpowers/plans/2026-12-21-design-system-code-first.md) ([#35](https://github.com/anzchy/SmartTubeIOS/issues/35)).

```
SmartTubeIOS/Sources/SmartTubeIOS/DesignSystem/
  AppColor.swift        // dynamic colors (UIColor/NSColor trait providers) per table in §2
  AppMetrics.swift      // spacing, radius, minTouchTarget
  AppComponents.swift   // AppChipShape, VideoCardButtonStyle, PrimaryPillButtonStyle, AppEmptyStateView
  ThumbnailPlaceholder.swift // loading, missing and failed covers
  WCAG.swift            // contrast calculation used by the tests
```

- Nothing goes into `SmartTubeIOSCore` (Foundation-only).
- Reuse `AppSymbol` for SF Symbols and `AccessibilityID` for identifiers.
- Migrate in this order: video card + thumbnail placeholder → metadata color → empty states/CTAs → chips → Settings nav bar and grouping → PIN keypad.

## 8. Prototypes (pick one per page, or mix)

[`prototypes/index.html`](prototypes/index.html) — static HTML, `?variant=A|B|C|all`, `d` toggles dark/light.

| Page | A | B | C |
|---|---|---|---|
| Home | YouTube-faithful 1-col, avatar, `⋮`, in-flow Shorts | Dense 2-col elevated cards | Underline tabs + hero + list rows + guest banner |
| Search | 1-col, outside Filter, quick chips | Compact list rows, count + sort | Top-result hero + 2-col + active-filter pill |
| Settings | Grouped list, large title, sub-page | Profile header + shortcut tiles | Search-first accordions |

These are early explorations, kept for reference. The decisions in [§9](#9-issue-15-design-decisions) and the real screenshots in [`user-journey/index.html`](user-journey/index.html) win over them. That includes the B redraw of J1–J5 archived at the bottom of [`prototypes/journey-b.html`](prototypes/journey-b.html); only the player screens in that file (J6, J7) are the current target.

The prototypes use gradient thumbnails and a CSS-drawn tab bar; they say nothing about real cover art, Liquid Glass rendering, or Dynamic Type.

## 9. Issue #15 design decisions

Agy decided Q1–Q15 at the user's request, and the user accepted Q16–Q18. The [epic](https://github.com/anzchy/SmartTubeIOS/issues/15) and its tickets are the plan of record. Their decisions supersede conflicting prototype details.

1. **Grid default.** Change the shared iPhone portrait grid default across Home, Search, Library, Channel, and Playlist. Preserve stored values and Compact mode. Use the existing preference and avoid an install-detection migration. This extends the original Home-only proposal to other screens that consume the grid.
2. **Chips and primary buttons.** Home and Search chips remain capsules. Selected chips and primary calls to action use a fixed inverse-neutral fill. The user-selected accent continues to tint native controls.
3. **Visible Sections.** Guests start on Recommended and its chip stays visible. Signed-in users can hide its chip. Home and the editor use the same effective visibility, and the guest rule leaves stored signed-in choices intact. Shortcuts can still open hidden sections. ([#6](https://github.com/anzchy/SmartTubeIOS/issues/6), [#11](https://github.com/anzchy/SmartTubeIOS/issues/11))
4. **Search filters.** Quick chips apply immediately. The sheet keeps a draft until Apply. All resets the entire search filter and leaves global preferences such as Hide Shorts intact. Videos composes with Today or This week. An active chip can be tapped again to clear that criterion. Add Shorts only after demonstrating a reliable Shorts query. ([#7](https://github.com/anzchy/SmartTubeIOS/issues/7))
5. **Card actions and thumbnails.** Ship the visible More button with the working sheet and retain long press. Verify separate play, channel, and More targets. Preserve stable identifiers, live badges, and watch progress. Verify loading, missing, and failed thumbnails with controlled inputs while the live image diagnosis proceeds independently. ([#4](https://github.com/anzchy/SmartTubeIOS/issues/4), [#5](https://github.com/anzchy/SmartTubeIOS/issues/5), [#8](https://github.com/anzchy/SmartTubeIOS/issues/8))
6. **Settings.** Keep the native grouped Form. Restore the iPhone navigation bar and add the reset and local-history confirmations before regrouping. Keep the tvOS navigation workaround. Use subpages for SponsorBlock, Visible Sections, and Accent Color, with no shortcut tiles. ([#3](https://github.com/anzchy/SmartTubeIOS/issues/3), [#11](https://github.com/anzchy/SmartTubeIOS/issues/11))
7. **Tab bar and player.** Use real-device evidence to scope any follow-up. Test tab taps with Glass enabled and disabled, Reduce Transparency, and the mini-player active. Compare both player engines in portrait and fullscreen landscape, including rotation continuity and the states in the [player controls spec](#11-player-controls-variant-d). The spike deliverable is a written scope decision. ([#12](https://github.com/anzchy/SmartTubeIOS/issues/12), [#13](https://github.com/anzchy/SmartTubeIOS/issues/13))
8. **Acceptance.** Verify each ticket's accessibility behavior as it lands. Evaluate screen-fit criteria at standard text size and require readable content and reachable controls at accessibility sizes. Run the final light/dark journey on the iPhone 17 simulator and a real device. The package supports iOS 17, macOS 14, and tvOS 17. The Apple TV app requires tvOS 17.6. The Mac app is native macOS with Catalyst disabled. `just build` and `just build-tvos` cover simulators. The existing native macOS package test compile failure still needs to be reported as a blocker when verifying that target. ([#2](https://github.com/anzchy/SmartTubeIOS/issues/2), [#14](https://github.com/anzchy/SmartTubeIOS/issues/14))
9. **Guest Home and sign-in.** Start guests on Recommended using the public feed and its existing popular-results fallback. Reload the current section when signing in or out. If the section becomes unavailable, select the first enabled section for the new sign-in state. Preserve stored chip preferences. Hide the sign-in banner when signed in. Remember a dismissal on the device across launches and sign-in changes, and clear it on settings reset. Settings and account-required pages retain their sign-in entry points. ([#6](https://github.com/anzchy/SmartTubeIOS/issues/6))
10. **Shorts placement.** Put the shelf after the first three ordinary videos, or after all ordinary videos when there are fewer. Put it first when the feed has only Shorts and omit it when empty. Keep its position stable during pagination, deduplicate by video ID, and verify progress when a page contains mostly one video type. Preserve the dedicated Shorts chip when enabled and the existing Hide Shorts exception for History. ([#6](https://github.com/anzchy/SmartTubeIOS/issues/6))
11. **Play affordance.** Show the bottom-left play indicator on loaded ordinary-video covers and the centered indicator while loading, missing, or failed. Verify contrast and clearance against bright and dark artwork, watch progress, and live and duration badges. VoiceOver encounters one play button for the thumbnail and title. ([#4](https://github.com/anzchy/SmartTubeIOS/issues/4), [#5](https://github.com/anzchy/SmartTubeIOS/issues/5))
12. **Recommendation feedback.** Apply Not Interested in one step. Confirm Don't Recommend Channel before sending feedback, adding the on-device exclusion, and removing matching items from the feed. Share the behavior between More actions and long press, including existing availability conditions. Verify the confirmation from both entry points. ([#8](https://github.com/anzchy/SmartTubeIOS/issues/8))
13. **Find channels.** This action opens Search with an empty, focused field and default search filters. It starts a fresh search session and preserves search history and device-wide preferences. Opening the Search tab directly retains the current session without forcing focus. Verify focus after switching tabs on iPhone. ([#9](https://github.com/anzchy/SmartTubeIOS/issues/9))
14. **Guest history.** Show on-device history in Home and Library for guests. Use a dedicated disabled state when History is disabled and a local empty state when a guest has no entries. Signed-in history still merges local entries first with available YouTube history. Playlists retains its guest sign-in prompt. Clearing local history deletes device entries and leaves YouTube history and playback positions intact. ([#3](https://github.com/anzchy/SmartTubeIOS/issues/3), [#9](https://github.com/anzchy/SmartTubeIOS/issues/9))
15. **Settings reset and PIN.** Reset general preferences while preserving the parental-controls PIN and enforcement. State this in the confirmation and keep PIN changes and removal in the dedicated flow. Verify that reset restores general defaults and retains the PIN. ([#3](https://github.com/anzchy/SmartTubeIOS/issues/3), [#10](https://github.com/anzchy/SmartTubeIOS/issues/10))
16. **Guest queue.** Offer the local Current Queue to guests when it contains videos. The YouTube Playlists sign-in prompt remains available alongside it. ([#9](https://github.com/anzchy/SmartTubeIOS/issues/9))
17. **Playlist containers.** Playlist containers open playlist details. Playable videos inside a playlist retain the applicable video actions. Reserve play indicators and the video action sheet for playable entries. ([#4](https://github.com/anzchy/SmartTubeIOS/issues/4), [#8](https://github.com/anzchy/SmartTubeIOS/issues/8))
18. **Shorts preview.** The Shorts shelf supports playback and offers See all when the standalone Shorts section is enabled. Preserve existing pagination where supported. On iOS 17, access through the preview and See all does not depend on horizontal near-end loading. ([#6](https://github.com/anzchy/SmartTubeIOS/issues/6))

## 10. Prototype selections and verification

The user chose B in each section of the [interactive prototype](prototypes/issue-15-open-questions-prototype.html).

- **Home B.** Put the Shorts shelf after the third ordinary video and verify it in iPhone portrait.
- **Search B.** Offer a Shorts quick chip once the dedicated Shorts query is verified. It composes with the date filter and stays hidden when Hide Shorts is enabled. Until verified, ship All, Videos, Today, and This week.
- **Tab bar B.** Prioritize an opaque background within native tab navigation and a separate mini-player boundary if the real-device spike demonstrates a benefit (#12).
- **Player D.** The [player controls spec](#11-player-controls-variant-d) records portrait and landscape layout, clean viewing, and the pocket touch lock. [#13](https://github.com/anzchy/SmartTubeIOS/issues/13) owns device and engine feasibility.
- Use initials for channel avatars while the data source has no avatar field.

## 11. Player controls (variant D)

Two engines, two layouts:

| Player | Spec | Prototype |
| --- | --- | --- |
| Native (AVPlayer) | Variant D, described here; feasibility in [#13](https://github.com/anzchy/SmartTubeIOS/issues/13) | [variant D prototype](prototypes/player-controls-variants-prototype.html) |
| Embed (TOS, iPhone) | [#34](https://github.com/anzchy/SmartTubeIOS/issues/34) and the [Figma revision](https://www.figma.com/design/E1JfuvnHY2Ibxi8FikbEYr) of 2026-12-21, implemented in #37–#41 | [player-lock prototype](prototypes/player-lock-prototype.html); journeys [J6 and J7](user-journey/index.html#J6); [screens S18, S22–S34](prototypes/journey-b.html) |

Rules for both:

- **The player is always dark.** Its background is black and its controls are white in light and dark mode. Panels opened from the player (More, Comments, Chapters) follow the app theme.
- There is no orientation button: the system rotates the player when the phone turns ("Landscape Always Play" still pins landscape).
- Seek controls show the configured intervals; −10 and +30 below are examples. Touch targets are at least 44 × 44 pt, even where the visible circle is smaller.

### Embed player layout

| Orientation | Layout |
| --- | --- |
| Portrait | Title and channel above the video. One row, 24 pt below it: **‹ Back · −10 · play/pause · +30 · ⋯ More**. Seek and play are 48 pt circles, white on 18 % white, with the seek centres 90 pt either side of play (closer below 375 pt width). ‹ and ⋯ are plain icons. |
| Landscape | A band right of the video: **‹ Return to list** at the top, **−10 · play/pause · +30 · lock** centred vertically, **⋯ More** at the bottom. The four are 38 pt circles with 31 pt visual gaps, which shrink on shorter bands; below 280 pt the band scrolls. ‹ and ⋯ are plain icons at the band's ends. |

Nothing is drawn over the embed. There is no app CC button: captions are chosen in the embed's own controls, because the documented IFrame API has no command to turn captions on or off or to pick a track.

**More** opens a bottom sheet below the video in portrait and an opaque full-screen cover in landscape, never a popover. Sections, in order:

1. Lock Controls (portrait only; landscape has the lock in the band). The sheet closes first, then the lock engages. Closing the sheet any other way never locks.
2. Skip ‹category›, while playback is inside a segment whose category shows a skip button. It is disabled in place if that segment ends while More is open.
3. Playback speed, Previous video, Next video.
4. Like, Dislike (signed in only).
5. Sleep Timer, Share, Comments, Chapters (when the video has them), Loop.

### Embed player icons

| Action | SF Symbol | `AppSymbol` |
| --- | --- | --- |
| Back, Return to list | `chevron.left` | `chevronLeft`. `returnToList` (`chevron.down`) stays for the native player |
| Seek, both orientations | `gobackward.N` / `goforward.N` | `seekBack(_:)`, `seekForward(_:)`. Check on a device that the number is readable in the 38 pt circle |
| Play / Pause | `play.fill` / `pause.fill` | `play`, `pause` |
| Lock / Unlock | `lock.fill` / `lock.open.fill` | `touchLock`, `touchUnlock` |
| More | `ellipsis` | `more` |
| Skip segment | `chevron.forward.to.line` | `skipSegment`. Not `forward.end.fill`, which means Next video. The native player keeps `skipSegmentNative` (`forward.fill`) |
| Undo skip | `arrow.uturn.backward` | `undoSkip` |
| Report segment | `flag` | `reportSegment` |
| Loop | `repeat`, with a trailing checkmark when on | `loop` |

### Embed player touch lock

- Locking hides the title and every control and stops the embed from taking touches. Playback, position and the video's place on screen do not change.
- **Unlock** is white on 40 % white (5.74:1): a labelled 44 pt capsule centred on the hidden row in portrait, a 38 pt circle centred vertically on the band in landscape.
- Unlock fades out after 2 s. A tap anywhere brings it back for another 2 s; that tap never reaches the embed and does not unlock. This includes a tap on the video, with nothing drawn over it: the locked embed is out of hit testing, so the tap lands on the player's own black background behind it. Verified by UI tests in the simulator (iOS 26, both orientations, #40); **not yet checked by hand on a device**. If a device ever fails it, only the area outside the video reveals Unlock.
- Unlock never hides while VoiceOver or Switch Control is on or while it has focus, nor after assistive input (Voice Control, Full Keyboard Access) brought it back. While it is hidden, a focusable **Show unlock** control sits outside the embed.
- The lock survives rotation and background/foreground, and media remote commands keep working. Ending the session clears it, and the mini player never inherits it.

### Embed player SponsorBlock prompts

- **Skip** is offered for 5 s of time on screen. The count pauses while locked, covered by a panel, displaced by Undo, or while the player is minimized or the app inactive. Leaving the segment ends it. After the 5 s, Skip stays in More until the segment ends.
- **Undo** is offered for 5 s from the automatic skip; nothing extends it except a press or accessibility focus. After Undo, that segment is not skipped again until playback leaves it. Undo comes before Skip.
- Portrait: a labelled capsule and a report button, right-aligned, 12 pt below the row; the outcome of a report is a line of text under them, not an alert. Landscape: a light circle that takes the place of ⋯; nothing else moves, and there is no report button. The prompt waits while ⋯ is pressed or focused.
- During clean viewing the prompt appears alone. While locked there is no prompt.

### Native player layout

| Orientation | Layout |
| --- | --- |
| Portrait | Title and channel directly above the video. Below the video, rearward seek, play or pause when applicable, and forward seek are symmetric about the center. The second row reads **返回 · CC · …**, and rearward seek aligns with CC. |
| Landscape | Title and channel at top left. **返回列表** is outlined at top right. The right rail shows explicit negative and positive seek values, play or pause when applicable, then CC and the closed lock. **…** sits at the bottom of the rail, aligned with the progress bar. |

**…** opens app playback settings, and CC toggles captions when supported. Check the real scrubber edge and the system gesture area independently of the visual alignment.

### Landscape playback states

| State | What the viewer sees | What the viewer can do |
| --- | --- | --- |
| Controls visible | Video and the engine's landscape controls. | Use playback controls, open settings, or enable the touch lock (below CC on the native player, the last of the centred group on the embed). Tap the unobstructed video area to hide the controls. |
| Clean viewing | Only the video, plus a SponsorBlock prompt when one is due. Captions already enabled can remain. | Tap the video area to reveal the full set of controls. While playing, about three seconds of inactivity returns to clean viewing. Keep controls available while paused, while a panel is open, or while keyboard focus is on a player control. |
| Touch locked | Native player: video with only a centered open-lock button. Embed player: video plus Unlock in the band, which hides after 2 s. | Tap Unlock to restore the controls. Other taps, double taps, presses, scrubbing, and playback gestures do not invoke player actions; on the embed a tap only reveals Unlock. Locking while paused preserves the paused state. |

The touch lock is local to the player session. It prevents accidental interaction with the player while the device is in a pocket. System lock, screen-off playback, and background audio are separate capabilities.

### Engine boundary and device acceptance

- Run the spike on both native `PlayerView` and default `TOSPlayerView` / WKWebView. Record which rows of the state table can be delivered on each path. The browser prototype uses a still image and simulated playback state.
- In the TOS path, keep app overlays, controls, and the touch-lock interaction outside prohibited embedded-player coverage. Record any limitation found on a device here. [YouTube embedded player requirements](https://developers.google.com/youtube/terms/required-minimum-functionality#overlays-and-frames)
- Recorded result for `TOSPlayerView`: the touch lock exists (decision below), no app cover while it starts (the web view's own black background is used), no popover menus (More opens a sheet in portrait and a full-screen cover in landscape; speed is a page inside it), and app swipes start only outside the embed's rectangle. The landscape band answers only real input: a tap on the black band, or a tap the embed reports as user-initiated; the iframe script's own hide timer is ignored. Comments and Chapters are disabled with a hint while Landscape Always Play is on.
- **Touch lock on the embed (decision, 2026-12-21).** The owner chose to offer the lock on the embed player. The lock and unlock controls sit outside the video, and nothing is drawn over the embed: while locked, the web view's container stops taking touches and leaves the accessibility tree, and every app control and swipe except Unlock is off. Media remote commands still work. Unlocking restores everything; playback is never paused or changed. This does not place an element in front of the player, so it stays clear of the overlay rule in [Required Minimum Functionality](https://developers.google.com/youtube/terms/required-minimum-functionality#overlays-and-frames). It does temporarily block the player's own controls, which the [Developer Policies](https://developers.google.com/youtube/terms/developer-policies) §III.I (4, 6) prohibit ("block any portion or functionality of a YouTube player"). The risk is accepted: the block is started and ended only by the viewer, and this app already operates outside the official API terms (it signs in with the YouTube TV client and uses InnerTube). A shield drawn over the video was rejected because it would break the overlay rule outright.
- Measure the actual IFrame viewport and safe-area clearance. Observe embedded controls independently from app controls and confirm the interaction does not double-trigger play or seek.
- On iPhone, play a video, wait for controls to hide, and tap once to reveal them. Lock while playing, exercise taps, double taps, scrubbing, and gestures away from the lock, then unlock. Verify playback continues and verify that locking while paused does not start it.
- Switch between portrait and landscape and verify that the active session, position, and play/pause state are preserved. Test on a small and a standard iPhone, with captions available and unavailable.
- With VoiceOver and large text, verify that hidden controls leave the focus order, Unlock (or Show unlock on the embed) is the only player action in the locked state, and navigation and settings regain focus once unlocked. Test for accidental opens of **…** during scrubbing.

SponsorBlock timeline rendering (separate from the prompts above), a broader watch-page redesign, and the tab bar's appearance are separate decisions. The spike may record feasibility for those concepts without carrying their older mockups into D. Tab-bar investigation remains in [#12](https://github.com/anzchy/SmartTubeIOS/issues/12).

## 12. Sources and research

Evidence behind the tokens and rules above, kept as an archive. These files are not normative; when they disagree
with this document, this document wins.

- [`research/youtube-ios-reference.md`](research/youtube-ios-reference.md): first-hand observations of the official
  YouTube iOS app (light and dark, 2026-12-18), including the sampled dark colours that §2 adopts.
- [`research/ui-review/README.md`](research/ui-review/README.md): merged Codex + Agy review of the user journey, with
  the raw [Codex](research/ui-review/codex-critique.md) and [Agy](research/ui-review/agy-critique.md) critiques.
- [ADR 0010](../adr/0010-design-system-code-first.md): code first, Figma mirror.
- Prototypes: [`prototypes/`](prototypes/index.html), [`user-journey/`](user-journey/index.html), and the
  [player-lock prototype](prototypes/player-lock-prototype.html).
