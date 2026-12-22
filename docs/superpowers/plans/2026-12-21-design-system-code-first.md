# Plan: one SmartTube design system, code first

Date: 2026-12-21 · Issue: [#35](https://github.com/anzchy/SmartTubeIOS/issues/35) · Decision: [ADR 0010](../../adr/0010-design-system-code-first.md) · Scope: iOS/iPadOS only (tvOS paths untouched)

## Goal

Every colour, spacing, radius, opacity, type style, SF Symbol and button style comes from
`SmartTubeIOS/Sources/SmartTubeIOS/DesignSystem/`. Lint stops new hard-coded values. A gallery and
tests show the whole system at once. Figma is generated from the code so the maintainer can edit
visually, and those edits come back as pull requests.

## Where we are (measured 2026-12-21, outside `DesignSystem/`)

| Kind | Count | Heaviest files |
| --- | --- | --- |
| Raw colours (`Color.red`, `Color(red:…)`, `UIColor(…)`) | 70 | `PlayerView+Overlays` 15, `SponsorBlockColors` 9, `PlayerView+PickerOverlays` 6 |
| Literal corner radii | 55 | `PlayerView+Overlays` 15, `PlayerView+PickerOverlays` 6, `VideoCardView` 5 |
| Literal opacities | 137 | `PlayerView+ControlElements` 22, `PlayerView+Overlays` 15, `PlayerView+AuxViews` 13 |
| Literal font sizes | 55 | `PlayerView+ControlElements` 15, `TOSPlayerView` 5 |
| `systemName:` strings | 27 | `SettingsView` 5 |

Already in place:
- `AppPalette`/`AppColor` (light and dark tokens);
- `AppMetrics` (spacing, radius, touch target, press feedback);
- `VideoCardButtonStyle`, `PrimaryPillButtonStyle`, `AppEmptyStateView`;
- `WCAG.swift` with `DesignSystemContrastTests`;
- SwiftLint custom rules with a committed baseline;
- `docs/design/smarttube-ios-design-style.md`, now the single, current design document (player controls folded in as §11; research archived under `docs/design/research/`).

Outside the system:
- `AppSymbol` (in `Views/ViewHelpers.swift`);
- `PlayerDMetrics` and `TOSDMetrics` (in the player files);
- `SponsorBlockColors`.

There are no typography tokens and no component gallery. The app icon is a plain `AppIcon.appiconset`.

## Target shape

```
DesignSystem/
  Tokens/
    Primitives.swift      raw palette (red600 = 0xCC0000 …), never used by views
    AppColor.swift        semantic colours (canvas, textPrimary, accent, destructive, mediaAccent …)
    AppMetrics.swift      spacing, radius, size, opacity, border, motion
    AppTypography.swift   Dynamic Type based text styles (title, body, caption, controlLabel …)
    AppSymbol.swift       every SF Symbol name (moved from ViewHelpers)
  Components/
    Buttons.swift         ButtonStyles: primaryPill, secondaryPill, videoCard, playerCircle, playerCapsule, railIcon
    EmptyState.swift, Chips.swift, …
    PlayerTokens.swift    component tokens for both players (was PlayerDMetrics / TOSDMetrics)
  Accessibility/WCAG.swift
  Gallery/DesignSystemGallery.swift   DEBUG only
```

Rules:
- Views use semantic or component tokens only. Primitives are referenced only inside `DesignSystem/`.
- Every colour has light and dark values. Text and icon pairs are tested for contrast (4.5:1 for text, 3:1 for icons and large text).
- Type uses Dynamic Type text styles. Fixed sizes are allowed only inside `DesignSystem/`, each with a reason.
- One component per concept. Prefer `ButtonStyle`/`LabelStyle` over bespoke button views.
- Shared code stays shared. iOS-only appearance goes behind `#if os(iOS)`, and tvOS keeps its current look.

## Phases (one PR each, Conventional Commits with the task ID, `just ci` green)

### P0 · Decision and plan (this PR)
- ADR 0010, this plan, ADR index.
- Done when: merged.

### P1 · Consolidate (no visual change)
- Move `AppSymbol` to `DesignSystem/Tokens/AppSymbol.swift`. Move `PlayerDMetrics` and `TOSDMetrics` into `PlayerTokens.swift`, keeping their names as typealiases so call sites don't churn.
- Split `AppPalette` into `Primitives` plus semantic `AppColor`. Add `mediaAccent` (red for media only), and keep `brandRed` as an alias.
- Fold `SponsorBlockColors` into component tokens.
- Done when: build passes; unit and contrast tests pass; UI smoke plan passes; player screenshots are pixel-identical before and after (same simulator, same video frame).

### P2 · Fill the gaps (no visual change)
- Add `AppTypography`, `AppMetrics.Opacity`, a full `AppMetrics.Radius` scale and `AppMetrics.Size`, each derived from the values actually in use.
- Migrate literals area by area, one PR each:
  1. native player (`PlayerView+*`)
  2. embed player (`TOSPlayerView*`)
  3. Home, Browse and Search
  4. Settings and Common
- Done when: per area, the five literal counts above are 0 or documented, and before/after screenshots of that area match.

### P3 · Guardrails
- SwiftLint custom rules, with `DesignSystem/` excluded:
  - `no_raw_color`
  - `no_literal_corner_radius`
  - `no_literal_opacity`
  - `no_literal_font_size`
  - `no_raw_system_symbol`
- Land the rules as errors with the remaining hits in `.swiftlint.baseline`, so new code is blocked and old code is cleared by P2.
- Extend `DesignSystemContrastTests` to every text-on-fill pair, including player controls on the dark player background.
- Done when: a deliberately hard-coded colour fails `just lint`, and the baseline only shrinks from here.

### P4 · Gallery and visual checks
- `DesignSystemGallery` (DEBUG only, opened with launch argument `--design-gallery`) shows the following, in light, dark and an accessibility text size:
  - every colour with its contrast;
  - the type scale;
  - spacing and radii;
  - every symbol;
  - every button style in normal, pressed and disabled states;
  - the player controls.
- A UI test opens it and attaches screenshots for each appearance. Comparing them in review is the visual check; automated pixel diffing is an open decision (below).
- Done when: the gallery covers every public token and component, and its UI test passes on the iPhone 17 simulator.

### P5 · Figma mirror
- Prerequisite: the Figma MCP server is authenticated (plugin installed 2026-12-21; needs `/mcp` sign-in in a new session).
- Use the `figma-generate-library` and `figma-swiftui` skills to build:
  - colour Variables with Light and Dark modes;
  - number Variables for spacing and radius;
  - text styles;
  - components with variants for each button style and the player controls;
  - a gallery page that matches P4.
- Add Code Connect mappings to the SwiftUI components.
- Write `docs/how-to/design-system.md` with the round trip:
  1. edit in Figma;
  2. ask an agent to read the change;
  3. the agent opens a PR against the Swift tokens;
  4. the mirror is regenerated after merge.
- Done when: changing one colour Variable in Figma becomes a PR that changes the Swift token, with the contrast tests passing.

### P6 · App icon (optional)
- Move to an Icon Composer `.icon` source (layered, Liquid Glass) for the iOS app and extensions. Optionally use faber to compile it and to run its HIG and hard-coded-colour checks.
- Done when: the icon builds for every iOS size, in light, dark and tinted.

## Definition of done for every phase
- `just ci` passes.
- Affected UI tests pass on the simulator, with screenshots attached to the PR.
- Codex and agy audits, at most 2 rounds.
- `docs/design/smarttube-ios-design-style.md` reflects the shipped state, updated in the same PR as the code.

## Open decisions
1. **Pixel-diff snapshots.** Option one is the `swift-snapshot-testing` package, which would be the first third-party test dependency. Option two is a small in-house `ImageRenderer` comparison. Decide before P4.
2. **Separate SPM target for `DesignSystem`.** This gives clearer boundaries but means a Package.swift change and import churn. Revisit after P2.
3. **Brand red on small white text.** It is 3.96:1, below 4.5:1 (PR #33 audit). The LIVE badge already avoids it with `liveBadge` (`#CC0000`, 5.89:1), and the player's Unlock is no longer red (#34). Decide whether any other small text needs a red fill in P1 when `mediaAccent` is defined.
4. ~~The maintainer's uncommitted edits to `smarttube-ios-design-style.md`~~: folded in with P0 (2026-12-21).
