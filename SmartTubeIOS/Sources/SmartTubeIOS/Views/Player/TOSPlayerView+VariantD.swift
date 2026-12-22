#if os(iOS)
import SmartTubeIOSCore
import SwiftUI
import UIKit

// MARK: - Variant D on the YouTube embed player (#13)
//
// iPhone control layout from docs/design/smarttube-ios-design-style.md §11, adapted to the embed.
//
// YouTube's embedded-player requirements forbid app drawn controls, overlays, toasts and
// touch-blocking layers over the embedded player, so every control the app draws sits OUTSIDE
// the video rectangle (`EmbedPlayerLayout.video`):
//
//  - Portrait: title and channel above the 16:9 video; transport and action rows below it.
//  - Landscape: the video at full height against the leading edge; a control band on the right
//    holds return to list, seek, play or pause, the touch lock and More. `PlayerChrome` drives
//    controls, clean viewing and the lock, as in the native player.
//  - No orientation button: the system rotates the player. No app CC: captions live in the embed's
//    own controls (the IFrame API has no captions command).
//
// Touch lock: the lock control sits outside the video (portrait action row, landscape rail under +30).
// While locked the embed's container stops taking touches (`YouTubeWebPlayerView.touchesEnabled`) and
// every other app control and swipe is off; nothing is drawn over the video. This disables YouTube's
// own controls for as long as the user keeps the lock on, a deliberate, user-initiated exception
// recorded in docs/design/smarttube-ios-design-style.md §11.
//
// Limits against the spec:
//  - No app title over the landscape video (YouTube draws its own).
//  - YouTube's own controls inside the embed cannot be suppressed.
//  - The band reacts only to real user input: a tap on the black band, or a genuine tap on the embed
//    surface (reported with `userInitiated`). The iframe script's own 4 s hide timer never moves it.
//  - There is no cover over the embed while it starts; the web view's own black background avoids the flash.
//  - "…" opens a sheet that stays below the video (portrait) or an opaque full-screen cover (landscape),
//    never a popover that could extend over the video.
//
// iPad, macOS and tvOS keep the legacy layout.

enum TOSDMetrics {
    /// Landscape band: one 44 pt control plus breathing room on both sides.
    static let bandWidth: CGFloat = PlayerDMetrics.target + 2 * AppMetrics.Spacing.small
    /// Visible diameter of a band button; the hit area stays 44 pt.
    static let bandIconDiameter: CGFloat = 38
    static let railSpacing: CGFloat = 4
    static let tightRailSpacing: CGFloat = 2
    /// The portrait lock's label width cap: keeps it between Back and More.
    static let portraitLockMaxWidth: CGFloat = 150
    /// Scroll anchor on the lock, so a scrolling control column can keep Unlock in view.
    static let lockScrollAnchor = "tosPlayer.lockScrollAnchor"
}

extension TOSPlayerView {

    /// Variant D is the iPhone layout; iPad keeps the legacy overlay.
    var usesVariantD: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    func variantDLayout(_ geo: GeometryProxy) -> EmbedPlayerLayout {
        EmbedPlayerLayout(
            container: geo.size, headerHeight: variantDHeaderHeight, controlBandWidth: TOSDMetrics.bandWidth)
    }

    /// Window-space rectangles where app swipes may start: everything except the embed. The embed
    /// keeps every touch inside its frame, so a drag on its scrubber can never switch videos.
    func variantDSwipeFrames(_ geo: GeometryProxy) -> [CGRect] {
        let origin = geo.frame(in: .global).origin
        return variantDLayout(geo).appRegions.map { $0.offsetBy(dx: origin.x, dy: origin.y) }
    }

    // MARK: State into the chrome

    func variantDIsPlaying(_ vm: TOSPlayerViewModel) -> Bool {
        vm.playerState == .playing || vm.playerState == .buffering
    }

