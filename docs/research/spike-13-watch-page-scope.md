# Spike #13: watch-page and player-sheet scope

Status: code survey done (2026-12-19). Device captures are open, because the simulator player renders black.
Decision: **keep both existing players in this epic.** A watch-page redesign needs its own scope decision, with the
per-engine limits below. Paths are relative to `SmartTubeIOS/Sources/SmartTubeIOS/`. Screen IDs (S18, S21–S25)
refer to the [retired B-direction prototype](https://github.com/anzchy/SmartTubeIOS/blob/3e72cc5c48acfff655bc5364b216b33de3529f36/docs/design/prototypes/journey-b.html), not to the current
user-journey page, which reuses some IDs for different screens. Scope is iOS; macOS and tvOS route players separately and are
out of scope.

## How the engine is chosen and presented

- **Engine choice:** `PlayerRouter.open` (`PlayerRouter.swift:40-48`).
  - On iOS it uses the TOS (IFrame) player when `SettingsStore.useTOSPlayerOnIOS` is true, unless the video is
    marked for fallback; otherwise it uses `PlayerView` (AVPlayer).
  - `useTOSPlayerOnIOS` defaults to true and has no user-facing toggle. The launch argument
    `--uitesting-disable-tos-player-on-ios` turns it off (`Services/SettingsStore.swift:98-100`); that is how the
    AVPlayer UI tests run.
  - It asks the other engine to stop before switching (the TOS pause is asynchronous, inside the web view).
  - One entry point bypasses the router: in builds with `ENABLE_DOWNLOADS`, a Downloads row calls
    `playerState.play` directly (`Views/Common/DownloadsView.swift:51`).
- **Fallback to AVPlayer** happens only on `.signInRequired` (`Views/RootView.swift:302-317`): that path calls
  `markFallback` and reopens the video in `PlayerView`.
  - Other embed errors are logged and the player stays on TOS. To retry, the user has to close the player fully, not
    minimize it: re-opening a minimized TOS video re-expands the same session (`TOSPlayerStateStore.swift:162-165`).
  - (The comment on `fallbackVideoId` in `TOSPlayerStateStore.swift:45-47` still describes the older
    embeddingDisabled/notFound fallback; the code no longer does that.)
  - In practice, production iOS plays almost everything on TOS.
- **Presentation:** both stores use the same states: `hidden`, `miniPlayer` and `fullScreen`
  (`TOSPlayerStateStore.swift:32-35`, `PlayerStateStore.swift:55-58`).
  - Full screen is a `landscapePlayerCover`.
  - The mini players are `MiniPlayerView` and `TOSMiniPlayerView` (`Views/RootView.swift:262-282`).
- **Rotation is expected to keep the same player instance** (from the code; not yet confirmed on a device).
  - The cover is one `LandscapeAwareHostingController`. It allows every orientation except upside-down only while
    `OrientationManager.shared.playerIsActive` is true, and portrait otherwise
    (`Views/LandscapeFullScreenCover.swift:35-40`).
  - The presenter does not re-present when the item is unchanged (`Views/LandscapeFullScreenCover.swift:179-181`).
  - The players live in the stores, not in the views: `PlayerStateStore.vm` and its `playerHostView` live for the
    app's lifetime (`PlayerStateStore.swift:94-108`); `TOSPlayerStateStore.vm` owns the WKWebView and survives
    minimize (`TOSPlayerStateStore.swift:50-57`).
  - So a portrait page with content below the video and a landscape full screen could be one view with two layouts,
    not two players.

## What exists today

Neither engine has a scrolling watch page (S18). Both are a full-screen video with overlays on top.

| Proposed element | PlayerView (AVPlayer) | TOSPlayerView (IFrame) |
|---|---|---|
| Title | overlay top bar | no app-owned title; the embed draws YouTube's own title/channel row (`Views/Player/TOSPlayerView.swift:561-563` places the app's buttons to avoid it) |
| Channel / subscribe | channel button, no subscribe | no app-owned channel or subscribe |
| Views, date | none | none |
| Description | overlay, from the ··· menu | none |
| Like / dislike | ··· menu, signed in | ··· menu, signed in |
| Share | ··· menu | ··· menu |
| Save (Watch Later) | not in the player; exists on the video card's ··· sheet | same |
| Download | ··· menu, only in builds with `ENABLE_DOWNLOADS` (`Views/Player/PlayerView+Overlays.swift:592`); not in S18 | none |
| Comments card | overlay | overlay |
| Recommended list | data only (next video) | `relatedVideos` drives next/swipe only |
| Chapters | progress-bar ticks, previous/next | chapters overlay, no ticks |
| SponsorBlock | timeline markers + skip toast | skip/undo toasts, report; no timeline markers |
| Controls | fully custom; the whole control layer, scrubber included, auto-hides | YouTube's own controls (`controls=1`) plus a SwiftUI layer: back, speed, ···, lock, seek, previous/next |

## Feasibility per screen

- **S18 content below the player** (title, meta, channel/subscribe, action row, comments card, recommended list):
  - Feasible in both engines: it is SwiftUI plus InnerTube data, and the TOS view model already fetches the
    next-info.
  - **Cost:** the cover becomes a portrait page with a 16:9 player, plus new data wiring:
    - `fetchNextInfo` returns only related videos, like status and chapters (`../SmartTubeIOSCore/InnerTubeAPI+Social.swift:171`).
      The opened `Video` (kept by both stores) often already carries view count and date from the card; use those
      when present and show nothing when absent. The description needs another fetch on TOS, which never calls
      `fetchPlayerInfo`. The prototype's like and comment totals have no data source yet; the comments card itself
      can reuse the existing comments loading.
    - There is no account subscribe/unsubscribe endpoint in `InnerTubeAPI`; today only guests can follow channels,
      locally. A Subscribe button needs a new endpoint, or a local follow for guests only.
  - **Action row:** Like/Dislike and Share move out of the ··· menus (both engines). Save to Watch Later is existing
    video-card behaviour that needs wiring into the row. Download stays an AVPlayer-only extra behind
    `ENABLE_DOWNLOADS`.
