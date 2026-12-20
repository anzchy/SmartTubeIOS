import SmartTubeIOSCore
import SwiftUI

// MARK: - ShortsCardView
//
// Portrait (9:16) card for a single YouTube Short.
// Shows the thumbnail cropped to portrait with a dark gradient overlay
// and the title text at the bottom.  Used inside ShortsRowSection.

struct ShortsCardView: View {
    let video: Video
    let onTap: () -> Void
    /// Puts the title under the cover, unclamped, instead of over it (the iOS shelf at accessibility sizes, #14).
    var titleBelow = false

    @Environment(AuthService.self) private var authService
    @Environment(SettingsStore.self) private var store
    @Environment(\.innerTubeAPI) private var api
    #if os(iOS)
    /// The `···` video actions sheet (#8).
    @State private var showsActionSheet = false
    #else
    @State private var watchLaterAlert: DownloadAlertItem?
    #endif
    #if !os(tvOS)
    #if ENABLE_DOWNLOADS
    @Environment(VideoDownloadService.self) private var downloadService
    #endif
    #endif

    /// Primary thumbnail URL: portrait oardefault.jpg when the API provided one
    /// (reelItemRenderer), landscape thumbnailURL otherwise.
    /// YouTube returns HTTP 200 with a blank black image for oardefault.jpg when
    /// no portrait thumbnail exists, so we skip it for non-reelItemRenderer Shorts.
    private var primaryURL: URL? {
        video.hasPortraitThumbnail ? video.portraitThumbnailURL : video.thumbnailURL
    }

    /// Playlist containers can render through this tile; they open details and carry no video actions (#4).
    private var isPlaylistContainer: Bool {
        video.id == "WL" || video.id == "LL" || (video.playlistId != nil && video.playlistId == video.id)
    }

    #if os(iOS)
    /// What decides the tile's actions; `VideoActionPolicy` turns it into the list (#8).
    private var actionContext: VideoActionContext {
        VideoActionContext(
            card: .short, isSignedIn: authService.isSignedIn, hasShareURL: video.shareURL != nil,
            hasChannel: !(video.channelId ?? "").isEmpty, isPlaylistContainer: isPlaylistContainer,
            supportsDownloads: VideoActionsModifier<EmptyView>.downloadsEnabled)
    }

    /// `···` shows only when the tile has actions (none on playlist containers), like long press (#8).
    private var showsActions: Bool { !VideoActionPolicy.actions(for: actionContext).isEmpty }
    #endif

    /// #4: on iOS the card is a real button with pressed feedback; tvOS keeps its tap gesture.
    @ViewBuilder
    private var tappableFace: some View {
        #if os(iOS)
        Button(action: onTap) { cardFace }
            .buttonStyle(.videoCard)
            .accessibilityLabel(Text(video.title))
            .accessibilityHint(
                isPlaylistContainer
                    ? Text("Opens the playlist", bundle: .module) : Text("Plays the Short", bundle: .module)
            )
        #else
        cardFace
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
        #endif
    }

    @ViewBuilder
    private var cardFace: some View {
        if titleBelow {
            VStack(alignment: .leading, spacing: AppMetrics.Spacing.xSmall) {
                Color.clear
                    .aspectRatio(9 / 16, contentMode: .fit)
                    .overlay { ThumbnailFillView(primaryURL: primaryURL, fallbackURLs: video.thumbnailFallbackURLs) }
                    .clipShape(RoundedRectangle(cornerRadius: ThumbnailFillView.cornerRadius))
                    .overlay(alignment: .bottomTrailing) { durationBadge }
                Text(video.title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppColor.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            overlayFace
        }
    }

    @ViewBuilder
    private var durationBadge: some View {
        let dur = video.formattedDuration
        if !dur.isEmpty {
            Text(dur)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .background(.black.opacity(0.75))
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .padding(6)
        }
    }

    private var overlayFace: some View {
        ZStack(alignment: .bottom) {
            ThumbnailFillView(primaryURL: primaryURL, fallbackURLs: video.thumbnailFallbackURLs)

            // Dark gradient + title overlay at the bottom.
            LinearGradient(
                colors: [.clear, .black.opacity(0.75)],
                startPoint: .center,
                endPoint: .bottom
            )
            .overlay(alignment: .bottomLeading) {
                Text(video.title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .padding(8)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: ThumbnailFillView.cornerRadius))
        .overlay(alignment: .bottomTrailing) { durationBadge }
    }

    #if !os(iOS)
    /// The tvOS and native macOS long-press actions (#8 is iOS only).
    @ViewBuilder
    private var shortActions: some View {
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
            Button {
                Task {
                    do {
                        try await api.addToWatchLater(videoId: video.id)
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
            Button(role: .destructive) {
                Task {
                    if let token = video.dontLikeToken {
                        try? await api.sendFeedback(token: token)
                    } else {
                        try? await api.sendFeedbackForVideo(videoId: video.id, iconType: "DISLIKE")
                    }
                    NotificationCenter.default.post(
                        name: .hideVideoFromFeed,
                        object: nil,
                        userInfo: ["videoId": video.id]
                    )
                }
            } label: {
                Label("Don't Like This Video", systemImage: "hand.thumbsdown")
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
        #endif
    }
    #endif

    #if os(iOS)
    /// Visible `···` on the cover's top-trailing corner: a separate 44 pt control that never plays (#4); it
    /// opens the video actions sheet (#8).
    private var moreButton: some View {
        Button {
            showsActionSheet = true
        } label: {
            Image(systemName: AppSymbol.more)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                // Dark backing keeps the glyph legible on bright covers; the hit area stays 44 pt.
                .frame(width: 28, height: 28)
                .background(Circle().fill(AppColor.scrim))
                .frame(width: AppMetrics.minTouchTarget, height: AppMetrics.minTouchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("More actions", bundle: .module))
        .accessibilityIdentifier("shorts.moreButton")
    }
    #endif

    var body: some View {
        #if os(iOS)
        tappableFace
            .overlay(alignment: .topTrailing) { if showsActions { moreButton } }
            .accessibilityElement(children: .contain)
            // #8: long press and `···` share one action list, handlers and confirmation.
            .modifier(
                VideoActionsModifier(
                    video: video, context: actionContext, isSheetPresented: $showsActionSheet,
                    preview: { EmptyView() }))
        #else
        tappableFace
            .contextMenu { shortActions }
            .alert(item: $watchLaterAlert) { item in
                Alert(title: Text(item.title), message: Text(item.message), dismissButton: .default(Text("OK")))
            }
        #endif
    }
}
