# iPhone player controls · variant D

Status: selected interaction design and browser prototype. [#13](https://github.com/anzchy/SmartTubeIOS/issues/13) owns device feasibility and the implementation scope decision. The [interactive prototype](prototypes/player-controls-variants-prototype.html) opens on D. The [user journey](user-journey/index.html#J6) and [redrawn journey](prototypes/journey-b.html#S23) walk through the same states.

## Visible controls

| Orientation | Layout |
| --- | --- |
| Portrait | Title and channel directly above the video. Below the video, rearward seek, play or pause when applicable, and forward seek are symmetric about the center. The second row reads **返回 · CC · 横屏 · …**. Rearward seek aligns with CC. Forward seek aligns with 横屏. The orientation button stays on one line. |
| Landscape | Title and channel at top left. **返回列表** is outlined and **↙ 竖屏** has a filled background at top right. The right rail shows explicit negative and positive seek values, play or pause when applicable, then CC and the closed lock. **…** sits at the bottom of the rail, horizontally aligned with the prototype's progress bar. |

The prototype illustrates a 10-second rewind and 30-second advance. Preserve existing seek preferences in production and use the configured values in labels. **…** opens app playback settings. CC toggles captions when supported. Round neutral controls and white icons distinguish transport from navigation. Keep touch targets at least 44 × 44 pt on iOS with spacing between adjacent controls. Check the real scrubber edge and the system gesture area independently of the visual alignment.

The browser demo can show or hide its simulated embedded controls explicitly. In D, it draws one play/pause action when the simulated embedded controls are visible. Treat that as a presentation goal and verify capability per engine. Do not assume native code can observe YouTube's internal control visibility.

## Landscape playback states

| State | What the viewer sees | What the viewer can do |
| --- | --- | --- |
| Controls visible | Video, title and navigation at the top, and the right rail. | Use playback controls, open settings, change orientation, or enable the touch lock below CC. Tap the unobstructed video area to hide the controls. |
| Clean viewing | Only the video presentation. Top navigation, right rail, progress UI, and the old collapse handle are absent. Captions already enabled can remain as part of video playback. | Tap the video area to reveal the full set of controls. While playing, about three seconds of inactivity returns to clean viewing. Keep controls available while paused, while the settings sheet is open, or while keyboard focus is on a player control. |
| Touch locked | Video with only a centered open-lock button. | Tap the centered lock to restore the controls. Other taps, double taps, presses, scrubbing, and playback gestures do not invoke player actions or reveal controls. Keep playback state and position continuous through lock and unlock. Enabling the lock while paused preserves the paused state. |

The touch lock is local to the player session. It prevents accidental interaction with the player while the device is in a pocket. System lock, screen-off playback, and background audio are separate capabilities. The entry is the closed lock below CC in landscape. The centered unlock has a distinct open-lock icon and an accessible name.

## Engine boundary and device acceptance

- Run the spike on both native `PlayerView` and default `TOSPlayerView` / WKWebView. Record which rows of the state table can be delivered on each path. The browser prototype uses a still image and simulated playback state.
- In the TOS path, keep app overlays, controls, and the touch-lock interaction outside prohibited embedded-player coverage. The browser's centered unlock and simulated suppression of YouTube controls describe the intended experience. Verify a supported approach before promising the same result for TOS. If the embed cannot support it, record the limitation and leave that feature unavailable on TOS until a supported design is agreed. [YouTube embedded player requirements](https://developers.google.com/youtube/terms/required-minimum-functionality#overlays-and-frames)
- Recorded result for `TOSPlayerView`: the embed offers **no touch lock** (a lock would disable YouTube's own controls), no app cover while it starts (the web view's own black background is used), no popover menus (More and speed open a sheet), and app swipes start only outside the embed's rectangle. The landscape band answers only real input: a tap on the black band, or a tap the embed reports as user-initiated; the iframe script's own hide timer is ignored. Comments and Chapters are disabled with a hint while Landscape Always Play is on.
- Measure the actual IFrame viewport and safe-area clearance. Observe embedded controls independently from app controls and confirm the interaction does not double-trigger play or seek.
- On iPhone, play a video, wait for controls to hide, and tap once to reveal them. Lock while playing, exercise taps, double taps, scrubbing, and gestures away from the lock, then unlock. Verify playback continues and verify that locking while paused does not start it.
- Switch between portrait and landscape and verify that the active session, position, and play/pause state are preserved. Test on a small and a standard iPhone, with captions available and unavailable.
- With VoiceOver and large text, verify that hidden controls leave the focus order, the centered unlock is the only player action in the locked state, and navigation and settings regain focus once unlocked. Test for accidental opens of **…** during scrubbing.

SponsorBlock timeline rendering, a broader watch-page redesign, and the tab bar's appearance are separate decisions. The spike may record feasibility for those concepts without carrying their older mockups into D. Tab-bar investigation remains in [#12](https://github.com/anzchy/SmartTubeIOS/issues/12).
