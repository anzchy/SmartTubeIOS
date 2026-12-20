import SmartTubeIOSCore
import SwiftUI
import os

private let focusLog = Logger(subsystem: "com.smarttube", category: "focus")
private let feedLog = Logger(subsystem: "com.smarttube", category: "feed")

// MARK: - Notification names

extension Notification.Name {
    /// Posted when the user selects "Open Channel" from a video's context menu.
    /// userInfo keys: "channelId", "channelTitle"
    static let openChannel = Notification.Name("com.smarttube.openChannel")
    /// Posted by the Find channels empty-state CTA: open Search with an empty, focused field and default filters
    /// (#9).
    static let findChannels = Notification.Name("com.smarttube.findChannels")
    // hideVideoFromFeed and hideChannelFromFeed are defined in SmartTubeIOSCore/FeedFeedbackNotifications.swift
}

// MARK: - VideoCardView
//
// A card showing a video thumbnail, title, channel and metadata.
// Adapts its layout for list (compact) and grid (default) modes.

public struct VideoCardView: View {
    public let video: Video
    public var compact: Bool = false
    /// When set, this is the `playlistId` of the list the user is currently browsing.
    /// Pass `"WL"` when inside the Watch Later playlist so the context menu shows
    /// "Remove from Watch Later" instead of "Save to Watch Later".
    public var currentPlaylistId: String? = nil
    /// Called when the user opens the card: the play button (thumbnail + title) and card padding on iOS (#4),
    /// the Select press on tvOS, a click on macOS.
    public var onSelect: (() -> Void)? = nil

    @Environment(AuthService.self) private var authService
    @Environment(SettingsStore.self) private var store
    @Environment(\.innerTubeAPI) private var api
    @State private var localProgress: Double?
    #if os(iOS)
    /// The `···` video actions sheet (#8).
    @State private var showsActionSheet = false
    #else
    @State private var watchLaterAlert: DownloadAlertItem?
    @State private var playlistPickerMode: PlaylistPickerSheet.Mode?
    #endif
    /// Index into `video.thumbnailFallbackURLs`. -1 = use primary `thumbnailURL`.
    @State private var thumbnailFallbackIndex: Int = -1
    /// The cover URL that is currently displayed; the play glyph shows only while it matches the requested
    /// URL (#4). Missing, loading and failed covers are #5.
    @State private var loadedThumbnailURL: URL?
    #if os(iOS)
    @Environment(\.videoCardElevated) private var elevated
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    #endif
    #if !os(tvOS)
    #if ENABLE_DOWNLOADS
    @Environment(VideoDownloadService.self) private var downloadService
    #endif
    #endif
    #if os(tvOS)
    @FocusState private var isFocused: Bool
    #endif

    private var effectiveProgress: Double? {
        localProgress ?? video.watchProgress
    }

    /// #125: falls back to `video.playlistId` when the caller doesn't explicitly pass
    /// `currentPlaylistId` (e.g. the "Watch Later" home tab, which renders through the
    /// generic BrowseView grid that has no per-card playlist context of its own) — lets
    /// Remove/Move-to-Playlist actions work there too, not just from PlaylistView.
    private var effectivePlaylistId: String? {
        currentPlaylistId ?? video.playlistId
    }

    public init(video: Video, compact: Bool = false, currentPlaylistId: String? = nil, onSelect: (() -> Void)? = nil) {
        self.video = video
        self.compact = compact
        self.currentPlaylistId = currentPlaylistId
        self.onSelect = onSelect
    }

    // MARK: - Shared card content (tasks + context menu)
    // Extracted so the tvOS body can wrap it in a Button (which handles the
    // Select button press natively) while iOS continues using the bare view.

