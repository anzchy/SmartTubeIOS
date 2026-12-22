#if os(iOS)
import AVKit
import SmartTubeIOSCore
import SwiftUI
import UIKit

// MARK: - Variant D player controls (#13)
//
// iPhone control layout from docs/design/smarttube-ios-design-style.md §11.
//
//  - Portrait: title and channel above a 16:9 video; scrubber, transport rows and a
//    Back / CC / Landscape / More row below it. Always visible.
//  - Landscape: the `PlayerChrome` state machine (controls, clean viewing, touch lock).
//    Controls show a right rail; clean viewing shows only the video; the lock shows only a
//    centred unlock button.
//
// iPad, macOS and tvOS keep the legacy `PlayerControlsOverlay`.

enum PlayerDMetrics {
    /// Title and channel block above the portrait video.
    /// Base height; callers scale it with the text size. Fits the title and a 44 pt channel target.
    static let headerHeight: CGFloat = 72
    static let videoAspect: CGFloat = EmbedPlayerLayout.aspectRatio
    static let transportDiameter: CGFloat = 48
    static let seekDiameter: CGFloat = 46
    static let unlockDiameter: CGFloat = 72
    /// Compact controls sit on the video, so they keep the minimum touch target and no more.
    static let target = AppMetrics.minTouchTarget
    static let neutralFill = Color.white.opacity(0.18)
    /// Space the landscape bottom bar takes above the safe area; keeps captions clear of it.
    static let landscapeCaptionClearance: CGFloat = 150
    static let portraitCaptionClearance: CGFloat = 8
    static let cleanCaptionClearance: CGFloat = 24
}

/// Restarts the landscape inactivity timer whenever one of its inputs changes.
struct PlayerDTimerKey: Equatable {
    var autoHides: Bool
    var mode: PlayerChromeMode
    var activity: Int
}

// MARK: - PlayerView glue

extension PlayerView {

    /// Variant D is the iPhone layout; iPad keeps the legacy overlay.
    var usesVariantD: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    /// Whether the visible title block (not the hidden accessibility label) is on screen.
    var variantDShowsTitle: Bool {
        usesVariantD && chrome.mode != .locked && (!variantDLandscape || chrome.mode == .controls)
    }

    /// A picker, sheet, scrub, running VoiceOver or a focused control holds the controls on screen.
    var variantDHoldsControls: Bool {
        showMoreMenu || showSpeedPicker || showQualityPicker || showCaptionPicker || showAudioTrackPicker
            || showSleepTimerPicker || showDescriptionSheet || showCommentsSheet || vm.isScrubbing
            || voiceOverEnabled || chromeControlFocused
    }

    var variantDTimerKey: PlayerDTimerKey {
        PlayerDTimerKey(
            autoHides: usesVariantD && variantDLandscape && chrome.autoHides,
            mode: chrome.mode,
            activity: chromeActivity)
    }

    var variantDCaptionBottomPadding: CGFloat {
        if !variantDLandscape { return PlayerDMetrics.portraitCaptionClearance }
        return chrome.mode == .controls
            ? PlayerDMetrics.landscapeCaptionClearance : PlayerDMetrics.cleanCaptionClearance
    }

    /// Waits `controlsHideTimeout` seconds of inactivity, then returns to clean viewing.
    func runVariantDInactivityTimer() async {
        guard usesVariantD, variantDLandscape, chrome.autoHides else { return }
        // UI tests that need the controls to stay put pass this flag.
        guard !ProcessInfo.processInfo.arguments.contains("--uitesting-show-controls") else { return }
        try? await Task.sleep(for: .seconds(store.settings.controlsHideTimeout))
        guard !Task.isCancelled else { return }
        chrome.inactivityElapsed()
    }

    /// A tap on the unobstructed video. Portrait controls are always visible, so only landscape reacts.
    /// `PlayerChrome` keeps the controls while paused or held.
    func variantDTapVideo() {
        guard variantDLandscape else { return }
        chrome.tapVideo()
    }

    func variantDBack() {
        if store.settings.miniPlayerEnabled { playerState.minimize() } else { playerState.stop() }
    }

    func variantDRequestLandscape() {
        portraitRequested = false
        isLandscapeLocked = true
        vm.isLandscape = true
        OrientationManager.shared.playerIsActive = true
    }