    /// A sheet, panel or VoiceOver holds the landscape controls on screen.
    var variantDHoldsControls: Bool {
        moreSheetPresented || voiceOverEnabled || showCommentsSheet || showChaptersSheet || chromeControlFocused
    }

    /// A sheet or panel is open: the window-level swipe pan must not act on drags inside it.
    var variantDHoldsPanels: Bool { moreSheetPresented || showCommentsSheet || showChaptersSheet }

    /// What hides a SponsorBlock prompt. Includes the video, so a new session is told too.
    struct PromptVisibility: Equatable {
        var videoId: String
        var isLocked: Bool
        var isCovered: Bool
    }

    func variantDPromptVisibility(_ vm: TOSPlayerViewModel) -> PromptVisibility {
        PromptVisibility(
            videoId: vm.videoId, isLocked: variantDLocked, isCovered: usesVariantD && variantDHoldsPanels)
    }

    var variantDTimerKey: PlayerDTimerKey {
        PlayerDTimerKey(
            autoHides: usesVariantD && layoutIsLandscape && chrome.autoHides,
            mode: chrome.mode,
            activity: chromeActivity)
    }

    /// Waits `controlsHideTimeout` seconds of inactivity, then returns to clean viewing.
    func runVariantDInactivityTimer() async {
        guard usesVariantD, layoutIsLandscape, chrome.autoHides else { return }
        // UI tests that need the controls to stay put pass this flag.
        guard !ProcessInfo.processInfo.arguments.contains("--uitesting-show-controls") else { return }
        try? await Task.sleep(for: .seconds(store.settings.controlsHideTimeout))
        guard !Task.isCancelled else { return }
        chrome.inactivityElapsed()
    }

    func variantDLayoutChanged(isLandscape: Bool) {
        guard usesVariantD else { return }
        let wasLandscape = layoutIsLandscape
        layoutIsLandscape = isLandscape
        if isLandscape && !wasLandscape {
            // The panels are not mounted in landscape and the more sheet changes presentation; leaving any
            // of them set would hold the band on screen for good.
            showCommentsSheet = false
            showChaptersSheet = false
            moreSheet = nil
        }
        // Leaving landscape returns clean viewing to controls; portrait controls are always shown.
        guard !isLandscape else { return }
        chrome.resetToControls()
        chromeActivity += 1
    }

    /// Brings the band back from clean viewing and restarts the timer.
    func revealChrome() {
        if chrome.mode == .clean { chrome.tapVideo() }
        chromeActivity += 1
    }

    /// A tap on the black band: reveals the controls from clean viewing, hides them again while playing.
    func variantDBandTap() {
        guard layoutIsLandscape else { return }
        chromeActivity += 1
        chrome.tapVideo()
    }

    /// The embed reports a tap on its surface. Only a real tap counts (`userInitiated`): the iframe script
    /// also reports its own 4 s hide timer, which must never move the band. Landscape only.
    func variantDSurfaceTap(userInitiated: Bool) {
        guard userInitiated, layoutIsLandscape else { return }
        chromeActivity += 1
        chrome.tapVideo()
    }

    /// Back and Return to list: minimize to the mini player, or stop when it is disabled (as the native player).
    func variantDBack() {
        if store.settings.miniPlayerEnabled { tosState.minimize() } else { tosState.stop() }
    }

    /// Comments and Chapters need the portrait layout, which "Landscape Always Play" rules out.
    var variantDPanelsEnabled: Bool { !(store.settings.landscapeAlwaysPlay && layoutIsLandscape) }

    var moreSheetPresented: Bool { moreSheet != nil }

    // MARK: Touch lock

    var variantDLocked: Bool { chrome.mode == .locked }

    /// Locks the player: panels and the more sheet close, every app control except unlock hides, and the
    /// embed stops taking touches. Playback continues unchanged.
    func variantDLock() {
        showCommentsSheet = false
        showChaptersSheet = false
        moreSheet = nil
        focusedControl = nil
        chrome.lock()
    }

    func variantDUnlock() {
        chrome.unlock()
        chromeActivity += 1
    }