    private var cardContent: some View {
        Group {
            if compact {
                compactLayout
            } else {
                gridLayout
            }
        }
        .task {
            localProgress = await VideoStateStore.shared.state(for: video.id)?.watchedFraction
        }
        .task(id: video.id) {
            await VideoPreloadCache.shared.prefetch(
                videoId: video.id,
                sponsorCategories: store.settings.activeSponsorCategories,
                authToken: authService.accessToken,
                priority: .visible
            )
            // Pre-warm BotGuardWebViewRunner when cards scroll into view so the
            // WKWebView youtube.com context is ready before the user taps. Only
            // runs once — isReady short-circuits all subsequent calls (~0ms).
            // fix16: Await BotGuard BEFORE preWarm so its SOCS cookie is in the shared
            // .default() WKWebView data store before extractHLSURL creates its WKWebView.
            // Without this, uN7uKLsGRWw (rqh=1) hits a GDPR redirect on a cold data store
            // and times out at 40 s. With the SOCS cookie already set, extraction is ~2 s.
            // BotGuard.prepare() is idempotent (no-op if already ready, or coalescences with
            // an ongoing task), so all card tasks joining the same prepare() call pay ≤8 s
            // total — not per-card.
            #if canImport(WebKit)
            await BotGuardWebViewRunner.shared.prepare()
            // iOS uses TOS player (WKWebView embed) by default — HLS URLs are never
            // consumed there, so pre-warming the HLS extractor is pure waste and the
            // primary source of the SlowLoad NON_FATAL (4497ms per card on scroll).
            // Mac/tvOS still use AVPlayer and need the pre-warm.
            #if !os(iOS)
            if !video.isShort
                && YouTubeWebViewHLSExtractor.activePreWarmLoops < YouTubeWebViewHLSExtractor.maxPreWarmLoops
            {
                YouTubeWebViewHLSExtractor.activePreWarmLoops += 1
                defer { YouTubeWebViewHLSExtractor.activePreWarmLoops -= 1 }
                let videoId = video.id
                outer: while !Task.isCancelled {
                    if await VideoPreloadCache.shared.cachedWKHLSURL(for: videoId) == nil {
                        await YouTubeWebViewHLSExtractor.preWarm(videoId: videoId)
                    }
                    let hasCachedURL = await VideoPreloadCache.shared.cachedWKHLSURL(for: videoId) != nil
                    let hasCachedPot = await VideoPreloadCache.shared.cachedPoToken(for: videoId) != nil
                    if hasCachedURL && !hasCachedPot && !YouTubeWebViewHLSExtractor.isPreWarming {
                        YouTubeWebViewHLSExtractor.isPreWarming = true
                        if let freshURL = await YouTubeWebViewHLSExtractor.shared.serialExtract(videoId: videoId) {
                            let freshPot = YouTubeWebViewHLSExtractor.shared.extractedPoToken
                            await VideoPreloadCache.shared.store(
                                wkHLSManifestURL: freshURL, for: videoId, isPreWarm: true)
                            if let pot = freshPot {
                                await VideoPreloadCache.shared.store(wkHLSPoToken: pot, for: videoId)
                            }
                        }
                        YouTubeWebViewHLSExtractor.isPreWarming = false
                    }
                    CFNotificationCenterPostNotification(
                        CFNotificationCenterGetDarwinNotifyCenter(),
                        CFNotificationName("com.void.smarttube.player.prewarm.done.\(videoId)" as CFString),
                        nil, nil, true
                    )
                    do {
                        try await Task.sleep(nanoseconds: 30_000_000_000)
                    } catch {
                        break outer
                    }
                    let stillCached = await VideoPreloadCache.shared.cachedWKHLSURL(for: videoId) != nil
                    if stillCached { break outer }
                }
            }
            #endif
            #endif
        }
        #if os(iOS)
        // #8: long press and `···` share one action list, handlers and confirmation.
        .modifier(
            VideoActionsModifier(
                video: video, context: actionContext, isSheetPresented: $showsActionSheet,
                preview: { contextPreview }))
        #else
        .modifier(VideoActionsMenu(enabled: true, actions: { videoActions }, preview: { contextPreview }))
        #endif
        #if !os(tvOS)
        // Download state is observed at app-root level (RootView) so the alert
        // survives context menu dismiss animations that would otherwise reset
        // the card-level @State. Only the button label/disabled state is read here.
        .padding(0)  // zero-effect modifier to keep the view chain well-typed
        #endif
    }

    // MARK: - Video actions

    /// Playlist container cards (Playlists section: `id == playlistId`; Watch Later / Liked) open playlist
    /// details and carry no video-only actions (#4).
    private var isPlaylistContainer: Bool {
        video.id == "WL" || video.id == "LL" || (video.playlistId != nil && video.playlistId == video.id)
    }

    #if os(iOS)
    /// What decides the card's actions; `VideoActionPolicy` turns it into the list (#8).
    private var actionContext: VideoActionContext {
        VideoActionContext(
            card: .video, isSignedIn: authService.isSignedIn, hasShareURL: video.shareURL != nil,
            hasChannel: !(video.channelId ?? "").isEmpty, playlistId: effectivePlaylistId,
            isUpcoming: video.isUpcoming, isPlaylistContainer: isPlaylistContainer,
            supportsDownloads: VideoActionsModifier<EmptyView>.downloadsEnabled)
    }
    #else
    /// tvOS and native macOS keep their long-press menu unchanged (#8 is iOS only).
    private var offersPlaybackActions: Bool { true }

