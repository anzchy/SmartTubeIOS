# Official YouTube iOS — observed reference

Source: first-hand observation of the official YouTube iOS app, mirrored via iPhone Mirroring on 2026-12-18
(~15:10–15:30 local), **light mode, Chinese UI, signed-in account**. About 87 frames were captured while the
owner browsed Home, Subscriptions, You, a watch page, comments, a channel page and an ad. Screenshots are kept
locally (they contain account data) and are **not** in this repo.

What this is not: dark mode was not captured; Search, Shorts and Create (+) were not reached; the app version is
unknown; YouTube serves layout experiments in batches, so another account may differ. Treat each point as "seen
on one account on this day".

## Observed

### Global
- **Bottom bar, 5 items:** Home · Shorts · `+` · Subscriptions · You (account avatar). Icon above a short text label; the selected tab uses a **filled** icon, others outlined. Opaque white background with a hairline top border. Not floating, no glass.
  - This account still has the 5-tab layout; it does *not* show the autumn-2026 variant (Subscriptions moved to the top) that the reviews cited.
- **Top app bar (Home / Subscriptions):** logo at left; at right: messages (speech bubbles), notifications bell with red numeric badge, search. No title text.
- **You tab app bar:** account-switcher pill at left, logo, messages, search, settings gear.
- **Bottom sheets** (e.g. player settings): rows of icon + label + current value (`Quality · Auto (480p)`, `Captions · Off`, `Playback speed · Normal`, `More`), a divider, then an explicit **Cancel** row. Rounded top corners, dimmed background.
- **Toast:** black rounded bar near the bottom ("captions disabled").
- **Miniplayer:** floating card above the tab bar, with a close (✕) button, while browsing.

### Home / Subscriptions feed
- Video thumbnails are **full-bleed** (edge to edge, square corners) in the phone feed. Duration badge bottom-right: translucent dark, rounded. Below: channel avatar left, title (up to 2 lines), one metadata line, overflow menu at right.
- Overflow icon is **not consistent**: horizontal `···` on an ad card, a channel-page video and a library playlist row; vertical `⋮` on history cards, another ad card, and the page-level menu.
- **Ad card:** full-width video, headline, advertiser avatar + "Sponsored" label + `···`, a row of bordered rounded product cards, and a full-width **black pill CTA** ("Shop now"). Install ad under the player: dark strip with rating + a white pill "Download".
- **Subscriptions tab:** top row of circular channel avatars with names, a **blue dot** for unseen content and a text link "All" at the right; then a chip row (All / Today / Videos / Shorts / Live / Podcasts); then the feed, with a titled shelf ("Most relevant") between sections.
- **Chips:** selected = black fill, white text; unselected = light gray fill, dark text. Rounded rectangle (radius about 10), height about 36, no border, horizontally scrollable.

### Watch page
- Player on top (16:9) with overlay controls: collapse chevron, autoplay toggle, cast, captions, settings, prev / play-pause / next, `0:03 / 12:44`, fullscreen; thin red progress line along the bottom edge.
- Under the player, in order: optional ad strip → **title** (bold, up to 2 lines) → one meta line (`@channel · views · age · more`) → **horizontally scrolling action row**: black **Subscribe pill**, like+dislike joined pill with count, share, an AI sparkle button, save → a rounded gray **comments preview card** (count, first comment, pager dots) → recommended list.
- The channel avatar appears at the start of the action row, next to Subscribe.

### You tab
- Header: avatar + name + `@handle`, a full-width **black pill "View channel"**.
- A dismissible promo card (gray rounded, ✕).
- **History** as a horizontal shelf with a `›` on the title: cards with a **red watch-progress bar under the thumbnail**, duration badge, title, channel, `⋮`.
- **Library** block: chips (Recent ▾ / Playlists / Podcasts / Courses), then rows with the thumbnail on the left and title + "private · playlist · updated 2 days ago" + `···` on the right.

### Channel page
- Rounded banner, circular avatar, name + verified badge, `@handle`, subscriber and video counts, bio collapsed to two lines with "more", link row, **full-width black pill Subscribe**, underlined text tabs (Home / Videos / SHORTS / Playlists), full-bleed videos below.

## Dark mode (second capture, 2026-12-18 ~15:42–15:45, ~47 frames)

Colours below were **sampled from the screenshots** (sRGB pixel values at flat areas), not guessed.

| Surface | Sampled |
|---|---|
| Page canvas (You, Library, Settings, watch page below the player) | `#0F0F0F` |
| Bottom tab bar | `#0F0F0F` (with a hairline top edge) |
| Dismissible promo card, unselected chip | `#272727` |
| Bottom sheet (video `⋯` menu, player settings) | `#212121` |
| Selected chip fill | `#F1F1F1` (black text) |
| "View channel" / Subscribe pills | near-white `#F1F1F1`–`#F2F2F2` with black text |
| Hairline between sections | about `#3A3A3A` |
| Comment-preview card | about `#1A1A1A` (a faint lift over the canvas; one sample, treat as approximate) |
| Pure black | only the player area and the full-screen player |

