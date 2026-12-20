# Spike #12: tab-bar hit area (P01) and glass vs opaque

Status: simulator part done (2026-12-19); real-device part open. Decision: **keep the current tab bar.** No fix is
warranted on the evidence so far.

## The report

In the simulator, a synthetic click on the tab bar's icon row in Settings opened the Accent Color pop-up menu
underneath, while the label row worked. Reviewers disagreed on the cause:

- One blamed `TabBarLiquidGlassConfigurator`, which writes a new `UITabBarAppearance` on every update.
- The other said the source does not prove that.

## What the code does

`TabBarLiquidGlassConfigurator.updateUIView` (`SmartTubeIOS/Sources/SmartTubeIOS/Views/TabBarLiquidGlassConfigurator.swift:27-40`) runs whenever SwiftUI
updates the configurator. Each call schedules a lookup on the next main-queue tick. If it finds the live `UITabBar`,
it assigns a fresh `UITabBarAppearance` to `standardAppearance` and `scrollEdgeAppearance`:

- `configureWithOpaqueBackground()` when **Disable Liquid Glass** is on;
- `configureWithDefaultBackground()` otherwise.

The app itself makes no frame, gesture or `isUserInteractionEnabled` changes to the bar. Whether UIKit's response
to repeated appearance writes affects the floating bar's hit testing cannot be read from the source, so the cause
of the reported tap is **unverified**. Re-assigning appearances on every update is wasteful either way.

## Simulator probe (iPhone 17, iOS 26.2)

**Setup:** a throwaway XCUITest, not committed, did this for each case:

1. Open Settings and scroll the form one swipe, so that form rows sit under the tab bar.
2. Tap the upper third of a tab button: the icon row, at `frame.minY + 0.3 × height`.
3. Record whether that tab became selected, or whether Settings opened a page or menu instead.

It ran with Liquid Glass on and with **Disable Liquid Glass** on.

| Bar | Home icon row | Search icon row | Library icon row |
|---|---|---|---|
| Liquid Glass | tab selected, nothing underneath opened | selected | selected |
| Opaque (Disable Liquid Glass) | selected | selected | selected |

- The tab buttons measured 54 pt tall at y = 795 pt in both modes. No mini player was showing (nothing playing).
- The probe did not record which Settings row sat under each tap point, only that the tab switched and no page or
  menu opened.
- **Result: not reproducible in the simulator,** for the current Settings layout and these synthetic tap points.
- One caveat: the original symptom involved the Accent Color pop-up menu, which no longer exists; #11 replaced it
  with a pushed list. Other pop-up pickers (Theme, Watch History) remain on the Settings root. The probe checked for
  both a pushed page and an opened menu, and saw neither.

## Still open (needs a real iPhone on iOS 26)

Run each of these with Liquid Glass on and off, with Reduce Transparency, and with and without the mini player:

- **Real-finger taps** on the icon row, paired with taps on the label row, over scrolled content whose actionable
  element under the bar is known: Settings rows, Home cards and the Library list. For each tap, record the element
  underneath and which control received it.
- **Bottom safe area:**
  - the last rows of Settings, Home and Library scroll clear of the bar;
  - with the mini player showing, the bar has a distinct boundary.
- **Content showing through the bar:**
  - Liquid Glass is translucent by design;
  - with Reduce Transparency or Disable Liquid Glass on, list content must not show through.

If a real device shows touches passing through, isolate the cause before fixing it:

1. **Configurator:** bypassing it would also change the bar's look (opaque mode comes from its writes), so instead
   compare a debug build that applies the same appearance **once** per live `UITabBar` against the current repeated
   writes, with the same glass setting and mini-player state. If the one-shot build fixes it, set the appearance only
   when `disableLiquidGlass` changes.
2. **Mini player:** separately, repeat with and without the mini player, with the configurator unchanged.
3. **System bar:** attribute it to the iOS floating bar only if a stock `TabView` with no configurator, over the
   same scrolled content, reproduces it. Otherwise keep the cause unverified.

Open a separate follow-up issue then; per this epic, the tab bar stays as it is.

## Variant B (opaque bar with a distinct mini-player boundary)

Deferred to the real-device comparison; this epic keeps the current tab bar.

- Disable Liquid Glass already gives users an opaque bar (it is off by default), and the probe found no hit-area
  difference between the two.
- The probe never ran with the mini player showing. The TOS mini player (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Player/TOSMiniPlayerView.swift`)
  uses `.regularMaterial` with no divider, and the AVPlayer mini player has only a top `Divider()`, so neither has a
  distinct boundary against the bar today.
- To decide, build a device-only candidate: native tabs, an opaque bar, and an explicit mini-player boundary (for
  example, a hairline plus an opaque mini-player background). Compare it with the current bar for real-finger taps,
  content showing through, and last-row clearance.
