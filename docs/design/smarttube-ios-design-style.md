# SmartTube iOS — Design Style

Status: **proposal**, derived from the [Codex + Agy review](ui-review/README.md) and the [prototypes](prototypes/index.html).
Nothing here is implemented yet. Colors are our own tokens, *inspired by* the official YouTube neutrals; they are not
copied brand assets. YouTube-layout statements come from the reviewers and some were marked unverified there; do not
treat exact YouTube dimensions as fact.

## 1. Principles

1. **Tappable things look tappable.** A video card is one primary target (thumbnail + title). Channel and `⋮` are separate controls. Every target ≥ 44×44 pt and has a pressed state.
2. **Neutral canvas, one accent.** Surfaces are neutral grays. Blue is the only interactive color. Red is a media accent, never a button or link color.
3. **Surfaces separate by lightness, not by black.** Dark canvas is `#0F0F0F`, not `#000`; cards and placeholders sit one step above.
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
| `brandRed` | `#CC0000` (with white text) / `#FF0033` (graphics) | `#FF0033` | Watch-progress bar, LIVE badge, Shorts glyph |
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
| white on `accent` light / black on `accent` dark (filled blue button) | 5.84 / 7.40 |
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
[youtube-ios-reference.md](youtube-ios-reference.md). Light values and text greys come from the reviewers' sources and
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
| radius: chip | 8–10 (the official app's chips looked like rounded rectangles of about 10 in [first-hand captures](youtube-ios-reference.md); a full pill is the alternative, see Open questions) |
| radius: card / thumbnail | 12 |
| radius: sheet | system |
| min touch target | 44×44 pt |
| chip visual height | 32 pt, hit area 44 pt, gap 8 |
| thumbnail aspect | 16:9 (Shorts 9:16) |
| avatar | 36 pt circle (initial fallback; `Video` has no avatar URL today) |

## 5. Components

### Video card
- Thumbnail 16:9, 1 pt `borderSubtle`, duration badge bottom-right only (`scrim`, white text, radius 4). **No date badge on the thumbnail.**
- Below: avatar (36) · title (2 lines) + one merged metadata line · `⋮` (44×44 hit area) that opens the same actions as the current context menu.
- Thumbnail + title are a single `Button` with a pressed style (opacity 0.85, scale 0.985, ≤ 80 ms). Channel and `⋮` are separate controls.
- Placeholder: `thumbPlaceholder` + border + centered `play.fill`; failed images keep the card tappable and show the same placeholder, not a blank rectangle.
- Layout per screen: iPhone portrait default **1 column**; 2 columns remains a setting (and the Dense variant); list-row layout for Search.

### Chip bar
Selected = inverted (`chipSelected`), others `chipUnselected`. 24 pt trailing fade mask. Scroll to a chip only if it is not fully visible; never re-center on every selection.

### Primary / secondary button
Pill, min height 44, horizontal padding 24, `ctaFill`/`ctaText`. Secondary: `surfaceContainer` + `textPrimary`. Destructive: `destructive` text on `surfaceContainer`, always behind a confirmation.

### Search field
`surfaceContainer`, 40 pt tall pill. Inside: magnifier, text, clear `✕`. **Filter is outside the field** as its own 44×44 control (badge dot when filters are active). Results page shows quick filter chips; the filter sheet opens at `.large` and Reset lives inside the form, not the bottom bar.

### Shorts shelf
Titled "Shorts" row inside the main scroll (not pinned). Cards 9:16, border, gradient only over the bottom 40 %.

### Empty state
One component: symbol (40 pt), title (`.headline`, `textPrimary`), one line of help (`textSecondary`), **one** primary CTA, 32 pt horizontal padding. Used by Home Subs, Library Subs/History/Playlists/RSS, Excluded Channels.

### Settings rows
Native grouped `Form` on `groupedCanvas`/`surfaceElevated`. Group as Account · Appearance · Feed · SponsorBlock · Privacy · Danger zone. SponsorBlock categories live on a sub-page. Disabled rows are dimmed (0.4) with the reason shown. Reset / clear actions use `.confirmationDialog`.

### Overflow menu and bottom sheets
- **Icon rule (ours):** horizontal `···` for the overflow of any video card or list row; vertical `⋮` only for a page-level menu in the navigation bar. The official app is not consistent about this (see the reference doc); we pick one rule so it is predictable.
- Tapping `···` opens a **bottom sheet** (`surfaceElevated`, 16 pt top radius): video preview + title, rows of leading icon + label (`Play next`, `Add to queue`, `Save to Watch later`, `Share`, `Open channel`, `Hide this channel`), hairline divider, explicit `Cancel` row. These are the actions the current long-press `contextMenu` already offers; the sheet makes them discoverable.
- Player settings use the same pattern: `Quality · Auto`, `Captions · Off`, `Playback speed · Normal`, `More`, `Cancel`.

### iPhone player controls

The selected [variant D specification](player-controls-spec.md) defines portrait and landscape controls, clean viewing, and the player-session touch lock. [#13](https://github.com/anzchy/SmartTubeIOS/issues/13) owns device and engine feasibility.

### Watch page
Order, taken from the official app (observed 2026-12-18): player (16:9, overlay controls, thin red progress line) → title (bold, up to 2 lines) → one meta line (`@channel · views · age · more`) → horizontally scrolling action row (channel avatar, inverted **Subscribe** pill, like/dislike pill, share, save) → rounded `surfaceContainer` comments preview card → recommended videos as full-bleed 16:9 cards with avatar and `···`. No equivalent of the official AI button is planned.

### Tab bar
Keep the system `TabView` (Home, Search, Library, Settings). Do not restyle `UITabBarAppearance` until the Settings hit-area bug (P01) has a device repro. Whether to go opaque is an open question below.

## 6. Interaction rules

- Press feedback on every card/row/chip (system `ButtonStyle`, not a bare `.onTapGesture`).
- One presentation for sign-in: `.sheet`. Never push a view that owns a `NavigationStack`.
- Destructive actions always confirm; the confirm names what is affected ("this device only").
- Loading: stable 16:9 box with `thumbPlaceholder`; a spinner is optional, the play glyph is not.

## 7. Where it lives in code

Code constants, not asset catalogs: the package is multi-platform and `project.pbxproj` must not be hand-edited (AGENTS.md).

```
SmartTubeIOS/Sources/SmartTubeIOS/DesignSystem/
  AppColor.swift        // dynamic colors (UIColor/NSColor trait providers) per table in §2
  AppMetrics.swift      // spacing, radius, minTouchTarget
  AppComponents.swift   // VideoCardButtonStyle, PrimaryPillButtonStyle, AppEmptyStateView, SectionChipBar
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

If B is adopted for all three, [`prototypes/journey-b.html`](prototypes/journey-b.html) redraws the full journey (J1–J5, S01–S20) in that direction, mirroring [`user-journey/index.html`](user-journey/index.html). Screens outside Home/Search/Settings in that file are extrapolated from B's principles, not compared against alternatives.

The prototypes use gradient thumbnails and a CSS-drawn tab bar; they say nothing about real cover art, Liquid Glass rendering, or Dynamic Type.

## 9. Open questions

1. Chip shape: 8 pt radius (prototype) vs full pill (current). The 8 pt radius was a reviewer recollection of YouTube, unverified.
2. Tab bar: stay system Liquid Glass, or opaque bottom bar. Decide after reproducing P01 on a device.
3. Default iPhone grid: 1 column (both reviewers) vs keeping 2.
4. CTA color: neutral pill (this doc) vs `accent` filled button (5.84:1 / 7.40:1 would also pass).
5. Avatar: needs an InnerTube field; until then initials.