- **S21 video ··· sheet:** already built in #8 as the card's bottom sheet. It belongs to the video card, so it is
  the same for both engines. Its actions are conditional (`../SmartTubeIOSCore/VideoActionPolicy.swift:77-92`):
  they depend on sign-in, the playlist being shown, playability and build flags. Watch Later becomes "Remove from
  Watch Later" only on cards inside the Watch Later playlist, and the channel action is labelled "Don't Recommend
  Channel". An S18 Save row must follow the same sign-in rule and decide how it shows an already-saved video.
- **S22 portrait settings sheet** (Quality, Captions, Playback speed, More) and **S25 landscape settings panel**
  (Quality, Playback speed, Captions, SponsorBlock, More):
  - **AVPlayer:** quality, speed, captions and audio-track pickers exist today as separate overlays. On iOS, quality
    and speed open from the quick-access row below the scrubber (`player.quickAccessRow`); their ··· menu rows are
    tvOS-only. S22/S25 would regroup them into one sheet.
  - **SponsorBlock:** S25 has its own row; S22 puts it under More. The settings are shared (`SettingsStore`), so
    either entry can open the same page in both engines.
  - **TOS speed:** works (`setPlaybackRate`, `Views/Player/TOSPlayerViewModel.swift:599`).
  - **TOS quality:** there is no supported IFrame API to set it; it stays in YouTube's gear menu.
  - **TOS captions:** no live caption switch. The embed URL doesn't send `cc_load_policy` today; it is only a
    possible load-time default. Live changes stay in YouTube's gear menu.
  - **TOS audio track:** no API.
  - So on TOS, only a partial S22 sheet outside the video is feasible (speed + More, with SponsorBlock under More);
    S25 over the video is blocked (see the overlay rule below), and the rest defers to YouTube's gear menu.
- **S23/S24 landscape controls:**
  - **AVPlayer:** what exists, what is a layout change, and what is missing:
    - Exists: auto-hide, play/pause, previous/next, chapter ticks, SponsorBlock markers, captions that stay visible
      when controls hide (`Views/Player/PlayerView+Lifecycle.swift:280-294`), the title and channel row
      (`Views/Player/PlayerView+ControlElements.swift:81`), and leaving full screen.
    - Layout change: S23 keeps a thin progress line when controls hide (today the scrubber hides with the controls);
      S24 moves captions and settings into the top-right cluster.
    - Missing: S24's bottom action strip (like, comments, share), the Up Next preview, and the autoplay switch.
      Casting exists as AirPlay.
  - **TOS:** with `controls=1`, YouTube's own controls own the centre buttons, the scrubber and the gear menu, so
    S23/S24 cannot be drawn over them. A custom layout would need `controls=0`, and that is **not established**:
    - The bridge runs JavaScript inside the embed. Commands: play, pause, seek, rate. Events: `tick`, `stateChange`,
      `ready`, `surfaceTap`, mute changes. There is no mute command.
    - `surfaceTap` reads YouTube's own controls DOM (`player-control-overlay`, `movie_player` in
      `Views/Player/TOSPlayerSurfaceTapScript.swift`), so it would need rework without YouTube's controls.
    - YouTube's embedded-player rules prohibit placing elements in front of any part of the embed, even with its
      stock controls hidden
      ([required minimum functionality](https://developers.google.com/youtube/terms/required-minimum-functionality#overlays-and-frames)).
      As written, that **blocks the in-player S23–S25 designs on TOS**, including an S25 panel over the video. TOS
      settings have to live outside the embed (for example, a sheet on the S18 page below the player).
    - The current SwiftUI layer over the embed (back, speed, ···, lock, seek, previous/next, SponsorBlock toasts,
      comments and chapters overlays) should be checked against the same rule;
      that is a follow-up outside this spike.

## Still open (needs a real device)

Capture both engines in portrait and full-screen landscape. The simulator cannot decode VP9/AV1 and the embed
renders black there.

- **Opening each engine:**
  - TOS is the default on iOS; any public, embeddable video works.
  - For AVPlayer, launch a debug build with `--uitesting-disable-tos-player-on-ios`.
  - Record which engine each capture shows.
- **Rotation:** confirm the same playback continues portrait → landscape → portrait, for both engines. Position
  alone is indirect evidence (the app can restore it), so also log the `AVPlayer` / `WKWebView` object identities and
  any reload events before and after each rotation.
- **TOS chrome:** record where YouTube draws its title/channel row and which options its gear menu offers on iOS.

## Decision

Variant B keeps the existing players; this epic changes neither. A later watch-page project should:

1. Build the S18 page below the player as one SwiftUI view shared by both engines, and ship it on TOS first,
   because TOS is what iOS users get by default (ADR-0006). This includes the new data wiring above.
2. Add the S22 sheet, outside the video, with what each engine supports: on TOS, speed and More (SponsorBlock
   under More), with quality and captions left to YouTube's gear menu; on AVPlayer, all rows.
3. Treat the S23–S25 landscape designs as a separate decision. On AVPlayer they are SwiftUI work over what exists,
   but that engine only reaches most iOS users through the sign-in fallback. On TOS they are blocked by the
   embedded-player overlay rule.