    // MARK: Orientation

    /// Comments and Chapters need portrait: drops any landscape request and asks for portrait even if the
    /// phone is physically sideways. There is no orientation button; a real rotation clears the request.
    func variantDRequestPortrait() {
        portraitRequested = true
        isLandscapeLocked = false
        OrientationManager.shared.playerIsActive = false
    }

    // MARK: Chrome layer

    /// Everything the app draws on the iPhone. Each region is positioned from `EmbedPlayerLayout`
    /// so none of it can reach the video rectangle.
    @ViewBuilder
    func variantDChromeLayer(vm: TOSPlayerViewModel, geo: GeometryProxy) -> some View {
        let layout = variantDLayout(geo)
        ZStack(alignment: .topLeading) {
            if layout.isLandscape {
                landscapeBand(vm: vm, region: layout.controls)
            } else {
                portraitHeader(vm: vm, region: layout.header)
                portraitControls(vm: vm, region: layout.controls)
            }
        }
        .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        .animation(.easeInOut(duration: 0.25), value: chrome.mode)
    }

    // MARK: Portrait

    private func portraitHeader(vm: TOSPlayerViewModel, region: CGRect) -> some View {
        // A deep link can arrive with the video ID as its title; show nothing rather than the ID.
        let title = vm.videoTitle == vm.videoId ? "" : vm.videoTitle
        return VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
                .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                .accessibilityIdentifier("tosPlayer.titleLabel")
            Text(vm.channelTitle)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)
                .accessibilityIdentifier("tosPlayer.channelLabel")
        }
        .padding(.horizontal, AppMetrics.Spacing.large)
        .frame(width: region.width, height: region.height, alignment: .leading)
        .offset(x: region.minX, y: region.minY)
    }

    private func portraitControls(vm: TOSPlayerViewModel, region: CGRect) -> some View {
        ZStack(alignment: .top) {
            ViewThatFits(in: .vertical) {
                portraitRows(vm: vm)
                lockSafeScroll { portraitRows(vm: vm) }
            }

            if let gestureHUD {
                GestureAdjustmentHUD(info: gestureHUD)
                    .transition(.opacity)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, AppMetrics.Spacing.small)
            }
            if showCommentsSheet { commentsOverlay(vm: vm).transition(.move(edge: .bottom).combined(with: .opacity)) }
            if showChaptersSheet { chaptersOverlay(vm: vm).transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .animation(.easeOut(duration: 0.2), value: showCommentsSheet)
        .animation(.easeOut(duration: 0.2), value: showChaptersSheet)
        .frame(width: region.width, height: region.height, alignment: .top)
        // The panels' dim backdrop must stay in the area below the video.
        .clipped()
        .offset(x: region.minX, y: region.minY)
    }

    private func portraitRows(vm: TOSPlayerViewModel) -> some View {
        VStack(spacing: AppMetrics.Spacing.medium) {
            // The prompt slot keeps its height when empty, so a prompt coming or going never moves the rows
            // below it (Unlock stays put while locked).
            promptRow(vm: vm)
                .frame(minHeight: PlayerDMetrics.target)
                .hiddenWhileLocked(variantDLocked)
            portraitTransportRow(vm: vm).hiddenWhileLocked(variantDLocked)
            portraitActionRow(vm: vm)
            Spacer(minLength: 0)
        }
        .padding(.top, AppMetrics.Spacing.medium)
    }

    /// Row 1: back N seconds, play or pause, forward N seconds, on `PlayerGridRow`'s four columns.
    private func portraitTransportRow(vm: TOSPlayerViewModel) -> some View {
        ZStack {
            PlayerGridRow {
                Color.clear.frame(width: 1, height: 1)
                seekButton(vm: vm, forward: false)
                seekButton(vm: vm, forward: true)
                Color.clear.frame(width: 1, height: 1)
            }
            playPauseButton(vm: vm, diameter: PlayerDMetrics.transportDiameter)
        }
        .padding(.horizontal, AppMetrics.Spacing.small)
    }

    /// Row 2: Back, the touch lock (centred under play or pause), More. Locked, only the lock stays, as Unlock.
    private func portraitActionRow(vm: TOSPlayerViewModel) -> some View {
        ZStack {
            PlayerGridRow {
                labelledButton(
                    symbol: AppSymbol.chevronLeft, title: String(localized: "Back", bundle: .module),
                    id: "tosPlayer.backButton"
                ) { variantDBack() }
                Color.clear.frame(width: 1, height: 1)
                Color.clear.frame(width: 1, height: 1)
                variantDMoreButton(diameter: PlayerDMetrics.target)
            }
            .hiddenWhileLocked(variantDLocked)
            portraitLockButton
        }
        .padding(.horizontal, AppMetrics.Spacing.small)
    }

    /// Lock, or Unlock in brand red while locked. Outside the video, so it always takes the tap.
    private var portraitLockButton: some View {
        let locked = variantDLocked
        let title =
            locked
            ? String(localized: "Unlock controls", bundle: .module)
            : String(localized: "Lock controls", bundle: .module)
        let id = locked ? "tosPlayer.touchUnlockButton" : "tosPlayer.touchLockButton"
        return Button {
            if locked { variantDUnlock() } else { variantDLock() }
        } label: {
            HStack(spacing: AppMetrics.Spacing.xSmall) {
                Image(systemName: locked ? AppSymbol.touchUnlock : AppSymbol.touchLock)
                if !typeSize.isAccessibilitySize {
                    Text(title).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, AppMetrics.Spacing.medium)
            .frame(minWidth: PlayerDMetrics.target, minHeight: PlayerDMetrics.target)
            .background(locked ? AppColor.brandRed : PlayerDMetrics.neutralFill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        // Capped so the centred lock never reaches Back or More at large text sizes; the capsule hugs its label.
        .frame(maxWidth: TOSDMetrics.portraitLockMaxWidth)
        .id(TOSDMetrics.lockScrollAnchor)
        .focused($focusedControl, equals: id)
        .accessibilityLabel(title)
        .accessibilityIdentifier(id)
    }

    /// The one SponsorBlock prompt slot (portrait): the skip prompt, else the undo prompt, never both.
    @ViewBuilder
    private func promptRow(vm: TOSPlayerViewModel) -> some View {
        if case .skip(let seg) = vm.sponsorOffer {
            HStack(spacing: AppMetrics.Spacing.small) {
                Spacer()
                reportSegmentButton(seg, vm: vm)
                Button {
                    vm.skipSponsorSegment()
                } label: {
                    Label(skipLabel(for: seg.category), systemImage: AppSymbol.skipSegment)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(minHeight: PlayerDMetrics.target)
                        .background(.thinMaterial, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, AppMetrics.Spacing.large)
            .accessibilityIdentifier("tosPlayer.skipToast")
        } else if case .undo(let seg) = vm.sponsorOffer {
            HStack(spacing: AppMetrics.Spacing.small) {
                Spacer()
                reportSegmentButton(seg, vm: vm)
                Button {
                    vm.undoAutoSkip()
                } label: {
                    Label("\(skippedLabel(for: seg.category)) — Undo", systemImage: AppSymbol.undoSkip)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(minHeight: PlayerDMetrics.target)
                        .background(.thinMaterial, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, AppMetrics.Spacing.large)
            .accessibilityIdentifier("tosPlayer.undoAutoSkipToast")
        }
    }

    // MARK: Landscape

    /// The band right of the video. Clean viewing leaves it black; a tap on it brings the controls back.
    private func landscapeBand(vm: TOSPlayerViewModel, region: CGRect) -> some View {
        ZStack {
            // Real user input only: the black band itself reveals the controls.
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { variantDBandTap() }
                .accessibilityElement()
                .accessibilityLabel(Text("Show controls", bundle: .module))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { variantDBandTap() }
                .accessibilityIdentifier("tosPlayer.revealControlsButton")
                .accessibilityHidden(chrome.mode != .clean)
            // Locked, the rail stays so Unlock keeps its place under +30; everything else on it hides.
            if chrome.mode == .controls || variantDLocked {
                bandRail(vm: vm)
            } else if bandPrompt(vm: vm) {
                // Clean viewing hides the rail, but a time-limited SponsorBlock prompt is still offered
                // here: the band is outside the embed.
                bandPromptView(vm: vm)
            }
            if let gestureHUD {
                GestureAdjustmentHUD(info: gestureHUD)
                    .transition(.opacity)
            }
        }
        .frame(width: region.width, height: region.height)
        .clipped()
        .offset(x: region.minX, y: region.minY)
    }

    /// The rail fits the shortest safe height by tightening its spacing, then by scrolling.
    private func bandRail(vm: TOSPlayerViewModel) -> some View {
        ViewThatFits(in: .vertical) {
            bandRailContent(vm: vm, spacing: TOSDMetrics.railSpacing, flexible: true)
            bandRailContent(vm: vm, spacing: TOSDMetrics.tightRailSpacing, flexible: true)
            lockSafeScroll {
                bandRailContent(vm: vm, spacing: TOSDMetrics.tightRailSpacing, flexible: false)
            }
        }
        .transition(.opacity)
    }

    /// The scroll fallback for controls that don't fit. While locked a swipe must not move Unlock, so the
    /// scroll view stops scrolling and brings Unlock into view (also after a rotation rebuilds it).
    private func lockSafeScroll(@ViewBuilder content: () -> some View) -> some View {
        let locked = variantDLocked
        let rows = content()
        return ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) { rows }
                .scrollDisabled(locked)
                .onAppear { if locked { proxy.scrollTo(TOSDMetrics.lockScrollAnchor, anchor: .center) } }
                .onChange(of: locked) { _, nowLocked in
                    if nowLocked { proxy.scrollTo(TOSDMetrics.lockScrollAnchor, anchor: .center) }
                }
        }
    }

    private func bandRailContent(vm: TOSPlayerViewModel, spacing: CGFloat, flexible: Bool) -> some View {
        VStack(spacing: spacing) {
            bandButton(
                symbol: AppSymbol.returnToList, label: String(localized: "Return to list", bundle: .module),
                id: "tosPlayer.returnToListButton", filled: false
            ) { variantDBack() }
            .hiddenWhileLocked(variantDLocked)
            if flexible { Spacer(minLength: 0) }
            Group {
                railSeekButton(vm: vm, forward: false)
                playPauseButton(vm: vm, diameter: PlayerDMetrics.target)
                railSeekButton(vm: vm, forward: true)
            }
            .hiddenWhileLocked(variantDLocked)
            railLockButton
            // One prompt slot, under the lock: a SponsorBlock prompt while it is on offer. The slot is always
            // reserved so a prompt coming or going never moves the lock (or Unlock while locked).
            ZStack {
                Color.clear.frame(width: PlayerDMetrics.target, height: PlayerDMetrics.target)
                if bandPrompt(vm: vm) {
                    bandPromptView(vm: vm).hiddenWhileLocked(variantDLocked)
                }
            }
            if flexible { Spacer(minLength: 0) }
            variantDMoreButton(diameter: PlayerDMetrics.target)
                .hiddenWhileLocked(variantDLocked)
        }
    }

    /// The rail's lock, under +30. Locked, it turns into the brand-red Unlock in the same place.
    private var railLockButton: some View {
        let locked = variantDLocked
        let id = locked ? "tosPlayer.touchUnlockButton" : "tosPlayer.touchLockButton"
        return Button {
            if locked { variantDUnlock() } else { variantDLock() }
        } label: {
            Image(systemName: locked ? AppSymbol.touchUnlock : AppSymbol.touchLock)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: TOSDMetrics.bandIconDiameter, height: TOSDMetrics.bandIconDiameter)
                .background(locked ? AppColor.brandRed : PlayerDMetrics.neutralFill, in: Circle())
                .frame(width: PlayerDMetrics.target, height: PlayerDMetrics.target)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(TOSDMetrics.lockScrollAnchor)
        .focused($focusedControl, equals: id)
        .accessibilityLabel(
            locked ? Text("Unlock controls", bundle: .module) : Text("Lock controls", bundle: .module)
        )
        .accessibilityIdentifier(id)
    }

    /// Draws the active SponsorBlock prompt as an icon button; false when there is none.
    @ViewBuilder
    private func bandPromptView(vm: TOSPlayerViewModel) -> some View {
        if case .skip(let seg) = vm.sponsorOffer {
            bandButton(
                symbol: AppSymbol.skipSegment, label: skipLabel(for: seg.category), id: "tosPlayer.skipToast",
                filled: true
            ) {
                vm.skipSponsorSegment()
            }
        } else if case .undo(let seg) = vm.sponsorOffer {
            bandButton(
                symbol: AppSymbol.undoSkip, label: "\(skippedLabel(for: seg.category)) — Undo",
                id: "tosPlayer.undoAutoSkipToast", filled: true
            ) { vm.undoAutoSkip() }
        }
    }

    private func bandPrompt(vm: TOSPlayerViewModel) -> Bool {
        vm.sponsorOffer != nil
    }

    // MARK: Shared pieces

    private func iconCircle(
        _ symbol: String, diameter: CGFloat, filled: Bool = true, font: CGFloat = 17
    )
        -> some View
    {
        Image(systemName: symbol)
            .font(.system(size: font, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: diameter, height: diameter)
            .background(filled ? PlayerDMetrics.neutralFill : .clear, in: Circle())
            .overlay(
                Circle().stroke(.white.opacity(filled ? 0 : 0.8), lineWidth: AppMetrics.borderWidth)
            )
            .frame(width: max(diameter, PlayerDMetrics.target), height: max(diameter, PlayerDMetrics.target))
            .contentShape(Rectangle())
    }

    /// A 44 pt band control, icon only; the accessibility label carries the name.
    private func bandButton(
        symbol: String, label: String, id: String, filled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button {
            chromeActivity += 1
            action()
        } label: {
            iconCircle(symbol, diameter: TOSDMetrics.bandIconDiameter, filled: filled)
        }
        .buttonStyle(.plain)
        .focused($focusedControl, equals: id)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private func labelledButton(
        symbol: String, title: String, id: String, action: @escaping () -> Void
    ) -> some View {
        Button {
            action()
        } label: {
            HStack(spacing: AppMetrics.Spacing.xSmall) {
                Image(systemName: symbol)
                if !typeSize.isAccessibilitySize {
                    Text(title).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .frame(minWidth: PlayerDMetrics.target, minHeight: PlayerDMetrics.target)
            .background(PlayerDMetrics.neutralFill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focused($focusedControl, equals: id)
        .accessibilityLabel(title)
        .accessibilityIdentifier(id)
    }

    private func playPauseButton(vm: TOSPlayerViewModel, diameter: CGFloat) -> some View {
        let playing = variantDIsPlaying(vm)
        let label =
            playing ? String(localized: "Pause", bundle: .module) : String(localized: "Play", bundle: .module)
        return Button {
            chromeActivity += 1
            if playing { vm.pause() } else { vm.play() }
        } label: {
            iconCircle(
                playing ? AppSymbol.pause : AppSymbol.play,
                diameter: max(diameter - (diameter > PlayerDMetrics.target ? 0 : 6), TOSDMetrics.bandIconDiameter),
                font: diameter > PlayerDMetrics.target ? 24 : 17
            )
        }
        .buttonStyle(.plain)
        .focused($focusedControl, equals: "tosPlayer.playPauseButton")
        .accessibilityLabel(label)
        .accessibilityIdentifier("tosPlayer.playPauseButton")
    }

    private func seekSeconds(forward: Bool) -> Int {
        forward ? store.settings.seekForwardSeconds : store.settings.seekBackSeconds
    }

    private func seekLabel(forward: Bool) -> String {
        let seconds = seekSeconds(forward: forward)
        return forward
            ? String(localized: "Forward \(seconds) seconds", bundle: .module)
            : String(localized: "Back \(seconds) seconds", bundle: .module)
    }

    /// Portrait seek: the numbered SF Symbol glyph.
    private func seekButton(vm: TOSPlayerViewModel, forward: Bool) -> some View {
        let seconds = seekSeconds(forward: forward)
        return Button {
            chromeActivity += 1
            vm.seekRelative(forward ? Double(seconds) : -Double(seconds))
        } label: {
            iconCircle(
                forward ? AppSymbol.seekForward(seconds) : AppSymbol.seekBack(seconds),
                diameter: PlayerDMetrics.seekDiameter, font: 24)
        }
        .buttonStyle(.plain)
        .focused($focusedControl, equals: forward ? "tosPlayer.seekForwardButton" : "tosPlayer.seekBackButton")
        .accessibilityLabel(seekLabel(forward: forward))
        .accessibilityIdentifier(forward ? "tosPlayer.seekForwardButton" : "tosPlayer.seekBackButton")
    }

    /// Landscape seek: the explicit signed value on the rail.
    private func railSeekButton(vm: TOSPlayerViewModel, forward: Bool) -> some View {
        let seconds = seekSeconds(forward: forward)
        return Button {
            chromeActivity += 1
            vm.seekRelative(forward ? Double(seconds) : -Double(seconds))
        } label: {
            Text(forward ? "+\(seconds)" : "\u{2212}\(seconds)")
                .font(.callout.weight(.bold).monospacedDigit())
                .foregroundStyle(.white)
                .minimumScaleFactor(0.6)
                .frame(width: TOSDMetrics.bandIconDiameter, height: TOSDMetrics.bandIconDiameter)
                .background(PlayerDMetrics.neutralFill, in: Circle())
                .frame(width: PlayerDMetrics.target, height: PlayerDMetrics.target)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($focusedControl, equals: forward ? "tosPlayer.seekForwardButton" : "tosPlayer.seekBackButton")
        .accessibilityLabel(seekLabel(forward: forward))
        .accessibilityIdentifier(forward ? "tosPlayer.seekForwardButton" : "tosPlayer.seekBackButton")
    }

    /// More opens a sheet (speed, previous and next video, then the more-menu rows). A sheet is modal, so
    /// it never extends over the embed the way a menu popover can.
    private func variantDMoreButton(diameter: CGFloat) -> some View {
        Button {
            chromeActivity += 1
            moreSheet = .more
        } label: {
            iconCircle(
                AppSymbol.more,
                diameter: layoutIsLandscape ? TOSDMetrics.bandIconDiameter : diameter - 4)
        }
        .buttonStyle(.plain)
        .focused($focusedControl, equals: "tosPlayer.moreButton")
        .accessibilityLabel(Text("More", bundle: .module))
        .accessibilityIdentifier("tosPlayer.moreButton")
    }
}

extension View {
    /// Hides a player control in place while the touch lock is on: invisible, untappable and out of VoiceOver,
    /// without moving the controls that stay (the lock keeps its position).
    @ViewBuilder
    fileprivate func hiddenWhileLocked(_ locked: Bool) -> some View {
        if locked {
            // `hidden()` keeps the layout slot but takes the view out of rendering, hit testing and the
            // accessibility tree (opacity 0 alone leaves the element queryable).
            hidden().disabled(true).accessibilityHidden(true)
        } else {
            self
        }
    }
}

/// What the more control presents (a single sheet today).
enum TOSDSheet: String, Identifiable {
    case more
    var id: String { rawValue }
}
#endif
