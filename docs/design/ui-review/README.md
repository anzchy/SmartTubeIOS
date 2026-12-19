# UI review: merged findings (Codex + Agy)

Two independent reviews of the user journey (light + dark screenshots + source):

- [codex-critique.md](codex-critique.md): Codex 0.178, read-only, web search on.
- [agy-critique.md](agy-critique.md): Agy (Gemini Neon High), read-only.

Both are raw outputs. Treat YouTube-specific claims as the reviewers' sources, not ours. Items tagged
*verified in code* were re-checked by hand against the source.

## Agreed by both (highest confidence)

1. **Video card has no clear tap affordance.** Cards use bare `.onTapGesture` (`BrowseView.swift:231,283,325`,
   `ShortsCardView.swift:65`), no pressed state, no visible `...` button, channel name is a hidden second tap
   target. *verified in code.* Fix: one `Button` for thumbnail+title with a pressed style; separate channel and `...`
   controls (44 pt).
2. **Dark thumbnails/placeholders vanish into the black background.** Placeholder ~`#1C1C1D` on `#000` = 1.23:1,
   Shorts ~1.15:1. Fix: `#0F0F0F` canvas, `#272727` placeholder + 1 pt border + play icon, failed state keeps an icon.
3. **Metadata (views) uses `.tertiary`** = ~2.2:1 dark, ~1.7:1 light. Use `textSecondary` (`#606060` / `#AAAAAA`).
4. **Shorts row is pinned outside the ScrollView, has no title.** Move into the scroll flow with a "Shorts" header.
5. **Settings hides the nav bar on iOS**, so content collides with the status bar (P02). *verified in code*
   (`SettingsView.swift:61-63`; comment says iOS and tvOS, only tvOS needs it).
6. **Search: Filter sits inside the field next to the clear button.** Move it outside as a 44x44 button; open the
   filter sheet at `.large`; move the floating `Reset` out of the bottom bar.
7. **Guest Home is an empty "Sign In" screen** while `Recommended` is one chip away. Default guests to Recommended.
8. **Chip strip re-centers on every selection** (`scrollTo(anchor: .center)`), so the target jumps away (P04).
9. **`Reset All Settings` and `Clear Watch History` have no confirmation.**
10. **Empty states** hug the screen edge (no horizontal padding) and differ between Home Subs and Library Subs.
11. **Visible Sections**: `Recommended` listed as Hidden but still shown on Home; "drag to reorder" with no handle.
12. **Excluded Channels**: `Edit` shown when the list is empty.
13. **P07 and P11 in the journey page are wrong** (Home thumbnails also spin; SponsorBlock values are plain
    secondary gray, not blue).
14. Palette direction: YouTube-style neutrals (`#0F0F0F`/`#212121`/`#272727`, text `#F1F1F1`/`#AAAAAA`, light
    `#FFFFFF`/`#F2F2F2`/`#0F0F0F`/`#606060`); keep neutral inverted chips; brand red only for media accents.

## Only one reviewer raised it

| Item | Who | Note |
|---|---|---|
| `PINKeypadView` digits inherit tint, keys low contrast | Agy | Code has no `.foregroundStyle` on the key label, so the tint inheritance is plausible. Screenshot check still pending. |
| `LibraryView` pushes `SignInView` via `NavigationLink`, but `SignInView` wraps its own `NavigationStack` | both (Agy stressed the rule violation) | *verified in code* (`LibraryView.swift:341`, `SignInView.swift:26`). Use the same `.sheet` as Home/Settings. |
| `Send Diagnostic Report` disabled but not visibly dimmed | Agy | Codex says only "explain why disabled". |
| Duplicate "RSS Feeds" title + two top icons | both | Restore nav bar items, one CTA. |
| `Visible Sections` / Settings regroup (Appearance / Feed Layout / Content) | Codex | SponsorBlock to sub-page: both. |
| Accent Color `Default` vs `Blue` look identical | both | |
| "Clear History" row separator misaligned | Agy | Small; check on device. |
| Tab bar hit-area root cause | neither proved it | Agy suspects `TabBarLiquidGlassConfigurator`; Codex says unproven. Needs a device repro. |

## Real disagreements

| Topic | Codex | Agy | Take |
|---|---|---|---|
| Tab bar | Keep system `TabView`, measure hit areas with Glass on/off first | Replace with opaque bottom bar | Measure first (Codex). Agy's fix changes the iOS 26 look, so decide after a repro. |
| iPhone grid | Try a 1-column card as an experiment, keep a density option | Make 1-column the default | Reasonable default; keep the 2-column setting. |
| Chip shape | Keep the pill | `8 pt` radius, from memory, unverified | Keep the pill; YouTube's current chip radius is unverified. |
| Primary CTA colour | `ActionFill` blue (`#005FCC`) with white text | Inverted neutral pill (`#0F0F0F`/`#F1F1F1`) or `#065FD4` | Either passes AA; neutral pill matches the chip language. |
| Colours as assets vs code | `.xcassets` in the Swift package | Code constants (`UIColor` dynamic) | Code constants: no `.pbxproj` edits and works on all platforms (see AGENTS.md rules). |
| Accent contrast numbers | `#0088FF` on white = 3.52:1 (sampled from screenshot) | `#007AFF` on white = 4.02:1 (system value) | Both sensible, different samples. Either way below 4.5:1. |

## Caveats

- Both noted the simulator thumbnails never loaded, so the real-cover appearance is not reviewed.
- YouTube nav changed in autumn 2026 (Subscriptions moving to Home); several layout claims are marked
  "from memory, unverified" by the reviewers. Re-check before copying exact dimensions.
- No signed-in, player, iPad, landscape or large-text states were reviewed.