    /// The tvOS and native macOS long-press actions.
    @ViewBuilder
    private var videoActions: some View {
        #if !os(tvOS)
        if let shareURL = video.shareURL {
            ShareLink(item: shareURL) {
                Label("Share", systemImage: AppSymbol.share)
            }
        }
        #endif
        if let channelId = video.channelId, !channelId.isEmpty {
            Button {
                NotificationCenter.default.post(
                    name: .openChannel,
                    object: nil,
                    userInfo: ["channelId": channelId, "channelTitle": video.channelTitle]
                )
            } label: {
                Label("Open Channel", systemImage: AppSymbol.personRectangle)
            }
        }
        if authService.isSignedIn {
            if effectivePlaylistId == "WL" {
                Button(role: .destructive) {
                    // Removal is keyed by setVideoId (the playlist-entry token), not the
                    // video ID — see InnerTubeAPI+Social.swift's removeFromWatchLater (#122).
                    // It's only populated when this card came from browsing the WL playlist
                    // itself, which is the only place this button is shown.
                    // A video saved this session may be listed before YouTube indexed it,
                    // without its own token; use the one returned when it was saved.
                    guard
                        let setVideoId = video.setVideoId
                            ?? WatchLaterMembershipStore.shared.setVideoId(for: video.id)
                    else {
                        watchLaterAlert = DownloadAlertItem(
                            title: String(localized: "Could Not Remove", bundle: .module),
                            message: String(
                                localized: "Missing playlist entry information for \"\(video.title)\".",
                                bundle: .module)
                        )
                        return
                    }
                    Task {
                        do {
                            try await api.removeFromWatchLater(setVideoId: setVideoId)
                            WatchLaterMembershipStore.shared.markRemoved(video.id)
                            watchLaterAlert = DownloadAlertItem(
                                title: String(localized: "Removed from Watch Later", bundle: .module),
                                message: String(
                                    localized: "\"\(video.title)\" was removed from your Watch Later playlist.",
                                    bundle: .module)
                            )
                        } catch {
                            watchLaterAlert = DownloadAlertItem(
                                title: String(localized: "Could Not Remove", bundle: .module),
                                message: error.localizedDescription
                            )
                        }
                    }
                } label: {
                    Label("Remove from Watch Later", systemImage: AppSymbol.watchLater)
                }
            } else {
                Button {
                    Task {
                        do {
                            let setVideoId = try await api.addToWatchLater(videoId: video.id)
                            WatchLaterMembershipStore.shared.markSaved(video, setVideoId: setVideoId)
                            watchLaterAlert = DownloadAlertItem(
                                title: String(localized: "Saved to Watch Later", bundle: .module),
                                message: String(
                                    localized: "\"\(video.title)\" was added to your Watch Later playlist.",
                                    bundle: .module)
                            )
                        } catch {
                            watchLaterAlert = DownloadAlertItem(
                                title: String(localized: "Could Not Save", bundle: .module),
                                message: error.localizedDescription
                            )
                        }
                    }
                } label: {
                    Label("Save to Watch Later", systemImage: AppSymbol.watchLater)
                }
            }
            Button {
                playlistPickerMode = .copy
            } label: {
                Label("Copy to Playlist", systemImage: "rectangle.stack.badge.plus")
            }
            if effectivePlaylistId != nil {
                Button {
                    playlistPickerMode = .move
                } label: {
                    Label("Move to Playlist", systemImage: "arrow.right.circle")
                }
            }
        }
        if offersPlaybackActions {
            Button {
                Task { await CurrentQueueStore.shared.append(video) }
            } label: {
                Label("Add to Queue", systemImage: "text.badge.plus")
            }
            Button {
                Task {
                    let count = await CurrentQueueStore.shared.videos.count
                    await CurrentQueueStore.shared.insertNext(video, afterIndex: count - 1)
                }
            } label: {
                Label("Play Next", systemImage: "text.insert")
            }
        }
        if authService.isSignedIn {
            Button(role: .destructive) {
                Task {
                    if let token = video.notInterestedToken {
                        try? await api.sendFeedback(token: token)
                    } else {
                        try? await api.sendFeedbackForVideo(videoId: video.id, iconType: "NOT_INTERESTED")
                    }
                    NotificationCenter.default.post(
                        name: .hideVideoFromFeed,
                        object: nil,
                        userInfo: ["videoId": video.id]
                    )
                }
            } label: {
                Label("Not Interested", systemImage: "hand.raised")
            }
            if let channelId = video.channelId, !channelId.isEmpty {
                Button(role: .destructive) {
                    Task {
                        if let token = video.hideChannelToken {
                            try? await api.sendFeedback(token: token)
                        } else {
                            try? await api.sendFeedbackForVideo(videoId: video.id, iconType: "BLOCK_CHANNEL")
                        }
                        store.settings.blockedChannels[channelId] = video.channelTitle
                        NotificationCenter.default.post(
                            name: .hideChannelFromFeed,
                            object: nil,
                            userInfo: ["channelId": channelId]
                        )
                    }
                } label: {
                    Label("Don't Recommend Channel", systemImage: "person.slash")
                }
            }
        }
        #if !os(tvOS) && ENABLE_DOWNLOADS
        if offersPlaybackActions {
            Button {
                downloadService.download(video: video)
            } label: {
                if downloadService.state.isActive {
                    Label("Downloading…", systemImage: AppSymbol.download)
                } else {
                    Label("Download to Gallery", systemImage: AppSymbol.download)
                }
            }
            .disabled(downloadService.state.isActive)
        }
        #endif
    }
    #endif

    private var contextPreview: some View {
        Group {
            if compact {
                compactLayout
            } else {
                gridLayout
            }
        }
        .padding(12)
        .frame(width: 300)
        .background(.background)
    }

    // MARK: - Body

