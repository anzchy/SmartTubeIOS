# SmartTube task runner. `just` lists recipes. Every recipe is safe to run from any cwd.
set shell := ["bash", "-euo", "pipefail", "-c"]

root      := justfile_directory()
workspace := root + "/SmartTube.xcworkspace"
package   := root + "/SmartTubeIOS"
derived   := env_var_or_default("SMARTTUBE_DERIVED_DATA", env_var("HOME") + "/DevTemp/smarttube/derived-data/xcode")
# Single source of truth for the target simulator. Override: `just sim="iPhone 17" test-ui`.
sim       := env_var_or_default("SMARTTUBE_SIM", "iPhone 17")
tv_sim    := env_var_or_default("SMARTTUBE_TV_SIM", "Apple TV")
spm       := env_var_or_default("SMARTTUBE_SPM", env_var("HOME") + "/DevTemp/smarttube/spm")
# Debug-only overrides (no dSYM) applied to every xcodebuild call; see the file header.
xcconfig  := "-xcconfig " + root + "/SmartTubeApp/Config/DevLoop.xcconfig"
workers   := "3"   # 16 GB Mac Mini ceiling; 5 stalls clone boot (docs/running-tests.md)

default:
    @just --list

# --- quality gates ---------------------------------------------------------
format:
    xcrun swift-format format --in-place --recursive --configuration {{root}}/.swift-format {{package}}/Sources {{package}}/Tests {{root}}/SmartTubeApp/Sources {{root}}/SmartTubeApp/UITests "{{root}}/SmartTubeApp/Smart Tube"

format-check:
    xcrun swift-format lint --strict --recursive --configuration {{root}}/.swift-format {{package}}/Sources {{package}}/Tests {{root}}/SmartTubeApp/Sources {{root}}/SmartTubeApp/UITests "{{root}}/SmartTubeApp/Smart Tube"

lint:
    cd {{root}} && swiftlint lint --strict --baseline .swiftlint.baseline --config .swiftlint.yml

lint-baseline:
    cd {{root}} && swiftlint lint --write-baseline .swiftlint.baseline --config .swiftlint.yml || true

secrets-check:
    cd {{root}} && scripts/check-no-secrets.sh

doc-links:
    cd {{root}} && scripts/check-doc-links.sh

# --- build & test ------------------------------------------------------------
# Share one resolved SwiftPM checkout across DerivedData dirs. The Crashlytics run-script phase
# hardcodes `${BUILD_DIR%Build/*}SourcePackages`, so `-clonedSourcePackagesDirPath` would break the
# app build; a symlink at that exact path gives the same sharing and keeps the script working.
_spm:
    mkdir -p {{derived}} {{spm}}
    [ -L {{derived}}/SourcePackages ] || [ -e {{derived}}/SourcePackages ] || ln -sfn {{spm}} {{derived}}/SourcePackages

build: _spm
    xcodebuild build -workspace {{workspace}} -scheme SmartTube -destination "platform=iOS Simulator,name={{sim}}" -derivedDataPath {{derived}} {{xcconfig}} CODE_SIGNING_ALLOWED=NO -quiet

build-tvos: _spm
    xcodebuild build -workspace {{workspace}} -scheme "Smart Tube" -destination "platform=tvOS Simulator,name={{tv_sim}}" -derivedDataPath {{derived}} {{xcconfig}} CODE_SIGNING_ALLOWED=NO -quiet

# Compile app + UI tests once; pair with `test-ui-only` to iterate on tests without rebuilding.
build-for-testing: _spm
    xcodebuild build-for-testing -workspace {{workspace}} -scheme SmartTube -destination "platform=iOS Simulator,name={{sim}}" -derivedDataPath {{derived}} {{xcconfig}} CODE_SIGNING_ALLOWED=NO -quiet

# Package unit tests on the iOS simulator (`swift test` is broken on native macOS, see AGENTS.md).
# Runs the package scheme from the package dir (the workspace does not expose SmartTubeIOS-Package)
# but reuses the same DerivedData as the app builds.
test-unit: _spm
    cd {{package}} && xcodebuild test -scheme SmartTubeIOS-Package -destination "platform=iOS Simulator,name={{sim}}" -derivedDataPath {{derived}} {{xcconfig}} CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E "✘|Test run with|TEST SUCCEEDED|TEST FAILED|error:" | tail -40

# filter: `just test-unit-filter HLSManifestParserTests`
test-unit-filter name: _spm
    cd {{package}} && xcodebuild test -scheme SmartTubeIOS-Package -destination "platform=iOS Simulator,name={{sim}}" -derivedDataPath {{derived}} {{xcconfig}} CODE_SIGNING_ALLOWED=NO -only-testing:SmartTubeIOSTests/{{name}} 2>&1 | grep -E "✘|Test run with|TEST SUCCEEDED|TEST FAILED|error:" | tail -40