This matches our proposed tokens (`#0F0F0F` canvas, `#212121` elevated, `#272727` card/chip, `#F1F1F1` inverted CTA/chip) and the
reviewers' palette. It is also direct evidence that the official dark theme is **not** pure black.

Other dark-mode observations:
- Thumbnails are real artwork with **no border**; separation comes from the canvas being `#0F0F0F` and from the artwork itself. Placeholders (not seen loaded here) are `#272727`-like gray.
- **Watch progress:** a red bar sits along the bottom edge of the History thumbnails.
- **Subscriptions tab icon** shows a small red dot when there is new content.
- **Video `⋯` menu** (bottom sheet `#212121`, drag-handle-less): header with the video thumbnail, duration and title; rows with a leading icon: add to queue (with a premium badge), save to Watch later, save to playlist, download, share, not interested, don't recommend this channel, report; divider; **Cancel** row.
- **Library list rows:** thumbnail on the left with a stacked-card edge and a playlist glyph badge, title + "private · playlist · updated N days ago", horizontal `···`.
- **Library chips** in dark: unselected `#272727` with a faint outline; selected = `#F1F1F1` fill, black text.
- **Settings is flat, not grouped cards:** full-screen with a close ✕ and large title; bold section headings ("Account", "Video and audio preferences"); each row = leading outline icon + label; sections separated by a hairline; no elevated card containers. Detail pages (e.g. General) are label rows with the value on the right or a switch on the right, with a one-line secondary description under the label (e.g. "Off"). Switch off-state = gray track with a light-gray thumb.

### Fullscreen / landscape player (both appearances)
(The mirror window shows landscape rotated 90°; positions below are in the landscape orientation.)
- **Top-left:** video title (bold, white) with the `@channel` handle under it. No collapse chevron here.
- **Top-right, left to right:** autoplay toggle pill, cast, captions, settings gear.
- **Centre:** previous, play/pause (larger), next, as translucent dark circles.
- **Bottom:** time chip (`0:23 / 12:44`) above a full-width progress bar with a red scrubber; below the bar a strip with like/dislike/comments/share on the left and a thumbnail card of the next video plus the exit-fullscreen button on the right.
- **Captions** render as white text on a dark translucent box above the bar. A toast ("captions enabled") appears as a black rounded card.
- **Settings in landscape** is a full-width bottom panel (about 70% of the height) over a dimmed video: rows of icon + label with the current value on the right followed by `›` (`Quality  Auto (360p) ›`, `Playback speed  Normal ›`, `Captions  Off ›`), a collapsed `More ⌄`, a divider and `Cancel`. Light mode `#FFFFFF`, dark mode `#212121`.
- With controls hidden, only a thin red progress line and captions remain.

## What this changes in our design

| Item | Before (our docs/prototypes) | Evidence from the official app | Action |
|---|---|---|---|
| Primary CTA colour in light mode | Neutral inverted pill (`#0F0F0F`) | Subscribe / View channel / Shop now are all black full-width or compact pills | Confirms the neutral-pill decision. |
| Selected chip | Inverted, radius 8 | Black fill + white text, rounded rectangle about 10, no border | Matches; bump radius to 10 in the prototype and design doc. |
| Overflow icon | Always vertical `⋮` | Horizontal `···` on cards in lists, vertical on some surfaces | No single rule; keep one (choose horizontal for card rows, vertical for page menu) and document it. |
| Thumbnails | Rounded bordered cards in the 2-col layout | Phone feed uses full-bleed square thumbnails; rounded cards appear in shelves | Option A (1-col, full-bleed) is closest to the official feed; B (dense 2-col) is our own tablet-like variant. |
| Tab bar | Open question: glass vs opaque | Official bar is opaque with a hairline border and filled selected icon | Supports the opaque option; still needs a device repro of the P01 hit-area bug. |
| Subscriptions | Chip among Home chips | Own tab with avatar row + unread dots + "All" link | Worth adding an avatar row to our Subscriptions view when signed in. |
| Watch progress | Only mentioned for brand red | Red bar directly under the thumbnail in History | Use it on cards for partially watched videos. |
| Sheets | Native sheets | Icon + label + value rows, explicit Cancel row | Adopt for player settings and card `⋯` menus. |
| Watch page | Placeholder | Full structure listed above | Redraw S18 with this order (title → meta → action row → comments card → recommended). |
| Settings layout | Grouped inset cards (B/A prototypes, iOS style) | Official Settings is a flat icon list with bold section headings, no card containers | Decision for you: keep native iOS grouped `Form` (consistent with iOS) or go flat like YouTube. Native is cheaper and safer; the flat look is only a style choice. |
| Dark canvas / chip / sheet colours | `#0F0F0F` / `#272727` / `#212121` | Sampled values are identical | Verified; keep. |

## Still unknown (needs more capture)
- Search (suggestions, results, filter), Shorts, Create sheet, notifications. The second capture did not reach them.
- Whether chips and cards differ on iPad or in landscape.