    public var body: some View {
        #if os(tvOS)
        // Modifier order is critical on tvOS:
        //
        //   cardContent  (contains .contextMenu — handles long press)
        //       .focusable()          — registers view with focus engine (D-pad navigation)
        //       .onTapGesture { }     — fires on Select press (outermost → receives event first)
        //       .focused($isFocused)  — tracks focus state (does not consume events)
        //
        // Why this order works:
        // • .onTapGesture outermost → Select button press fires the action.
        //   (.focusable() outermost broke Select because the focus engine intercepted
        //    the primary-action event before the inner tap gesture could see it.)
        // • .contextMenu innermost, co-located in the same modifier chain as
        //   .onTapGesture → SwiftUI's gesture arbiter can cancel the pending tap
        //   recogniser when it detects a long press, so long press shows the menu
        //   without also playing the video.
        // • .focusable() between contextMenu and onTapGesture keeps the view in the
        //   focus engine so D-pad UP/DOWN can reach it.
        cardContent
            .focusable()
            .onTapGesture { onSelect?() }
            .focused($isFocused)
            .onAppear { feedLog.info("[feed] id=\(self.video.id) title=\(self.video.title)") }
            .onChange(of: isFocused) { _, newValue in
                focusLog.info("[VideoCard] isFocused=\(newValue) id=\(self.video.id)")
                #if canImport(WebKit)
                if newValue, !video.isShort {
                    let videoId = video.id
                    Task(priority: .background) {
                        await YouTubeWebViewHLSExtractor.preWarm(videoId: videoId)
                    }
                }
                #endif
            }
            .shadow(color: isFocused ? .white.opacity(0.9) : .clear, radius: 18, x: 0, y: 0)
            .scaleEffect(isFocused ? 1.08 : 1.0)
            .zIndex(isFocused ? 1 : 0)
            .animation(.easeInOut(duration: 0.15), value: isFocused)
            .alert(item: $watchLaterAlert) { item in
                Alert(title: Text(item.title), message: Text(item.message), dismissButton: .default(Text("OK")))
            }
            .sheet(item: $playlistPickerMode) { mode in
                PlaylistPickerSheet(
                    mode: mode, video: video, sourcePlaylistId: effectivePlaylistId, api: api,
                    onFinished: handlePlaylistPickerResult
                )
            }
        #elseif os(macOS)
        cardContent
            // macOS keeps the pre-#4 layout; the whole card is the click target.
            .modifier(SelectTap(action: onSelect))
            .onAppear { feedLog.info("[feed] id=\(self.video.id) title=\(self.video.title)") }
            .alert(item: $watchLaterAlert) { item in
                Alert(title: Text(item.title), message: Text(item.message), dismissButton: .default(Text("OK")))
            }
            .sheet(item: $playlistPickerMode) { mode in
                PlaylistPickerSheet(
                    mode: mode, video: video, sourcePlaylistId: effectivePlaylistId, api: api,
                    onFinished: handlePlaylistPickerResult
                )
            }
        #else
        // iOS: results, the playlist picker and confirmations live in `VideoActionsModifier` (#8).
        cardContent
            .onAppear { feedLog.info("[feed] id=\(self.video.id) title=\(self.video.title)") }
        #endif
    }

    #if !os(iOS)
    private func handlePlaylistPickerResult(_ result: Result<PlaylistInfo, Error>) {
        switch result {
        case .success(let playlist):
            watchLaterAlert = DownloadAlertItem(
                title: String(localized: "Added to Playlist", bundle: .module),
                message: String(
                    localized: "\"\(video.title)\" was added to \"\(playlist.title)\".", bundle: .module)
            )
        case .failure(let error):
            watchLaterAlert = DownloadAlertItem(
                title: String(localized: "Could Not Update Playlist", bundle: .module),
                message: error.localizedDescription
            )
        }
    }
    #endif

    // MARK: Layout dispatch

    /// iOS uses the #4 card (one play button, separate channel and `···` controls); tvOS and macOS keep
    /// the previous layout unchanged.
    @ViewBuilder
    private var gridLayout: some View {
        #if os(iOS)
        iosGridLayout
        #else
        legacyGridLayout
        #endif
    }

    @ViewBuilder
    private var compactLayout: some View {
        #if os(iOS)
        // The compact row fits its metadata into a fixed 44 pt strip; at accessibility sizes the full-width
        // card gives the title and the stacked metadata room (#14).
        if dynamicTypeSize.isAccessibilitySize {
            iosGridLayout
        } else {
            iosCompactLayout
        }
        #else
        legacyCompactLayout
        #endif
    }

    // MARK: Grid layout (tvOS/macOS)

    private var legacyGridLayout: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay(thumbnailView.clipped())
                .overlay(alignment: .bottom) {
                    if let progress = effectiveProgress, progress > 0 {
                        watchProgressBar(progress)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .bottomTrailing) {
                    let dur = video.formattedDuration
                    if !dur.isEmpty { durationBadge(dur) }
                }
                .overlay(alignment: .bottomLeading) {
                    if let label = uploadDateLabel { durationBadge(label) }
                }
                .overlay(alignment: .topLeading) {
                    if video.isLive { liveBadge }
                }
                .overlay(alignment: .topTrailing) {
                    if WatchLaterMembershipStore.shared.contains(video.id) { watchLaterSavedBadge }
                }

            VStack(alignment: .leading, spacing: 2) {
                Text(displayTitle)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(2, reservesSpace: true)
                    .accessibilityIdentifier("video.card.title")
                Text(video.channelTitle)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                    .lineLimit(1)
                    .onTapGesture {
                        guard let channelId = video.channelId, !channelId.isEmpty else { return }
                        NotificationCenter.default.post(
                            name: .openChannel,
                            object: nil,
                            userInfo: ["channelId": channelId, "channelTitle": video.channelTitle]
                        )
                    }
                    .accessibilityIdentifier("video.card.channelName")
                HStack(spacing: 4) {
                    let vc = video.formattedViewCount
                    if !vc.isEmpty { Text(vc) }
                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 2)
        }
        // #153: without an explicit content shape, SwiftUI's default hit-test area for this
        // compound view can leave gaps (the VStack spacing, padding) untappable — invisible on
        // iOS/tvOS where touches are more forgiving, but very noticeable with a precise mouse
        // pointer on macOS. The caller (VideoGridSection) attaches its whole-card tap gesture
        // externally, so it needs this view's own hit-test region to cover its full frame.
        .contentShape(Rectangle())
    }

