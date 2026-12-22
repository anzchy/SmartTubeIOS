# TOS player Figma revision: implementation plan

Spec: [#34](https://github.com/anzchy/SmartTubeIOS/issues/34). Tickets in order: #37, #38, #39, #40, #41, #42.
Branch `feat/player-lock-figma-revision`, one PR, at least one commit per ticket. iPhone TOS player only.

**Baseline (2026-12-21, `66526e9`):** `just format-check` fails on 13 files; `just lint` reports 354 violations.
Neither may grow, and Swift files changed here must pass the format check.

## #37 Prompt state machine
- [x] `SmartTubeIOSCore/SponsorPromptMachine.swift`: a value type with an injected monotonic clock. Owns the skip
  offer's visible-time budget, the undo deadline, post-undo suppression, consumed segments and priority.
- [x] `SponsorPromptRules`: `.phone` (5 s skip, 5 s undo) and `.legacy` (iPad/macOS: no skip expiry, 4 s undo).
- [x] `SponsorPromptMachineTests` with a fake clock, one regression test per bug, written first.
- [x] `TOSPlayerViewModel` adopts it; a single task wakes it at `nextWake`, so expiry does not depend on ticks.

## #38 Portrait
- [x] One row: Back, seek, play, seek, More; pure seek-offset function with tests for narrow widths.
- [x] Lock Controls is the first More section. A pending lock engages in the sheet's `onDismiss`, and Back, a swipe
  or a new session cancels it.

## #39 Landscape
- [x] Pure group-spacing function with tests; group centred on the band; no reserved prompt slot.

## #40 Unlock
- [x] Spike first: a locked-only tap area on the app background behind the embed. UI test proves reveal and that the
  embed reports no tap. Fallback: areas outside the video only.
- [x] Pure `UnlockVisibility` state in Core (tests), 2 s timer in the view, Show unlock, lifecycle rules.

## #41 Prompts in the layouts
- [x] Portrait row, landscape More slot with press safety, Skip row in More, covers pause the budget, announcements.
- [x] UI tests with injected segments. Codex read-only review of the branch, then fixes.

## #42 Docs
- [x] Design style §11 describes what shipped; glossary check; device checklist in the PR.
