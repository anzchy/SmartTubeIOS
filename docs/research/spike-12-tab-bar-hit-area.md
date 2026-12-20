# Spike #12: tab-bar hit area (P01) and glass vs opaque

Status: simulator part done (2026-12-19); real-device part open. Decision: **keep the current tab bar.** No fix is
warranted on the evidence so far.

## The report

In the simulator, a synthetic click on the tab bar's icon row in Settings opened the Accent Color pop-up menu
underneath, while the label row worked. Reviewers disagreed on the cause:

- One blamed `TabBarLiquidGlassConfigurator`, which writes a new `UITabBarAppearance` on every update.
- The other said the source does not prove that.

## What the code does

`TabBarLiquidGlassConfigurator.updateUIView` runs on every SwiftUI update of `MainTabView`. Each time, it
schedules (on the next main-queue tick) a fresh `UITabBarAppearance` and assigns it to `standardAppearance` and
`scrollEdgeAppearance` on the live `UITabBar`:

- `configureWithOpaqueBackground()` when **Disable Liquid Glass** is on;
- `configureWithDefaultBackground()` otherwise.

These assignments restyle the bar's background. They don't change its frame or hit testing, and nothing in the
configurator touches gesture recognizers or `isUserInteractionEnabled`. Re-assigning appearances on every update
is wasteful, but that alone doesn't explain touches passing through to the content.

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

- The tab buttons measured 54 pt tall at y = 795 pt in both modes.
- **Result: not reproducible in the simulator.** One caveat: the original symptom involved the Accent Color pop-up menu, which no longer exists. #11 replaced it with a pushed list, so a row under the bar now pushes a page instead of opening a menu. The probe would have caught that push as well, and none happened.

## Still open (needs a real iPhone on iOS 26)

Run each of these with Liquid Glass on and off, with Reduce Transparency, and with and without the mini player:

- **Real-finger taps** on the icon row over scrolled content: Settings, Home cards and the Library list.
- **Bottom safe area:**
  - the last rows of Settings, Home and Library scroll clear of the bar;
  - with the mini player showing, the bar has a distinct boundary.
- **Content showing through the bar:**
  - Liquid Glass is translucent by design;
  - with Reduce Transparency or Disable Liquid Glass on, list content must not show through.

If a real device shows touches passing through, the next step is:

1. Set the appearance only when `disableLiquidGlass` changes, not on every update.
2. Re-test with the mini player overlay disabled, to tell the configurator's role apart from the overlay's.

Open a separate follow-up issue then; per this epic, the tab bar stays as it is.

## Variant B (opaque bar with a distinct mini-player boundary)

Not adopted. Disable Liquid Glass already gives users an opaque bar, and the probe found no hit-area difference
between the two. Revisit only if real-device results show a benefit.