    // MARK: Compact (list) layout (tvOS/macOS)

    private var legacyCompactLayout: some View {
        HStack(alignment: .top, spacing: 10) {
            thumbnailView
                .frame(width: 120, height: 68)
                .overlay(alignment: .bottom) {
                    if let progress = effectiveProgress, progress > 0 {
                        watchProgressBar(progress)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(alignment: .bottomTrailing) {
                    let dur = video.formattedDuration
                    if !dur.isEmpty { durationBadge(dur) }
                }
                .overlay(alignment: .bottomLeading) {
                    if let label = uploadDateLabel { durationBadge(label) }
                }
                .overlay(alignment: .topTrailing) {
                    if WatchLaterMembershipStore.shared.contains(video.id) { watchLaterSavedBadge }
                }
            VStack(alignment: .leading, spacing: 3) {
                Text(displayTitle)
                    .font(.subheadline)
                    .lineLimit(2)
                    .accessibilityIdentifier("video.card.title")
                Text(video.channelTitle)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                    .onTapGesture {
                        guard let channelId = video.channelId, !channelId.isEmpty else { return }
                        NotificationCenter.default.post(
                            name: .openChannel,
                            object: nil,
                            userInfo: ["channelId": channelId, "channelTitle": video.channelTitle]
                        )
                    }
                    .accessibilityIdentifier("video.card.channelName")
                let vc = video.formattedViewCount
                if !vc.isEmpty {
                    Text(vc)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())  // #153: see gridLayout's doc comment
    }

    #if os(iOS)
    // MARK: iOS card (#4)
    //
    // Thumbnail + title are one Button (pressed feedback via VideoCardButtonStyle). Channel and `···` are
    // separate ≥ 44 pt controls. Card padding also opens the video. The date moved from the thumbnail into
    // the merged metadata line `Channel · views · age`.

    /// The one play target per card. Without `onSelect` the label renders as-is, still named `video.card.title`.
    @ViewBuilder
    private func playButton<Label: View>(@ViewBuilder _ label: () -> Label) -> some View {
        if let onSelect {
            Button(action: onSelect, label: label)
                .buttonStyle(.videoCard)
                .accessibilityLabel(Text(displayTitle))
                // The title merges into the button, so the button carries the title identifier.
                .accessibilityIdentifier("video.card.title")
                .accessibilityHint(
                    isPlaylistContainer
                        ? Text("Opens the playlist", bundle: .module) : Text("Plays the video", bundle: .module)
                )
        } else {
            label()
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("video.card.title")
        }
    }

    private var iosGridLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            playButton {
                VStack(alignment: .leading, spacing: AppMetrics.Spacing.small) {
                    cardThumbnail(cornerRadius: AppMetrics.Radius.card)
                        .aspectRatio(16 / 9, contentMode: .fit)
                    Text(displayTitle)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AppColor.textPrimary)
                        .multilineTextAlignment(.leading)
                        // Multi-column rows stay aligned; a single column hugs one-line titles. At accessibility
                        // sizes the title wraps in full (#14).
                        .lineLimit(
                            dynamicTypeSize.isAccessibilitySize ? .max : 2,
                            reservesSpace: elevated && !dynamicTypeSize.isAccessibilitySize
                        )
                        .fixedSize(horizontal: false, vertical: dynamicTypeSize.isAccessibilitySize)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            // Play, channel and `···` each own a disjoint band: the metadata row sits below the button and
            // the `···` control takes its own 44 pt slot at the row's trailing edge.
            metadataAndMoreRow
        }
        .padding(elevated ? AppMetrics.Spacing.small : 0)
        .background { cardSurface }
        .contentShape(Rectangle())
        // Card padding and the metadata gaps open the video too; the buttons above take their own taps.
        .modifier(SelectTap(action: onSelect))
        // The caller's `video.card.<id>` names the card; play, channel and `···` keep their own elements.
        .accessibilityElement(children: .contain)
    }

    private var iosCompactLayout: some View {
        playButton {
            HStack(alignment: .top, spacing: Self.compactGap) {
                cardThumbnail(cornerRadius: 6)
                    .frame(width: Self.compactThumbnailWidth, height: 68)
                VStack(alignment: .leading, spacing: 0) {
                    Text(displayTitle)
                        .font(.subheadline)
                        .foregroundStyle(AppColor.textPrimary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    // Reserved strip under the title: the metadata row is laid over it, so the play
                    // button and the channel / `···` controls never share a hit region.
                    Color.clear.frame(height: AppMetrics.minTouchTarget)
                }
            }
        }
        .overlay(alignment: .bottomLeading) {
            metadataAndMoreRow
                .padding(.leading, Self.compactThumbnailWidth + Self.compactGap)
        }
        .contentShape(Rectangle())
        .modifier(SelectTap(action: onSelect))
        .accessibilityElement(children: .contain)
    }

    private static let compactThumbnailWidth: CGFloat = 120
    private static let compactGap: CGFloat = 10

    /// `Channel · views · age` followed by the `···` control; VoiceOver order is channel, then More.
    private var metadataAndMoreRow: some View {
        HStack(alignment: .center, spacing: 0) {
            metadataRow
            // `···` shows only when the card has actions (none on playlist containers), like long press (#8).
            if !VideoActionPolicy.actions(for: actionContext).isEmpty {
                moreButton
            }
        }
    }

    /// Thumbnail with overlays: watch progress, border, duration, play glyph, LIVE and Watch Later badges.
    private func cardThumbnail(cornerRadius: CGFloat) -> some View {
        Color.clear
            .overlay(thumbnailView.clipped())
            .overlay(alignment: .bottom) {
                if let progress = effectiveProgress, progress > 0 {
                    watchProgressBar(progress)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(AppColor.borderSubtle, lineWidth: AppMetrics.borderWidth)
            }
            .overlay(alignment: .bottomTrailing) {
                let dur = video.formattedDuration
                if !dur.isEmpty { durationBadge(dur) }
            }
            .overlay(alignment: .bottomLeading) {
                if showsPlayGlyph { playGlyph }
            }
            .overlay(alignment: .topLeading) {
                if video.isLive { liveBadge }
            }
            .overlay(alignment: .topTrailing) {
                if WatchLaterMembershipStore.shared.contains(video.id) { watchLaterSavedBadge }
            }
    }

    /// Loaded covers of ordinary playable videos only (not Shorts, playlists or upcoming premieres).
    /// Missing, loading and failed covers are handled by #5.
    private var showsPlayGlyph: Bool {
        guard let url = requestedThumbnailURL, loadedThumbnailURL == url else { return false }
        return !isPlaylistContainer && !video.isShort && !video.isUpcoming
    }

    /// Decorative play glyph inside the play button (VoiceOver reads the button, not the glyph).
    private var playGlyph: some View {
        Image(systemName: AppSymbol.playFill)
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .frame(width: 24, height: 24)
            .background(Circle().fill(AppColor.scrim))
            .padding(.leading, 6)
            // Sits above the 3 pt watch-progress bar.
            .padding(.bottom, (effectiveProgress ?? 0) > 0 ? 9 : 6)
            .accessibilityHidden(true)
    }

    /// `views · age`, the part of the metadata line after the channel name.
    private var metadataDetail: String {
        [video.formattedViewCount, uploadDateLabel ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var metadataRow: some View {
        // At accessibility sizes one line can't hold both: the channel gets its own line and views · age wrap
        // below it, instead of truncating to `P… · 325.9K vie…` (#14).
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout =
            stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            channelControl
            if !metadataDetail.isEmpty {
                Text(stacked || video.channelTitle.isEmpty ? metadataDetail : " · " + metadataDetail)
                    .lineLimit(stacked ? nil : 1)
                    .fixedSize(horizontal: false, vertical: stacked)
                    .frame(minHeight: stacked ? nil : AppMetrics.minTouchTarget)
                    .accessibilityIdentifier("video.card.metadata")
                    // Outermost, so the row sees it: views, age and a premiere's start time win the width;
                    // a long channel name truncates first.
                    .layoutPriority(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .font(.caption)
        .foregroundStyle(AppColor.textSecondary)
    }

    /// One line at standard sizes; two at accessibility sizes, where the channel has its own line (#14).
    private var channelLineLimit: Int { dynamicTypeSize.isAccessibilitySize ? 2 : 1 }

    /// The channel name opens the channel; it is its own ≥ 44 pt control, separate from the play button.
    @ViewBuilder
    private var channelControl: some View {
        if let channelId = video.channelId, !channelId.isEmpty, !video.channelTitle.isEmpty {
            Button {
                NotificationCenter.default.post(
                    name: .openChannel,
                    object: nil,
                    userInfo: ["channelId": channelId, "channelTitle": video.channelTitle]
                )
            } label: {
                Text(video.channelTitle)
                    .lineLimit(channelLineLimit)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: dynamicTypeSize.isAccessibilitySize)
                    .frame(
                        minWidth: AppMetrics.minTouchTarget, minHeight: AppMetrics.minTouchTarget, alignment: .leading
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Channel: \(video.channelTitle)", bundle: .module))
            .accessibilityHint(Text("Opens the channel", bundle: .module))
            .accessibilityIdentifier("video.card.channelName")
        } else if !video.channelTitle.isEmpty {
            Text(video.channelTitle)
                .lineLimit(channelLineLimit)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: dynamicTypeSize.isAccessibilitySize)
                .frame(minHeight: AppMetrics.minTouchTarget)
                .accessibilityIdentifier("video.card.channelName")
        }
    }

    /// `···` opens the video actions sheet: the same actions as long press (#8).
    private var moreButton: some View {
        Button {
            showsActionSheet = true
        } label: {
            Image(systemName: AppSymbol.more)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppColor.textSecondary)
                .frame(width: AppMetrics.minTouchTarget, height: AppMetrics.minTouchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("More actions", bundle: .module))
        .accessibilityIdentifier("video.card.moreButton")
    }

    /// Multi-column grids lift each card onto `surfaceElevated` with a subtle border.
    @ViewBuilder
    private var cardSurface: some View {
        if elevated {
            RoundedRectangle(cornerRadius: AppMetrics.Radius.card)
                .fill(AppColor.surfaceElevated)
                .overlay {
                    RoundedRectangle(cornerRadius: AppMetrics.Radius.card)
                        .strokeBorder(AppColor.borderSubtle, lineWidth: AppMetrics.borderWidth)
                }
        }
    }
    #endif

    // MARK: Shared

    /// Returns the DeArrow thumbnail URL if the feature is enabled and a timestamp is available.
    private var deArrowThumbnailURL: URL? {
        guard store.settings.deArrowEnabled,
            let ts = video.deArrowThumbnailTimestamp
        else { return nil }
        return URL(string: "https://i.ytimg.com/vi/\(video.id)/\(Int(ts)).jpg")
    }

    /// The title to show — community de-arrow title when enabled, raw title otherwise.
    private var displayTitle: String {
        if store.settings.deArrowEnabled, let t = video.deArrowTitle { return t }
        return video.title
    }

    /// High-res URLs are built from `/vi/<id>/`, so they only make sense for real videos: playlist
    /// placeholder cards (Playlists section: id == playlistId) would walk the whole chain against a playlist
    /// ID and end on a grey placeholder, and Shorts would swap their portrait thumbnail for a landscape one.
    private var usesHighResThumbnails: Bool {
        store.settings.highResThumbnails && video.playlistId != video.id && !video.isShort
    }

    private var thumbnailFallbacks: [URL] {
        usesHighResThumbnails ? video.highResThumbnailFallbackURLs : video.thumbnailFallbackURLs
    }

    /// The cover URL for the current step of the fallback chain (see `thumbnailView`).
    private var requestedThumbnailURL: URL? {
        let fallbacks = thumbnailFallbacks
        if thumbnailFallbackIndex < 0 {
            return deArrowThumbnailURL
                ?? (usesHighResThumbnails ? video.maxResThumbnailURL : video.thumbnailURL) ?? fallbacks.first
        }
        return thumbnailFallbackIndex < fallbacks.count ? fallbacks[thumbnailFallbackIndex] : nil
    }

    @ViewBuilder
    private var thumbnailView: some View {
        if video.thumbnailURL == nil, video.id == "WL" || video.id == "LL" {
            systemPlaylistThumbnail
        } else {
            // Walk a fallback chain on each successive failure:
            //   -1 → deArrowThumbnailURL (community thumbnail), else maxresdefault.jpg when
            //        High Resolution is on, else thumbnailURL (API-provided)
            //    (High Resolution only: hq720.jpg, then the standard chain below)
            //    0 → sddefault.jpg  (640×480, available for most videos)
            //    1 → hqdefault.jpg  (480×360, always available)
            //    2 → mqdefault.jpg  (320×180, always available — last resort)
            let fallbacks = thumbnailFallbacks
            let url = requestedThumbnailURL
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let img):
                    img.resizable().scaledToFill()
                        .onAppear { loadedThumbnailURL = url }
                        .onDisappear { if loadedThumbnailURL == url { loadedThumbnailURL = nil } }
                case .failure(let error):
                    let next = ThumbnailFallback.nextStep(
                        after: thumbnailFallbackIndex, current: url, fallbacks: fallbacks)
                    coverPlaceholder(ThumbnailState(url: url, phase: phase, hasFallback: next != nil), inFlight: false)
                        .onAppear {
                            ThumbnailFallback.logFailure(
                                step: thumbnailFallbackIndex, error: error, willRetry: next != nil)
                            if let next { thumbnailFallbackIndex = next }
                        }
                default:
                    coverPlaceholder(ThumbnailState(url: url, phase: phase), inFlight: true)
                        .onAppear { if url == nil { ThumbnailFallback.logMissing() } }
                }
            }
            .task(id: video.id) {
                // Reset so a reused card slot always tries the primary URL for the new video.
                thumbnailFallbackIndex = -1
                #if canImport(WebKit)
                await BotGuardWebViewRunner.shared.prepare()
                #if !os(iOS)
                if !video.isShort {
                    let videoId = video.id
                    while !Task.isCancelled {
                        await YouTubeWebViewHLSExtractor.preWarm(videoId: videoId)
                        if await VideoPreloadCache.shared.cachedWKHLSURL(for: videoId) != nil { break }
                        try? await Task.sleep(nanoseconds: 4_000_000_000)
                    }
                }
                #endif
                #endif
            }
        }
    }

    private var systemPlaylistThumbnail: some View {
        let icon = video.id == "WL" ? "clock.fill" : "hand.thumbsup.fill"
        return ZStack {
            Rectangle().fill(Color.secondary.opacity(0.15))
            Image(systemName: icon)
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(Color.secondary)
        }
    }

    /// iOS (including Mac Catalyst, built from the iOS target): the design-system placeholder (#5) with a play
    /// indicator in every state; `cardThumbnail` draws the single rounded border. tvOS and native macOS keep
    /// the previous rendering: a grey box, with a spinner only while the `AsyncImage` phase is in flight.
    @ViewBuilder
    private func coverPlaceholder(_ state: ThumbnailState, inFlight: Bool) -> some View {
        #if os(iOS)
        ThumbnailPlaceholder(state: state, bordered: false)
        #else
        if inFlight {
            Rectangle().fill(Color.secondary.opacity(0.2)).overlay(ProgressView())
        } else {
            Rectangle().fill(Color.secondary.opacity(0.2))
        }
        #endif
    }

    private func watchProgressBar(_ fraction: Double) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(Color.black.opacity(0.3))
                Rectangle()
                    .fill(Color.red)
                    .frame(width: geo.size.width * fraction)
            }
        }
        .frame(height: 3)
    }

    private func durationBadge(_ text: String) -> some View {
        Text(text)
            .font(.caption2)
            .fontWeight(.semibold)
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(.black.opacity(0.75))
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .padding(4)
    }

    private var uploadDateLabel: String? {
        guard !video.isLive else { return nil }
        // Upcoming/scheduled: show when the stream starts instead of an upload date.
        if video.isUpcoming {
            guard let date = video.publishedAt else { return nil }
            let cal = Calendar.current
            let timeFmt = DateFormatter()
            timeFmt.locale = .autoupdatingCurrent
            timeFmt.timeStyle = .short
            if cal.isDateInToday(date) {
                return "Scheduled: Today, \(timeFmt.string(from: date))"
            }
            if cal.isDateInTomorrow(date) {
                return "Scheduled: Tomorrow, \(timeFmt.string(from: date))"
            }
            let dateFmt = DateFormatter()
            dateFmt.locale = .autoupdatingCurrent
            dateFmt.dateStyle = .medium
            dateFmt.timeStyle = .short
            return "Scheduled: \(dateFmt.string(from: date))"
        }
        guard let date = video.publishedAt else { return nil }
        let now = Date()
        let elapsed = now.timeIntervalSince(date)
        if elapsed < 86_400 { return "Today" }
        let days = Int(elapsed / 86_400)
        // For recent videos (<7 days) always compute fresh relative label — avoids
        // showing a stale "2 hours ago" from a cached `publishedTimeText`.
        if days < 7 { return days == 1 ? "1 day ago" : "\(days) days ago" }
        // For older videos, prefer the raw API text (e.g. "2 years ago", "3 months ago").
        // Formatting an approximate publishedAt as "May 12" looks precise but can be weeks off.
        if let raw = video.publishedTimeText, !raw.isEmpty {
            let cleaned = raw.replacingOccurrences(
                of: #"^(Streamed|Premiered|Started)\s+"#,
                with: "",
                options: .regularExpression
            ).trimmingCharacters(in: .whitespaces)
            if !cleaned.isEmpty { return cleaned }
        }
        // Fallback: format the computed Date (exact for RSS feed videos, approximate for others).
        let sameYear = Calendar.current.component(.year, from: date) == Calendar.current.component(.year, from: now)
        return sameYear
            ? date.formatted(.dateTime.month(.abbreviated).day())
            : date.formatted(.dateTime.month(.abbreviated).year())
    }

    private var liveBadge: some View {
        Text("LIVE")
            .font(.caption2)
            .fontWeight(.bold)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(.liveBadgeFill)
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .padding(4)
    }

    /// #39: shown when this video was saved to Watch Later via this app. See
    /// WatchLaterMembershipStore's doc comment for why this can't reflect Watch
    /// Later state from other clients.
    private var watchLaterSavedBadge: some View {
        Image(systemName: "bookmark.fill")
            .font(.caption2)
            .padding(5)
            .background(.black.opacity(0.75))
            .foregroundStyle(.white)
            .clipShape(Circle())
            .padding(4)
            .accessibilityLabel(Text("Saved to Watch Later", bundle: .module))
    }
}

// MARK: - Video actions modifier

/// Applies the long-press video actions only when `enabled` (#4: playlist containers get none).
private struct VideoActionsMenu<Actions: View, Preview: View>: ViewModifier {
    let enabled: Bool
    @ViewBuilder let actions: () -> Actions
    @ViewBuilder let preview: () -> Preview

    func body(content: Content) -> some View {
        if enabled {
            content.contextMenu {
                actions()
            } preview: {
                preview()
            }
        } else {
            content
        }
    }
}

/// Opens the card on a tap outside its buttons; attaches no gesture when the caller passes no `onSelect`, so
/// an outer `NavigationLink` or tap handler still receives the tap.
private struct SelectTap: ViewModifier {
    let action: (() -> Void)?

    func body(content: Content) -> some View {
        if let action {
            content.onTapGesture(perform: action)
        } else {
            content
        }
    }
}

// MARK: - Preview

#if DEBUG
#Preview {
    VideoCardView(
        video: Video(
            id: "dQw4w9WgXcQ",
            title: "Rick Astley – Never Gonna Give You Up",
            channelTitle: "Rick Astley",
            duration: 213,
            viewCount: 1_400_000_000
        )
    )
    .frame(width: 320)
    .padding()
}
#endif
