#if os(iOS)
import SmartTubeIOSCore
import SwiftUI
import UIKit

// MARK: - Variant D on the YouTube embed player (#13)
//
// iPhone control layout from docs/design/player-controls-spec.md, adapted to the embed.
//
// YouTube's embedded-player requirements forbid app drawn controls, overlays, toasts and
// touch-blocking layers over the embedded player, so every control the app draws sits OUTSIDE
// the video rectangle (`EmbedPlayerLayout.video`):
//
//  - Portrait: title and channel above the 16:9 video; transport and action rows below it.
//  - Landscape: the video at full height against the leading edge; a control band on the right
//    holds return to list, portrait, the rail and More. `PlayerChrome` drives controls, clean
//    viewing and the touch lock, as in the native player.
//
// Limits against the spec: no app title over the landscape video (YouTube draws its own), the
// unlock is centred in the band rather than over the video, YouTube's own controls inside the
// embed cannot be suppressed, and CC is disabled (the embed exposes no captions command).
//
// iPad, macOS and tvOS keep the legacy layout.

enum TOSDMetrics {
    /// Landscape band: one 44 pt control plus breathing room on both sides.
    static let bandWidth: CGFloat = PlayerDMetrics.target + 2 * AppMetrics.Spacing.small
    /// Visible diameter of a band button; the hit area stays 44 pt.
    static let bandIconDiameter: CGFloat = 38
    /// How long an opened more or speed menu holds the band on screen. SwiftUI's `Menu` reports
    /// no open or close, so the hold lapses on its own; any later tap ends it earlier.
    static let menuHoldSeconds = 8.0
}

extension TOSPlayerView {

    /// Variant D is the iPhone layout; iPad keeps the legacy overlay.
    var usesVariantD: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    func variantDLayout(_ geo: GeometryProxy) -> EmbedPlayerLayout {
        EmbedPlayerLayout(
            container: geo.size, headerHeight: PlayerDMetrics.headerHeight, controlBandWidth: TOSDMetrics.bandWidth)
    }

    /// Window-space rectangle where swipes act: the video, plus the left edge strip in landscape
    /// so the edge swipe that stops playback keeps working.
    func variantDSwipeFrame(_ geo: GeometryProxy) -> CGRect {
        let layout = variantDLayout(geo)
        let origin = geo.frame(in: .global).origin
        var frame = layout.video.offsetBy(dx: origin.x, dy: origin.y)
        if layout.isLandscape {
            frame = CGRect(x: 0, y: frame.minY, width: frame.maxX, height: frame.height)
        }
        return frame
    }

    // MARK: State into the chrome

    func variantDIsPlaying(_ vm: TOSPlayerViewModel) -> Bool {
        vm.playerState == .playing || vm.playerState == .buffering
    }

    /// A menu, sheet or VoiceOver holds the landscape controls on screen.
    var variantDHoldsControls: Bool {
        menuHeld || voiceOverEnabled || showCommentsSheet || showChaptersSheet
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
        layoutIsLandscape = isLandscape
        guard !isLandscape else { return }
        // Leaving landscape ends the lock and clean viewing; portrait controls are always shown.
        chrome.unlock()
        revealChrome()
    }

    /// Brings the band back from clean viewing and restarts the timer.
    func revealChrome() {
        if chrome.mode == .clean { chrome.tapVideo() }
        chromeActivity += 1
    }

    /// The embed reports a tap on its surface (it also toggles YouTube's own controls). Landscape only:
    /// portrait rows are always on screen. Each tap toggles controls and clean viewing, whatever
    /// YouTube's own controls did, so the band never depends on the embed's private hide timer.
    /// A tap that would hide the band while a menu or sheet holds it is ignored.
    func variantDSurfaceTap() {
        guard layoutIsLandscape, chrome.acceptsPlayerActions else { return }
        menuHeld = false
        chromeActivity += 1
        if chrome.showsControls, chrome.isHoldingControls { return }
        chrome.tapVideo()
    }

    // MARK: Orientation

    /// 横屏: reuses the landscape lock, which asks `OrientationManager` to rotate.
    func variantDRequestLandscape() {
        portraitRequested = false
        isLandscapeLocked = true
        OrientationManager.shared.playerIsActive = true
    }

