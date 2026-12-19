> status: current (2026-09-11)

# How to run tests

**When to use:** running unit or UI tests locally, or setting up a fresh simulator.

All commands are `just` recipes (run `just` from the repo root to list them). Don't use
`mcp_xcode_RunAllTests`/`mcp_xcode_RunSomeTests` or any other `mcp_xcode_*` tool to run tests.

## Target simulator

Single source of truth for the iOS/Catalyst target simulator — don't copy this UDID into other
docs, link here instead.

| Property | Value |
|---|---|
| Name | iPhone 17 |
| UDID | `6CEE2FAC-7D50-4BD0-95E2-1361EDD7FAF6` |
| OS | iOS 26.4.1 |

### One-time simulator setup

Disable the crash dialog so a mid-test crash doesn't block subsequent tests (persists across
reboots, reset if the simulator is erased):

```bash
xcrun simctl boot 6CEE2FAC-7D50-4BD0-95E2-1361EDD7FAF6 2>/dev/null; sleep 3
xcrun simctl spawn 6CEE2FAC-7D50-4BD0-95E2-1361EDD7FAF6 \
  defaults write com.apple.CrashReporter DialogType none
```

Verify: `xcrun simctl spawn 6CEE2FAC-7D50-4BD0-95E2-1361EDD7FAF6 defaults read com.apple.CrashReporter DialogType` should print `none`.

## Memory ceiling

16 GB Mac Mini. Each simulator clone adds ~500–750 MB RAM (copy-on-write). **3 workers is the
ceiling** — 5 stalls clone boot indefinitely with no output. `justfile` hardcodes 3; don't raise
it without more RAM.

## Commands

- `just test-unit` / `just test-unit-filter <Suite>` — Swift Testing package tests, run with `xcodebuild` on the
  iOS simulator (`SmartTubeIOS-Package` scheme) in the same DerivedData as the app builds.
- `just build-for-testing` then `just test-ui-only <SmartTubeUITests/Class[/method]>` — compile once, then
  re-run UI tests without rebuilding (`test-without-building`, parallel clones).
- `just test-ui-legacy` — UI tests, 3 parallel workers. Temporary until WS3-T3.4 adds the
  `Smoke`/`Live` test plans, at which point `just test-smoke`/`just test-ui` take over.
- `just test-ui-one <SmartTubeUITests/Suite/testMethod>` — a single UI test.
- Device/app log capture during a test run: `docs/how-to/device-logs.md`.

## Build speed notes

- Every recipe passes `-xcconfig SmartTubeApp/Config/DevLoop.xcconfig` (Debug builds emit plain DWARF, no dSYM).
- `_spm` symlinks `<DerivedData>/SourcePackages` to `~/DevTemp/smarttube/spm` so new DerivedData dirs reuse resolved
  packages. Don't use `-clonedSourcePackagesDirPath` instead: the Crashlytics run-script phase hardcodes
  `${BUILD_DIR%Build/*}SourcePackages`.

## Known failure

`swift test` on native macOS fails to build (`TOSPlayerView.swift`/`TOSPlayerViewModel+WebBridge.swift` are
macOS-only compile breaks, WS4/WS5 scope), which is why `just test-unit` uses the iOS simulator. A few package
tests currently fail on iOS (e.g. `TokenManagerTests` Keychain persistence, `ShortsEmbedURLTests`).