# temporary until WS3-T3.4 adds the Smoke/Live test plans
test-ui-legacy: _spm
    mkdir -p "$HOME/DevTemp/smarttube/logs"
    xcodebuild test -workspace {{workspace}} -scheme SmartTube -destination "platform=iOS Simulator,name={{sim}}" -derivedDataPath {{derived}} {{xcconfig}} -parallel-testing-enabled YES -maximum-parallel-testing-workers {{workers}} -only-testing:SmartTubeUITests 2>&1 | tee $HOME/DevTemp/smarttube/logs/smarttube-parallel-test.log | grep -E "Test Case|TEST SUCCEEDED|TEST FAILED|error:" | tail -40

test-smoke: _spm
    mkdir -p "$HOME/DevTemp/smarttube/logs"
    xcodebuild test -workspace {{workspace}} -scheme SmartTube -testPlan Smoke -destination "platform=iOS Simulator,name={{sim}}" -derivedDataPath {{derived}} {{xcconfig}} -parallel-testing-enabled YES -maximum-parallel-testing-workers {{workers}} -resultBundlePath $HOME/DevTemp/smarttube/logs/smarttube-smoke.xcresult CODE_SIGNING_ALLOWED=NO 2>&1 | tee $HOME/DevTemp/smarttube/logs/smarttube-smoke.log | grep -E "Test Case|TEST SUCCEEDED|TEST FAILED|error:" | tail -40

test-ui: _spm
    mkdir -p "$HOME/DevTemp/smarttube/logs"
    xcodebuild test -workspace {{workspace}} -scheme SmartTube -testPlan Live -destination "platform=iOS Simulator,name={{sim}}" -derivedDataPath {{derived}} {{xcconfig}} -parallel-testing-enabled YES -maximum-parallel-testing-workers {{workers}} -resultBundlePath $HOME/DevTemp/smarttube/logs/smarttube-live.xcresult 2>&1 | tee $HOME/DevTemp/smarttube/logs/smarttube-live.log | grep -E "Test Case|TEST SUCCEEDED|TEST FAILED|error:" | tail -60

# run one UI test: `just test-ui-one SmartTubeUITests/PlayerControlsUITests/testPlayPause`
test-ui-one id: _spm
    xcodebuild test -workspace {{workspace}} -scheme SmartTube -destination "platform=iOS Simulator,name={{sim}}" -derivedDataPath {{derived}} {{xcconfig}} -only-testing:{{id}} 2>&1 | grep -E "Test Case|TEST SUCCEEDED|TEST FAILED|error:" | tail -20

# Run UI tests (class or method) WITHOUT rebuilding; run `just build-for-testing` first.
# e.g. `just test-ui-only SmartTubeUITests/HomeFeedAndSettingsUITests`
test-ui-only id:
    xcodebuild test-without-building -workspace {{workspace}} -scheme SmartTube -destination "platform=iOS Simulator,name={{sim}}" -derivedDataPath {{derived}} -only-testing:{{id}} -parallel-testing-enabled YES -maximum-parallel-testing-workers {{workers}} 2>&1 | grep -iE "Test Case|TEST EXECUTE SUCCEEDED|TEST EXECUTE FAILED|error:" | tail -40

ci: secrets-check doc-links format-check lint test-unit
    @echo "CI gate passed"

# regenerate the Unreleased section of CHANGELOG.md from Conventional Commits since the last tag
changelog:
    git-cliff --config {{root}}/cliff.toml --unreleased --prepend {{root}}/CHANGELOG.md

# --- metrics (ratchet, see docs/adr/0001) -------------------------------------
metrics:
    @echo "largest files:"; find {{package}}/Sources -name '*.swift' -exec wc -l {} + | sort -rn | head -11
    @echo "AGENTS.md bytes/lines:"; wc -c -l {{root}}/AGENTS.md
    @echo "a11y literals:"; grep -rho 'accessibilityIdentifier("' --include='*.swift' {{package}}/Sources {{root}}/SmartTubeApp/Sources | wc -l
    @echo "sleep( in UITests:"; grep -rhoE '\bsleep\(' {{root}}/SmartTubeApp/UITests | wc -l
    @echo "XCTSkip:"; grep -rho 'XCTSkip' {{root}}/SmartTubeApp/UITests | wc -l
    @echo ".shared reads in Views:"; grep -rho '\.shared\b' --include='*.swift' {{package}}/Sources/SmartTubeIOS/Views | wc -l
    @echo "mirror tests:"; grep -rli 'mirror' {{package}}/Tests | wc -l