    /// 竖屏: drops the lock and asks for portrait even if the phone is physically sideways.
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
        .task(id: menuHeld) {
            guard menuHeld else { return }
            try? await Task.sleep(for: .seconds(TOSDMetrics.menuHoldSeconds))
            if !Task.isCancelled { menuHeld = false }
        }
    }

    // MARK: Portrait

    private func portraitHeader(vm: TOSPlayerViewModel, region: CGRect) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(vm.videoTitle)
                .font(.headline)
                .foregroundStyle(.white)
                .lineLimit(1)
                .accessibilityIdentifier("tosPlayer.titleLabel")
            Text(vm.channelTitle)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)
                .accessibilityIdentifier("tosPlayer.channelLabel")
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, AppMetrics.Spacing.large)
        .frame(width: region.width, height: region.height, alignment: .leading)
        .offset(x: region.minX, y: region.minY)
    }

    private func portraitControls(vm: TOSPlayerViewModel, region: CGRect) -> some View {
        ZStack(alignment: .top) {
            VStack(spacing: AppMetrics.Spacing.medium) {
                portraitToasts(vm: vm)
                portraitTransportRow(vm: vm)
                portraitActionRow(vm: vm)
                Spacer(minLength: 0)
            }
            .padding(.top, AppMetrics.Spacing.medium)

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

    /// Row 1: back N seconds, play or pause, forward N seconds.
    private func portraitTransportRow(vm: TOSPlayerViewModel) -> some View {
        HStack(spacing: AppMetrics.Spacing.xLarge) {
            seekButton(vm: vm, forward: false)
            playPauseButton(vm: vm, diameter: 56)
            seekButton(vm: vm, forward: true)
        }
        .frame(maxWidth: .infinity)
    }

    /// Row 2: Back, CC, Landscape, More.
    private func portraitActionRow(vm: TOSPlayerViewModel) -> some View {
        HStack(spacing: 0) {
            labelledButton(
                symbol: AppSymbol.chevronLeft, title: String(localized: "Back", bundle: .module),
                id: "tosPlayer.backButton"
            ) { tosState.minimize() }
            .frame(maxWidth: .infinity)
            captionsButton(showsTitle: true)
                .frame(maxWidth: .infinity)
            if store.settings.landscapeAlwaysPlay {
                Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
            } else {
                labelledButton(
                    symbol: AppSymbol.toLandscape, title: String(localized: "Landscape", bundle: .module),
                    id: "tosPlayer.orientationButton"
                ) { variantDRequestLandscape() }
                .frame(maxWidth: .infinity)
            }
            variantDMoreMenu(vm: vm, diameter: PlayerDMetrics.target)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, AppMetrics.Spacing.small)
    }

    /// SponsorBlock prompts below the video (portrait).
    @ViewBuilder
    private func portraitToasts(vm: TOSPlayerViewModel) -> some View {
        if let seg = vm.currentToastSegment {
            HStack(spacing: AppMetrics.Spacing.small) {
                Spacer()
                reportSegmentButton(seg, vm: vm)
                Button {
                    vm.seekTo(seg.end)
                    vm.currentToastSegment = nil
                } label: {
                    Label(skipLabel(for: seg.category), systemImage: "forward.fill")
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
        }
        if let seg = vm.recentAutoSkip {
            HStack(spacing: AppMetrics.Spacing.small) {
                Spacer()
                reportSegmentButton(seg, vm: vm)
                Button {
                    vm.undoAutoSkip()
                } label: {
                    Label("\(skippedLabel(for: seg.category)) — Undo", systemImage: "arrow.uturn.backward")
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

    /// The band right of the video. Clean viewing leaves it black; the lock leaves only the unlock.
    private func landscapeBand(vm: TOSPlayerViewModel, region: CGRect) -> some View {
        ZStack {
            switch chrome.mode {
            case .controls:
                bandRail(vm: vm)
            case .clean:
                bandToasts(vm: vm)
            case .locked:
                PlayerDUnlockButton(
                    identifier: "tosPlayer.touchUnlockButton", diameter: PlayerDMetrics.target + 8
                ) {
                    chrome.unlock()
                    chromeActivity += 1
                }
                .transition(.opacity)
            }
            if let gestureHUD, chrome.mode != .locked {
                GestureAdjustmentHUD(info: gestureHUD)
                    .transition(.opacity)
            }
        }
        .frame(width: region.width, height: region.height)
        .offset(x: region.minX, y: region.minY)
    }

    private func bandRail(vm: TOSPlayerViewModel) -> some View {
        let toastActive = vm.currentToastSegment != nil || vm.recentAutoSkip != nil
        return VStack(spacing: 0) {
            bandButton(
                symbol: AppSymbol.returnToList, label: String(localized: "Return to list", bundle: .module),
                id: "tosPlayer.returnToListButton", filled: false
            ) { tosState.minimize() }
            if !store.settings.landscapeAlwaysPlay {
                bandButton(
                    symbol: AppSymbol.toPortrait, label: String(localized: "Portrait", bundle: .module),
                    id: "tosPlayer.orientationButton", filled: true
                ) { variantDRequestPortrait() }
            }
            Spacer(minLength: 0)
            railSeekButton(vm: vm, forward: false)
            playPauseButton(vm: vm, diameter: PlayerDMetrics.target)
            railSeekButton(vm: vm, forward: true)
            if toastActive {
                bandToasts(vm: vm)
            } else {
                captionsButton(showsTitle: false)
            }
            bandButton(
                symbol: AppSymbol.touchLock, label: String(localized: "Lock controls", bundle: .module),
                id: "tosPlayer.touchLockButton", filled: true
            ) {
                chrome.lock()
                menuHeld = false
            }
            Spacer(minLength: 0)
            variantDMoreMenu(vm: vm, diameter: PlayerDMetrics.target)
        }
        .transition(.opacity)
    }

    /// SponsorBlock prompts as icon buttons in the band (landscape): the band is too narrow for text.
    @ViewBuilder
    private func bandToasts(vm: TOSPlayerViewModel) -> some View {
        if let seg = vm.currentToastSegment {
            bandButton(
                symbol: "forward.fill", label: skipLabel(for: seg.category), id: "tosPlayer.skipToast", filled: true
            ) {
                vm.seekTo(seg.end)
                vm.currentToastSegment = nil
            }
        }
        if let seg = vm.recentAutoSkip {
            bandButton(
                symbol: "arrow.uturn.backward", label: "\(skippedLabel(for: seg.category)) — Undo",
                id: "tosPlayer.undoAutoSkipToast", filled: true
            ) { vm.undoAutoSkip() }
        }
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
            .frame(width: PlayerDMetrics.target, height: PlayerDMetrics.target)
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
                Text(title).lineLimit(1).minimumScaleFactor(0.7)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .frame(minHeight: PlayerDMetrics.target)
            .background(PlayerDMetrics.neutralFill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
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
            .frame(width: diameter, height: diameter)
        }
        .buttonStyle(.plain)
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
                forward ? AppSymbol.seekForward(seconds) : AppSymbol.seekBack(seconds), diameter: 48, font: 24)
        }
        .buttonStyle(.plain)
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
        .accessibilityLabel(seekLabel(forward: forward))
        .accessibilityIdentifier(forward ? "tosPlayer.seekForwardButton" : "tosPlayer.seekBackButton")
    }

    /// CC is shown but disabled: the embed exposes no captions command, so captions are chosen in
    /// the YouTube player's own settings. A disabled control with that hint is the honest version.
    @ViewBuilder
    private func captionsButton(showsTitle: Bool) -> some View {
        Button {
        } label: {
            if showsTitle {
                HStack(spacing: AppMetrics.Spacing.xSmall) {
                    Image(systemName: AppSymbol.captions)
                    Text("CC")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, AppMetrics.Spacing.medium)
                .frame(minHeight: PlayerDMetrics.target)
                .background(PlayerDMetrics.neutralFill, in: Capsule())
                .contentShape(Capsule())
            } else {
                iconCircle(AppSymbol.captions, diameter: TOSDMetrics.bandIconDiameter)
            }
        }
        .buttonStyle(.plain)
        .disabled(true)
        .opacity(AppMetrics.disabledOpacity)
        .accessibilityLabel(Text("Captions", bundle: .module))
        .accessibilityHint(Text("Captions are in the YouTube player's settings", bundle: .module))
        .accessibilityIdentifier("tosPlayer.captionsButton")
    }

    /// More: speed, previous and next video, then the existing more-menu rows.
    private func variantDMoreMenu(vm: TOSPlayerViewModel, diameter: CGFloat) -> some View {
        Menu {
            Menu {
                speedMenuItems(vm: vm)
            } label: {
                Label(speedLabel(for: store.settings.playbackSpeed), systemImage: "speedometer")
            }
            .accessibilityIdentifier("tosPlayer.speedButton")
            Button {
                vm.playPrevious()
            } label: {
                Label(String(localized: "Previous video", bundle: .module), systemImage: AppSymbol.previousTrack)
            }
            .disabled(!vm.hasPrevious)
            .accessibilityIdentifier("tosPlayer.previousButton")
            Button {
                vm.playNext()
            } label: {
                Label(String(localized: "Next video", bundle: .module), systemImage: AppSymbol.nextTrack)
            }
            .disabled(!vm.hasNext)
            .accessibilityIdentifier("tosPlayer.nextButton")
            Divider()
            moreMenuItems(vm: vm)
        } label: {
            iconCircle(
                AppSymbol.more,
                diameter: layoutIsLandscape ? TOSDMetrics.bandIconDiameter : diameter - 4)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        // A Menu reports neither open nor close; a press holds the band for a while.
        .simultaneousGesture(
            TapGesture().onEnded {
                menuHeld = true
                chromeActivity += 1
            }
        )
        .accessibilityLabel(Text("More", bundle: .module))
        .accessibilityIdentifier("tosPlayer.moreButton")
    }
}
#endif