    func variantDRequestPortrait() {
        portraitRequested = true
        isLandscapeLocked = false
        vm.isLandscape = false
        OrientationManager.shared.playerIsActive = false
    }

    /// CC: off clears the track; on restores the last language, then the saved preference, then the first track.
    func variantDToggleCaptions() {
        chromeActivity += 1
        if let current = vm.selectedCaption {
            lastCaptionLanguage = current.languageCode
            vm.selectCaption(nil)
        } else if let track = CaptionTrackChoice.track(
            in: vm.availableCaptions,
            preferredLanguages: [lastCaptionLanguage, vm.settings.preferredCaptionLanguage].compactMap { $0 })
        {
            vm.selectCaption(track)
        }
    }

    /// The video, its swipe layer and its overlays. Portrait confines them to a 16:9 box under the header;
    /// landscape keeps them full-bleed. The same view tree serves both so rotation never rebuilds the surface.
    @ViewBuilder
    func variantDVideoRegion(geo: GeometryProxy) -> some View {
        let portrait = geo.size.width <= geo.size.height
        ZStack {
            // Frame the UI tests aim gestures at; it takes no touches and draws nothing. Absent while locked.
            if chrome.acceptsPlayerActions {
                // Landscape with clean chrome: the full-screen "Show controls" button covers the video, so
                // VoiceOver skips this inert frame there. UI tests still find it in every other state.
                let revealShown = !portrait && chrome.mode == .clean
                Color.clear
                    .allowsHitTesting(false)
                    .accessibilityElement()
                    .accessibilityLabel(Text("Video", bundle: .module))
                    .accessibilityHidden(revealShown)
                    .accessibilityIdentifier("player.videoSurface")
            }
            videoLayers(geo: geo)
            videoOverlays(geo: geo)
        }
        .frame(
            width: portrait ? geo.size.width : nil,
            height: portrait ? geo.size.width / PlayerDMetrics.videoAspect : nil
        )
        .mask(Rectangle().ignoresSafeArea(edges: portrait ? [] : .all))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, portrait ? variantDHeaderHeight : 0)
        // Locked: no tap, double tap, press, swipe, end card, skip toast or error button reaches the
        // player, by touch or by VoiceOver.
        .allowsHitTesting(chrome.acceptsPlayerActions)
        .accessibilityHidden(!chrome.acceptsPlayerActions)
    }

    @ViewBuilder
    func variantDChrome(geo: GeometryProxy) -> some View {
        let landscape = geo.size.width > geo.size.height
        Group {
            if chrome.mode == .locked {
                // The lock survives rotation: only the unlock shows, in either orientation.
                PlayerDUnlockButton {
                    chrome.unlock()
                }
                .transition(.opacity)
            } else if !landscape {
                variantDControls(.portrait)
            } else {
                switch chrome.mode {
                case .controls:
                    variantDControls(.landscape).transition(.opacity)
                case .clean, .locked:
                    // Nothing to see, but VoiceOver can bring the controls back.
                    Color.clear
                        .accessibilityElement()
                        .accessibilityLabel(Text("Show controls", bundle: .module))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityIdentifier("player.revealControlsButton")
                        .accessibilityAction { chrome.tapVideo() }
                        .allowsHitTesting(false)
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: chrome.mode)
    }

    private func variantDControls(_ layout: PlayerDControls.Layout) -> some View {
        PlayerDControls(
            layout: layout,
            video: video,
            vm: vm,
            pipController: $pipController,
            isPiPActive: $isPiPActive,
            showMoreMenu: $showMoreMenu,
            showQualityPicker: $showQualityPicker,
            showSpeedPicker: $showSpeedPicker,
            showAudioTrackPicker: $showAudioTrackPicker,
            showSleepTimerPicker: $showSleepTimerPicker,
            hidesOrientationButton: store.settings.landscapeAlwaysPlay,
            headerHeight: variantDHeaderHeight,
            actions: PlayerDActions(
                back: { variantDBack() },
                toLandscape: { variantDRequestLandscape() },
                toPortrait: { variantDRequestPortrait() },
                lockTouch: { chrome.lock() },
                toggleCaptions: { variantDToggleCaptions() },
                activity: { chromeActivity += 1 },
                focusChanged: { chromeControlFocused = $0 }
            )
        )
    }
}

// MARK: - Actions

struct PlayerDActions {
    var back: () -> Void
    var toLandscape: () -> Void
    var toPortrait: () -> Void
    var lockTouch: () -> Void
    var toggleCaptions: () -> Void
    /// Any control tap; restarts the inactivity timer.
    var activity: () -> Void
    /// A control gained or lost keyboard focus; focus holds the controls on screen.
    var focusChanged: (Bool) -> Void
}

// MARK: - Unlock

/// The only control while the touch lock is on.
struct PlayerDUnlockButton: View {
    var identifier = "player.touchUnlockButton"
    var diameter = PlayerDMetrics.unlockDiameter
    let action: () -> Void
    @AccessibilityFocusState private var voiceOverFocused: Bool

    var body: some View {
        Button(action: action) {
            Image(systemName: AppSymbol.touchUnlock)
                .font(.system(size: diameter * 0.39, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: diameter, height: diameter)
                .background(Color.black.opacity(0.55), in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.5), lineWidth: AppMetrics.borderWidth))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Unlock controls", bundle: .module))
        .accessibilityIdentifier(identifier)
        .accessibilityFocused($voiceOverFocused)
        .onAppear { voiceOverFocused = true }
    }
}

// MARK: - Controls

struct PlayerDControls: View {
    enum Layout { case portrait, landscape }

    let layout: Layout
    let video: Video
    let vm: PlaybackViewModel
    @Binding var pipController: AVPictureInPictureController?
    @Binding var isPiPActive: Bool
    @Binding var showMoreMenu: Bool
    @Binding var showQualityPicker: Bool
    @Binding var showSpeedPicker: Bool
    @Binding var showAudioTrackPicker: Bool
    @Binding var showSleepTimerPicker: Bool
    /// "Landscape always play" pins the player to landscape, so there is no Portrait button.
    let hidesOrientationButton: Bool
    let headerHeight: CGFloat
    let actions: PlayerDActions

    @Environment(SettingsStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var focusedControl: String?
    /// The AirPlay route picker is on screen; it is a UIKit control with no focus state of its own.
    @State private var airPlayPresenting = false

    var body: some View {
        Group {
            switch layout {
            case .portrait: portrait
            case .landscape: landscape
            }
        }
        // Any focused control, or the route picker, holds the controls on screen.
        .onChange(of: focusedControl != nil || airPlayPresenting) { _, holding in actions.focusChanged(holding) }
        // A focused control that locks or rotates away takes the controls with it: never hold them for good.
        .onDisappear { actions.focusChanged(false) }
    }

    // MARK: Portrait

    private var portrait: some View {
        VStack(spacing: 0) {
            titleBlock(capsTextSize: false)
                .padding(.horizontal, AppMetrics.Spacing.large)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: headerHeight)
            // The video sits here; PlayerView draws it under this slot.
            Color.clear
                .aspectRatio(PlayerDMetrics.videoAspect, contentMode: .fit)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            // Tall text sizes scroll the rows instead of pushing them off screen.
            ViewThatFits(in: .vertical) {
                portraitRows
                ScrollView(showsIndicators: false) { portraitRows }
            }
            Spacer(minLength: 0)
        }
    }

    private var portraitRows: some View {
        VStack(spacing: AppMetrics.Spacing.small) {
            chapterTitle
            PlayerScrubBar(vm: vm, voiceOverSeek: voiceOverSeekStep)
            timeRow
            portraitTransportRow
            portraitActionRow
            secondaryStrip
            PlayerQuickAccessRow(
                vm: vm,
                showQualityPicker: $showQualityPicker,
                showSpeedPicker: $showSpeedPicker,
                showAudioTrackPicker: $showAudioTrackPicker,
                showSleepTimerPicker: $showSleepTimerPicker,
                minHeight: PlayerDMetrics.target,
                focus: $focusedControl
            )
        }
        .padding(.bottom, AppMetrics.Spacing.large)
    }

    /// Row 1: seek back, play or pause, seek forward. Seek back sits over CC and seek forward over
    /// Landscape: both rows share `PlayerGridRow`'s four columns.
    private var portraitTransportRow: some View {
        ZStack {
            PlayerGridRow {
                Color.clear.frame(width: 1, height: 1)
                seekButton(forward: false, diameter: PlayerDMetrics.seekDiameter)
                seekButton(forward: true, diameter: PlayerDMetrics.seekDiameter)
                Color.clear.frame(width: 1, height: 1)
            }
            playPauseButton(diameter: PlayerDMetrics.transportDiameter)
        }
        .padding(.horizontal, AppMetrics.Spacing.small)
        .disabled(vm.isLoading)
        .opacity(vm.isLoading ? AppMetrics.disabledOpacity : 1)
    }

    /// Row 2: Back, CC, Landscape, More.
    private var portraitActionRow: some View {
        PlayerGridRow {
            labelledButton(
                symbol: AppSymbol.chevronLeft, title: String(localized: "Back", bundle: .module),
                id: "player.backButton"
            ) { actions.back() }
            captionsButton(showsTitle: true)
            if hidesOrientationButton {
                Color.clear.frame(width: 1, height: 1)
            } else {
                labelledButton(
                    symbol: AppSymbol.toLandscape, title: String(localized: "Landscape", bundle: .module),
                    id: "player.orientationButton"
                ) { actions.toLandscape() }
            }
            moreButton
        }
        .padding(.horizontal, AppMetrics.Spacing.small)
    }

    // MARK: Landscape

    private var landscape: some View {
        ZStack {
            LinearGradient(
                colors: [.black.opacity(0.6), .clear, .clear, .black.opacity(0.6)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            // Top bar: title, channel and the secondary controls on the left; return to the list
            // (outlined) and portrait (filled) on the right. One row, so a long title or a long
            // localization shrinks the left column instead of overlapping the buttons.
            HStack(alignment: .top, spacing: AppMetrics.Spacing.medium) {
                VStack(alignment: .leading, spacing: AppMetrics.Spacing.xSmall) {
                    titleBlock(capsTextSize: true)
                    ViewThatFits(in: .horizontal) {
                        secondaryStrip
                        ScrollView(.horizontal, showsIndicators: false) { secondaryStrip }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                topRightButtons
                    .layoutPriority(1)
            }
            .padding(.horizontal, AppMetrics.Spacing.large)
            .padding(.top, AppMetrics.Spacing.small)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            // Right rail: seek values, play or pause, CC, touch lock.
            VStack(spacing: AppMetrics.Spacing.xSmall) {
                railSeekButton(forward: false)
                playPauseButton(diameter: PlayerDMetrics.target)
                railSeekButton(forward: true)
                // One prompt slot: the SponsorBlock skip prompt takes the place of CC while it is on offer.
                if let seg = vm.currentToastSegment {
                    skipPromptButton(seg)
                } else {
                    captionsButton(showsTitle: false)
                }
                Button {
                    actions.lockTouch()
                } label: {
                    roundIcon(AppSymbol.touchLock, diameter: PlayerDMetrics.target)
                }
                .buttonStyle(.plain)
                .focused($focusedControl, equals: "player.touchLockButton")
                .accessibilityLabel(Text("Lock controls", bundle: .module))
                .accessibilityIdentifier("player.touchLockButton")
            }
            .padding(.horizontal, AppMetrics.Spacing.large)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)

            // Bottom: progress bar with More at the bottom of the rail.
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: 0) {
                    VStack(spacing: AppMetrics.Spacing.xSmall) {
                        chapterTitle
                        PlayerQuickAccessRow(
                            vm: vm,
                            showQualityPicker: $showQualityPicker,
                            showSpeedPicker: $showSpeedPicker,
                            showAudioTrackPicker: $showAudioTrackPicker,
                            showSleepTimerPicker: $showSleepTimerPicker,
                            horizontalPadding: 20,
                            minHeight: PlayerDMetrics.target,
                            focus: $focusedControl
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                        ZStack(alignment: .top) {
                            PlayerScrubBar(vm: vm, voiceOverSeek: voiceOverSeekStep)
                            timeRow.allowsHitTesting(false)
                        }
                    }
                    // The track sits 16 pt above the bar's bottom edge and More is 44 pt tall, so lifting
                    // the bar 6 pt centres More on the track without pushing it past the safe area.
                    .padding(.bottom, 6)
                    moreButton
                        .padding(.trailing, AppMetrics.Spacing.large)
                }
            }
        }
    }

    // MARK: Shared pieces

    /// Landscape keeps the text size capped: the top bar has almost no vertical room. Portrait does not,
    /// so accessibility sizes reflow into two lines there.
    private func titleBlock(capsTextSize: Bool) -> some View {
        let channelId = vm.playerInfo?.video.channelId ?? video.channelId
        let channelTitle = vm.playerInfo?.video.channelTitle ?? video.channelTitle
        return VStack(alignment: .leading, spacing: 0) {
            Text(vm.playerInfo?.video.title ?? video.title)
                .font(.headline)
                .foregroundStyle(.white)
                .lineLimit(!capsTextSize && typeSize.isAccessibilitySize ? 2 : 1)
                .accessibilityIdentifier("player.titleLabel")
            Button {
                guard let cid = channelId, !cid.isEmpty else { return }
                // Presented without a NavigationStack: post the shared notification, then dismiss.
                NotificationCenter.default.post(
                    name: .openChannel, object: nil, userInfo: ["channelId": cid])
                dismiss()
            } label: {
                Text(channelTitle)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(1)
                    .frame(minHeight: PlayerDMetrics.target, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focused($focusedControl, equals: "player.channelName")
            .accessibilityIdentifier("player.channelName")
            .disabled(channelId == nil || channelId?.isEmpty == true)
        }
        .modifier(OptionalTextSizeCap(applies: capsTextSize))
    }

    /// Return to the list (outlined) and portrait (filled).
    private var topRightButtons: some View {
        HStack(spacing: AppMetrics.Spacing.small) {
            Button {
                actions.back()
            } label: {
                Label {
                    Text("Return to list", bundle: .module)
                } icon: {
                    Image(systemName: AppSymbol.returnToList)
                }
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .foregroundStyle(.white)
                .padding(.horizontal, AppMetrics.Spacing.medium)
                .frame(minHeight: PlayerDMetrics.target)
                .overlay(Capsule().stroke(.white.opacity(0.8), lineWidth: AppMetrics.borderWidth))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .focused($focusedControl, equals: "player.returnToListButton")
            .accessibilityIdentifier("player.returnToListButton")
            if !hidesOrientationButton {
                Button {
                    actions.toPortrait()
                } label: {
                    Label {
                        Text("Portrait", bundle: .module)
                    } icon: {
                        Image(systemName: AppSymbol.toPortrait)
                    }
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .foregroundStyle(.white)
                    .padding(.horizontal, AppMetrics.Spacing.medium)
                    .frame(minHeight: PlayerDMetrics.target)
                    .background(PlayerDMetrics.neutralFill, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .focused($focusedControl, equals: "player.orientationButton")
                .accessibilityIdentifier("player.orientationButton")
            }
        }
    }

    @ViewBuilder
    private var chapterTitle: some View {
        if let chapter = vm.currentChapter {
            Text(chapter.title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var timeRow: some View {
        HStack {
            Text(formatDuration(vm.currentTime))
                .accessibilityIdentifier("player.currentTimeLabel")
            Spacer()
            Text(formatDuration(vm.duration))
                .accessibilityIdentifier("player.durationLabel")
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.white.opacity(0.8))
        .padding(.horizontal, 20)
    }

    private func roundIcon(_ symbol: String, diameter: CGFloat, font: CGFloat = 18) -> some View {
        Image(systemName: symbol)
            .font(.system(size: font, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: diameter, height: diameter)
            .background(PlayerDMetrics.neutralFill, in: Circle())
            .contentShape(Circle())
    }

    private func labelledButton(
        symbol: String, title: String, id: String, action: @escaping () -> Void
    ) -> some View {
        Button {
            action()
        } label: {
            HStack(spacing: AppMetrics.Spacing.xSmall) {
                Image(systemName: symbol)
                // Accessibility sizes keep the icon; the label still names the control.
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

    private func playPauseButton(diameter: CGFloat) -> some View {
        let symbol = vm.videoEnded ? AppSymbol.replay : (vm.isPlaying ? AppSymbol.pause : AppSymbol.play)
        let label =
            vm.videoEnded
            ? String(localized: "Replay", bundle: .module)
            : (vm.isPlaying ? String(localized: "Pause", bundle: .module) : String(localized: "Play", bundle: .module))
        return Button {
            actions.activity()
            vm.togglePlayPause()
        } label: {
            roundIcon(symbol, diameter: diameter, font: diameter > PlayerDMetrics.target ? 26 : 20)
        }
        .buttonStyle(.plain)
        .focused($focusedControl, equals: "player.playPauseButton")
        .accessibilityLabel(label)
        .accessibilityIdentifier("player.playPauseButton")
    }

    /// The user's seek steps, for the scrub bar's VoiceOver increment and decrement.
    private var voiceOverSeekStep: PlayerScrubVoiceOver.Step {
        .init(forward: TimeInterval(seekSeconds(forward: true)), back: TimeInterval(seekSeconds(forward: false)))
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

    /// Portrait seek: the numbered SF Symbol glyph in a round control.
    private func seekButton(forward: Bool, diameter: CGFloat) -> some View {
        let seconds = seekSeconds(forward: forward)
        return Button {
            actions.activity()
            vm.seekRelative(seconds: forward ? Double(seconds) : -Double(seconds))
        } label: {
            roundIcon(
                forward ? AppSymbol.seekForward(seconds) : AppSymbol.seekBack(seconds),
                diameter: diameter, font: 24)
        }
        .buttonStyle(.plain)
        .focused($focusedControl, equals: forward ? "player.seekForwardButton" : "player.seekBackButton")
        .accessibilityLabel(seekLabel(forward: forward))
        .accessibilityIdentifier(forward ? "player.seekForwardButton" : "player.seekBackButton")
    }

    /// Landscape seek: the explicit signed value on the rail.
    private func railSeekButton(forward: Bool) -> some View {
        let seconds = seekSeconds(forward: forward)
        return Button {
            actions.activity()
            vm.seekRelative(seconds: forward ? Double(seconds) : -Double(seconds))
        } label: {
            Text(forward ? "+\(seconds)" : "\u{2212}\(seconds)")
                .font(.callout.weight(.bold).monospacedDigit())
                .foregroundStyle(.white)
                .minimumScaleFactor(0.7)
                .frame(width: PlayerDMetrics.target, height: PlayerDMetrics.target)
                .background(PlayerDMetrics.neutralFill, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focused($focusedControl, equals: forward ? "player.seekForwardButton" : "player.seekBackButton")
        .accessibilityLabel(seekLabel(forward: forward))
        .accessibilityIdentifier(forward ? "player.seekForwardButton" : "player.seekBackButton")
    }

    private func skipPromptButton(_ seg: SponsorSegment) -> some View {
        Button {
            actions.activity()
            vm.skipToastSegment()
        } label: {
            Image(systemName: AppSymbol.skipSegment)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: PlayerDMetrics.target, height: PlayerDMetrics.target)
                .background(seg.category.color.opacity(0.85), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focused($focusedControl, equals: "player.skipPromptButton")
        .accessibilityLabel("Skip \(seg.category.displayName)")
        .accessibilityIdentifier("player.skipPromptButton")
    }

    /// CC toggles captions. Without a caption track it is disabled and says why.
    @ViewBuilder
    private func captionsButton(showsTitle: Bool) -> some View {
        let available = !vm.availableCaptions.isEmpty
        let on = vm.selectedCaption != nil
        Button {
            actions.toggleCaptions()
        } label: {
            if showsTitle {
                HStack(spacing: AppMetrics.Spacing.xSmall) {
                    Image(systemName: on ? AppSymbol.captionsOn : AppSymbol.captions)
                    if !typeSize.isAccessibilitySize { Text("CC", bundle: .module) }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, AppMetrics.Spacing.medium)
                .frame(minWidth: PlayerDMetrics.target, minHeight: PlayerDMetrics.target)
                .background(PlayerDMetrics.neutralFill, in: Capsule())
                .contentShape(Capsule())
            } else {
                roundIcon(on ? AppSymbol.captionsOn : AppSymbol.captions, diameter: PlayerDMetrics.target)
            }
        }
        .buttonStyle(.plain)
        .disabled(!available)
        .focused($focusedControl, equals: "player.captionsButton")
        .opacity(available ? 1 : AppMetrics.disabledOpacity)
        .accessibilityLabel(Text("Captions", bundle: .module))
        .accessibilityValue(
            on ? Text("On", bundle: .module) : Text("Off", bundle: .module)
        )
        .accessibilityHint(available ? Text("") : Text("No captions available for this video", bundle: .module))
        .accessibilityIdentifier("player.captionsButton")
    }

    private var moreButton: some View {
        Button {
            actions.activity()
            showMoreMenu = true
        } label: {
            roundIcon(AppSymbol.more, diameter: PlayerDMetrics.target)
        }
        .buttonStyle(.plain)
        .focused($focusedControl, equals: "player.moreButton")
        .accessibilityLabel(Text("More", bundle: .module))
        .accessibilityIdentifier("player.moreButton")
    }

    // MARK: Secondary controls

    /// Previous and next video, chapters, Picture in Picture, AirPlay and audio-only.
    private var secondaryStrip: some View {
        HStack(spacing: AppMetrics.Spacing.xSmall) {
            stripButton(
                symbol: AppSymbol.previousTrack, label: String(localized: "Previous video", bundle: .module),
                id: "player.prevBtn", enabled: vm.hasPrevious && !vm.isLoading
            ) { vm.playPrevious() }
            if !vm.chapters.isEmpty {
                stripButton(
                    symbol: AppSymbol.previousChapter,
                    label: String(localized: "Previous chapter", bundle: .module),
                    id: "player.prevChapterBtn", enabled: vm.hasPreviousChapter && !vm.isLoading
                ) { vm.skipToPreviousChapter() }
                stripButton(
                    symbol: AppSymbol.nextChapter, label: String(localized: "Next chapter", bundle: .module),
                    id: "player.nextChapterBtn", enabled: vm.hasNextChapter && !vm.isLoading
                ) { vm.skipToNextChapter() }
            }
            stripButton(
                symbol: AppSymbol.nextTrack, label: String(localized: "Next video", bundle: .module),
                id: "player.nextBtn", enabled: vm.hasNext
            ) { vm.playNext() }
            if store.settings.pipEnabled, let pip = pipController {
                stripButton(
                    symbol: isPiPActive ? AppSymbol.pipExit : AppSymbol.pipEnter,
                    label: String(localized: "Picture in Picture", bundle: .module),
                    id: "player.pipButton", enabled: true
                ) {
                    if isPiPActive { pip.stopPictureInPicture() } else { pip.startPictureInPicture() }
                }
            }
            AirPlayRoutePickerView(onPresentationChange: { airPlayPresenting = $0 })
                .frame(width: PlayerDMetrics.target, height: PlayerDMetrics.target)
                .accessibilityLabel(Text("AirPlay", bundle: .module))
                .accessibilityIdentifier("player.airPlayButton")
            Button {
                actions.activity()
                vm.toggleAudioOnlyLive()
                store.settings.audioOnlyMode = vm.isAudioOnlyMode
            } label: {
                Image(systemName: store.settings.audioOnlyMode ? AppSymbol.videoMode : AppSymbol.audioOnly)
                    .font(.system(size: 18))
                    .foregroundStyle(store.settings.audioOnlyMode ? Color.accentColor : .white)
                    .frame(width: PlayerDMetrics.target, height: PlayerDMetrics.target)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focused($focusedControl, equals: "player.audioOnlyButton")
            .accessibilityLabel(Text("Audio only", bundle: .module))
            .accessibilityIdentifier("player.audioOnlyButton")
        }
    }

    private func stripButton(
        symbol: String, label: String, id: String, enabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button {
            actions.activity()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .foregroundStyle(enabled ? .white : .white.opacity(0.3))
                .frame(width: PlayerDMetrics.target, height: PlayerDMetrics.target)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .focused($focusedControl, equals: id)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

// MARK: - Layout helpers

/// Places up to four views in the shared portrait columns (`PlayerControlColumns`), each centred in its column.
struct PlayerGridRow: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        let widths = PlayerControlColumns.widths(total: width)
        let height = zip(subviews, widths).map { $0.sizeThatFits(.init(width: $1, height: nil)).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = PlayerControlColumns.widths(total: bounds.width)
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths) {
            subview.place(
                at: CGPoint(x: x + width / 2, y: bounds.midY), anchor: .center,
                proposal: .init(width: width, height: nil))
            x += width
        }
    }
}

/// Caps Dynamic Type for the landscape top bar only.
struct OptionalTextSizeCap: ViewModifier {
    let applies: Bool

    func body(content: Content) -> some View {
        if applies {
            content.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        } else {
            content
        }
    }
}
#endif
