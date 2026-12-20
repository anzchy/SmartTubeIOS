# Spike #13: watch-page and player-sheet scope

Status: code survey done (2026-12-19). Device captures are open, because the simulator player renders black.
Decision: **keep both existing players in this epic.** A watch-page redesign needs its own scope decision, with the
per-engine limits below. Paths are relative to `SmartTubeIOS/Sources/SmartTubeIOS/`.

## How the engine is chosen and presented

- **Engine choice:** `PlayerRouter.open` (`PlayerRouter.swift:40-48`).
  - On iOS it uses the TOS (IFrame) player unless the video is marked for fallback; otherwise it uses `PlayerView` (AVPlayer).
  - It stops the other engine first, so the two never run together.
- **Fallback to AVPlayer** happens only on `.signInRequired` (`RootView.swift:302-317`). Other embed errors are logged, and the user closes the player and taps again. In practice iOS is TOS-only.
- **Presentation:** both stores use the same states: `hidden`, `miniPlayer` and `fullScreen` (`TOSPlayerStateStore.swift:32-35`, `PlayerStateStore.swift:55-58`).
  - Full screen is a `landscapePlayerCover`.
  - The mini players are `MiniPlayerView` and `TOSMiniPlayerView` (`RootView.swift:262-282`).
- **Rotation keeps the same player instance.**
  - The cover is one hosting controller that allows every orientation except upside-down (`LandscapeFullScreenCover.swift:30-58`).
  - The WKWebView belongs to `TOSPlayerStateStore.vm` and survives minimize.
  - So a portrait page with content below the video and a landscape full screen would be one view with two layouts, not two players.

## What exists today

Neither engine has a scrolling watch page. Both are a full-screen video with overlays on top.

| Proposed element | PlayerView (AVPlayer) | TOSPlayerView (IFrame) |
|---|---|---|
| Title | overlay top bar | none |
| Channel / subscribe | channel button, no subscribe | none |
| Views, date | none | none |
| Description | overlay, from the ··· menu | none |
| Action row (like, share, save, download) | inside the ··· menu only | inside the ··· menu only, no download |
| Comments card | overlay | overlay |
| Recommended list | data only (next video) | `relatedVideos` drives next/swipe only |
| Chapters | progress-bar ticks, previous/next | chapters overlay, no ticks |
| SponsorBlock | timeline markers + skip toast | skip/undo toasts, report; no timeline markers |
| Controls (S23/S24) | fully custom, auto-hide | YouTube's own controls (`controls=1`) plus a SwiftUI layer: back, speed, ···, lock, seek, previous/next |
| Settings panel (S25) | quality, speed, captions, audio track | speed only (JS `playbackRate`); quality and captions only in YouTube's gear menu |
| ··· video menu (S21) | overlay menu | SwiftUI `Menu` |

## Feasibility per engine

- **Content below the player:** title, meta, channel/subscribe, action row, comments card and recommended list.
  - Feasible in both engines: this is SwiftUI plus InnerTube data, and the TOS view model already fetches the next-info.
  - **Cost:** the cover becomes a portrait page with a 16:9 player, plus new data wiring for views/date and for subscribe.
- **Download:** AVPlayer only. It is intentionally absent from the TOS player, which exists for Terms of Service compliance.
- **S23/S24 custom controls and the SponsorBlock timeline:**
  - **AVPlayer:** they exist today.
  - **TOS:** blocked while `controls=1` is used, because YouTube draws the scrubber inside a cross-origin iframe.
    - The workable path is `controls=0` with a fully custom overlay; the code already mentions that fork (`TOSPlayerView.swift:645-652`).
    - The web bridge already provides seek, rate, play/pause and mute, plus `tick`, `stateChange`, `ready` and `surfaceTap` events. That is enough for a custom scrubber with segment markers.
- **S25 settings panel:**
  - **AVPlayer:** all four controls work.
  - **TOS speed:** works.
  - **TOS quality:** there is no supported API (the IFrame quality setter does nothing).
  - **TOS captions:** unverified (`cc_load_policy`).
  - **TOS audio track:** no API.
  - So on TOS, S25 can only be partial, or has to defer to YouTube's gear menu.
- **S21 ··· menu:** feasible in both. It is SwiftUI on top of the video, so it can move into an action row or a sheet.

## Still open (needs a real device)

Capture both engines in portrait and full-screen landscape. The simulator cannot decode VP9/AV1 and the embed
renders black there. Then:

- confirm that rotation keeps the playing instance (the expected answer is yes, from the code above);
- record the TOS gear-menu options YouTube actually offers on iOS.

## Decision

The tab bar/player variant B keeps the existing players; this epic changes neither. A later watch-page project should:

1. Start with the AVPlayer engine, where every proposed element is feasible.
2. Build the TOS version on `controls=0` with a custom overlay, and accept that quality and audio-track selection
   stay unavailable there.
