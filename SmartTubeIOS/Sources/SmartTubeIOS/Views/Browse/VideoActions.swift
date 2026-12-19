#if os(iOS)
import SmartTubeIOSCore
import SwiftUI

// MARK: - VideoAction presentation

extension VideoAction {
    var title: LocalizedStringKey {
        switch self {
        case .share: "Share"
        case .openChannel: "Open Channel"
        case .saveToWatchLater: "Save to Watch Later"
        case .removeFromWatchLater: "Remove from Watch Later"
        case .copyToPlaylist: "Copy to Playlist"
        case .moveToPlaylist: "Move to Playlist"
        case .addToQueue: "Add to Queue"
        case .playNext: "Play Next"
        case .playIncognito: "Play Incognito"
        case .notInterested: "Not Interested"
        case .dontLike: "Don't Like This Video"
        case .dontRecommendChannel: "Don't Recommend Channel"
        case .download: "Download to Gallery"
        }
    }

    var symbol: String {
        switch self {
        case .share: AppSymbol.share
        case .openChannel: AppSymbol.personRectangle
        case .saveToWatchLater, .removeFromWatchLater: AppSymbol.watchLater
        case .copyToPlaylist: AppSymbol.copyToPlaylist
        case .moveToPlaylist: AppSymbol.moveToPlaylist
        case .addToQueue: AppSymbol.addToQueue
        case .playNext: AppSymbol.playNext
        case .playIncognito: AppSymbol.playIncognito
        case .notInterested: AppSymbol.notInterested
        case .dontLike: AppSymbol.thumbsDown
        case .dontRecommendChannel: AppSymbol.dontRecommendChannel
        case .download: AppSymbol.download
        }
    }

    /// Accessibility identifier of the sheet row (menu items are found by their title).
    var identifier: String { "video.action.\(rawValue)" }
}

/// One row of the sheet or one menu item: the action plus its current title and enabled state.
struct VideoActionItem: Identifiable {
    let action: VideoAction
    var title: LocalizedStringKey
    var isDisabled = false
    var id: VideoAction { action }
}

// MARK: - VideoActionsModifier

/// Video actions for one card (#8). The long-press menu and the `···` sheet list the same items from
/// `VideoActionPolicy`, and both go through `request(_:)`, so availability, handlers and the Don't Recommend
/// Channel confirmation are shared. A sheet row runs after the sheet has dismissed, so the playlist picker,
/// the confirmation and channel navigation never collide with it.
struct VideoActionsModifier<Preview: View>: ViewModifier {
    let video: Video
    let context: VideoActionContext
    @Binding var isSheetPresented: Bool
    @ViewBuilder let preview: () -> Preview

    @Environment(SettingsStore.self) private var store
    @Environment(\.innerTubeAPI) private var api
    @Environment(PlayerRouter.self) private var playerRouter
    #if ENABLE_DOWNLOADS
    @Environment(VideoDownloadService.self) private var downloadService
    #endif

    @State private var pendingAction: VideoAction?
    @State private var isConfirmingChannel = false
    @State private var resultAlert: DownloadAlertItem?
    @State private var playlistPickerMode: PlaylistPickerSheet.Mode?
    @State private var isSharing = false

    static var downloadsEnabled: Bool {
        #if ENABLE_DOWNLOADS
        true
        #else
        false
        #endif
    }

    private var items: [VideoActionItem] {
        VideoActionPolicy.actions(for: context).map { action in
            var item = VideoActionItem(action: action, title: action.title)
            #if ENABLE_DOWNLOADS
            if action == .download, downloadService.state.isActive {
                item.title = "Downloading…"
                item.isDisabled = true
            }
            #endif
            return item
        }
    }

    func body(content: Content) -> some View {
        let items = items
        return
            content
            .modifier(ContextMenuIfAny(isEnabled: !items.isEmpty, menu: { menu(items) }, preview: preview))
            .sheet(isPresented: $isSheetPresented, onDismiss: runPendingAction) {
                VideoActionSheet(video: video, items: items) { action in
                    pendingAction = action
                    isSheetPresented = false
                }
            }
            .confirmationDialog(
                video.channelTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? Text("Don't recommend this channel?", bundle: .module)
                    : Text("Don't recommend \(video.channelTitle)?", bundle: .module),
                isPresented: $isConfirmingChannel, titleVisibility: .visible
            ) {
                Button(role: .destructive) {
                    perform(.dontRecommendChannel)
                } label: {
                    Text("Don't Recommend Channel", bundle: .module)
                }
                .accessibilityIdentifier("video.action.confirmDontRecommendChannel")
                Button(role: .cancel) {
                } label: {
                    Text("Cancel", bundle: .module)
                }
            } message: {
                Text(
                    "Its videos are removed from this screen, and YouTube is asked to stop recommending it.",
                    bundle: .module)
            }
            .alert(item: $resultAlert) { item in
                Alert(title: Text(item.title), message: Text(item.message), dismissButton: .default(Text("OK")))
            }
            .sheet(item: $playlistPickerMode) { mode in
                PlaylistPickerSheet(
                    mode: mode, video: video, sourcePlaylistId: context.playlistId, api: api,
                    onFinished: handlePlaylistPickerResult)
            }
            .sheet(isPresented: $isSharing) {
                if let url = video.shareURL {
                    ActivityView(items: [url])
                        .presentationDetents([.medium, .large])
                        .ignoresSafeArea()
                }
            }
    }

    @ViewBuilder
    private func menu(_ items: [VideoActionItem]) -> some View {
        ForEach(items) { item in
            if item.action == .share, let url = video.shareURL {
                ShareLink(item: url) { label(item) }
            } else {
                Button(role: item.action.isDestructive ? .destructive : nil) {
                    request(item.action)
                } label: {
                    label(item)
                }
                .disabled(item.isDisabled)
            }
        }
    }

    private func label(_ item: VideoActionItem) -> some View {
        Label {
            Text(item.title, bundle: .module)
        } icon: {
            Image(systemName: item.action.symbol)
        }
    }

    private func runPendingAction() {
        guard let action = pendingAction else { return }
        pendingAction = nil
        request(action)
    }

    /// The one entry point for both the menu and the sheet: confirms when the action requires it.
    private func request(_ action: VideoAction) {
        if action.requiresConfirmation {
            isConfirmingChannel = true
        } else {
            perform(action)
        }
    }

    private func perform(_ action: VideoAction) {
        switch action {
        case .share:
            // The long-press menu uses ShareLink; the `···` sheet dismisses first and lands here.
            isSharing = video.shareURL != nil
        case .openChannel:
            guard let channelId = video.channelId, !channelId.isEmpty else { return }
            NotificationCenter.default.post(
                name: .openChannel, object: nil,
                userInfo: ["channelId": channelId, "channelTitle": video.channelTitle])
        case .saveToWatchLater:
            saveToWatchLater()
        case .removeFromWatchLater:
            removeFromWatchLater()
        case .copyToPlaylist:
            playlistPickerMode = .copy
        case .moveToPlaylist:
            playlistPickerMode = .move
        case .addToQueue:
            Task { await CurrentQueueStore.shared.append(video) }
        case .playNext:
            Task {
                let count = await CurrentQueueStore.shared.videos.count
                await CurrentQueueStore.shared.insertNext(video, afterIndex: count - 1)
            }
        case .playIncognito:
            playerRouter.open(video: video, api: api, incognito: true)
        case .notInterested:
            sendFeedback(token: video.notInterestedToken, iconType: "NOT_INTERESTED")
            hideVideo()
        case .dontLike:
            sendFeedback(token: video.dontLikeToken, iconType: "DISLIKE")
            hideVideo()
        case .dontRecommendChannel:
            guard let channelId = video.channelId, !channelId.isEmpty else { return }
            sendFeedback(token: video.hideChannelToken, iconType: "BLOCK_CHANNEL")
            store.settings.blockedChannels[channelId] = video.channelTitle
            NotificationCenter.default.post(
                name: .hideChannelFromFeed, object: nil, userInfo: ["channelId": channelId])
        case .download:
            #if ENABLE_DOWNLOADS
            downloadService.download(video: video)
            #endif
        }
    }

    private func sendFeedback(token: String?, iconType: String) {
        // UI tests confirm feedback actions without touching a real account.
        guard !ProcessInfo.processInfo.arguments.contains("--uitesting-no-feedback") else { return }
        let videoId = video.id
        Task {
            if let token {
                try? await api.sendFeedback(token: token)
            } else {
                try? await api.sendFeedbackForVideo(videoId: videoId, iconType: iconType)
            }
        }
    }

    private func hideVideo() {
        NotificationCenter.default.post(name: .hideVideoFromFeed, object: nil, userInfo: ["videoId": video.id])
    }

    private func saveToWatchLater() {
        Task {
            do {
                let setVideoId = try await api.addToWatchLater(videoId: video.id)
                WatchLaterMembershipStore.shared.markSaved(video, setVideoId: setVideoId)
                resultAlert = DownloadAlertItem(
                    title: String(localized: "Saved to Watch Later", bundle: .module),
                    message: String(
                        localized: "\"\(video.title)\" was added to your Watch Later playlist.", bundle: .module))
            } catch {
                resultAlert = DownloadAlertItem(
                    title: String(localized: "Could Not Save", bundle: .module), message: error.localizedDescription)
            }
        }
    }

    /// Removal is keyed by the playlist-entry token (`setVideoId`), not the video ID (#122). A video saved this
    /// session may be listed before YouTube indexed it; use the token returned when it was saved.
    private func removeFromWatchLater() {
        guard let setVideoId = video.setVideoId ?? WatchLaterMembershipStore.shared.setVideoId(for: video.id) else {
            resultAlert = DownloadAlertItem(
                title: String(localized: "Could Not Remove", bundle: .module),
                message: String(
                    localized: "Missing playlist entry information for \"\(video.title)\".", bundle: .module))
            return
        }
        Task {
            do {
                try await api.removeFromWatchLater(setVideoId: setVideoId)
                WatchLaterMembershipStore.shared.markRemoved(video.id)
                resultAlert = DownloadAlertItem(
                    title: String(localized: "Removed from Watch Later", bundle: .module),
                    message: String(
                        localized: "\"\(video.title)\" was removed from your Watch Later playlist.", bundle: .module))
            } catch {
                resultAlert = DownloadAlertItem(
                    title: String(localized: "Could Not Remove", bundle: .module), message: error.localizedDescription)
            }
        }
    }

    private func handlePlaylistPickerResult(_ result: Result<PlaylistInfo, Error>) {
        switch result {
        case .success(let playlist):
            resultAlert = DownloadAlertItem(
                title: String(localized: "Added to Playlist", bundle: .module),
                message: String(localized: "\"\(video.title)\" was added to \"\(playlist.title)\".", bundle: .module))
        case .failure(let error):
            resultAlert = DownloadAlertItem(
                title: String(localized: "Could Not Update Playlist", bundle: .module),
                message: error.localizedDescription)
        }
    }
}

/// Attaches the long-press menu only when the card has actions (playlist containers have none).
private struct ContextMenuIfAny<Menu: View, Preview: View>: ViewModifier {
    let isEnabled: Bool
    @ViewBuilder let menu: () -> Menu
    @ViewBuilder let preview: () -> Preview

    func body(content: Content) -> some View {
        if !isEnabled {
            content
        } else if Preview.self == EmptyView.self {
            // No custom preview (Shorts tiles): the system lifts the view itself.
            content.contextMenu { menu() }
        } else {
            content.contextMenu {
                menu()
            } preview: {
                preview()
            }
        }
    }
}

// MARK: - VideoActionSheet

/// The `···` bottom sheet: video preview and title, one row per action, a divider, and an explicit Cancel row.
struct VideoActionSheet: View {
    let video: Video
    let items: [VideoActionItem]
    let onSelect: (VideoAction) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.bottom, AppMetrics.Spacing.medium)
                Divider()
                ForEach(items) { item in
                    row(item)
                }
                Divider()
                Button {
                    dismiss()
                } label: {
                    Text("Cancel", bundle: .module)
                        .font(.body.weight(.medium))
                        .foregroundStyle(AppColor.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: Self.rowHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("video.actions.cancel")
            }
            .padding(.horizontal, AppMetrics.Spacing.large)
            .padding(.top, AppMetrics.Spacing.xLarge)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(AppColor.surfaceElevated)
        .accessibilityIdentifier("video.actions.sheet")
    }

    private static let rowHeight: CGFloat = 52

    private var header: some View {
        HStack(alignment: .top, spacing: AppMetrics.Spacing.medium) {
            ThumbnailFillView(primaryURL: video.thumbnailURL, fallbackURLs: video.thumbnailFallbackURLs)
                .frame(width: 112, height: 63)
                .clipShape(RoundedRectangle(cornerRadius: ThumbnailFillView.cornerRadius))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: AppMetrics.Spacing.xSmall) {
                Text(video.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppColor.textPrimary)
                    .lineLimit(2)
                if !video.channelTitle.isEmpty {
                    Text(video.channelTitle)
                        .font(.caption)
                        .foregroundStyle(AppColor.textSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("video.actions.header")
    }

    /// Every row, Share included, dismisses the sheet before its action runs.
    private func row(_ item: VideoActionItem) -> some View {
        Button {
            onSelect(item.action)
        } label: {
            rowLabel(item)
        }
        .buttonStyle(.plain)
        .disabled(item.isDisabled)
        .accessibilityIdentifier(item.action.identifier)
    }

    private func rowLabel(_ item: VideoActionItem) -> some View {
        HStack(spacing: AppMetrics.Spacing.large) {
            Image(systemName: item.action.symbol)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(item.title, bundle: .module)
            Spacer(minLength: 0)
        }
        .font(.body)
        .foregroundStyle(item.action.isDestructive ? AppColor.destructive : AppColor.textPrimary)
        .opacity(item.isDisabled ? AppMetrics.disabledOpacity : 1)
        .frame(minHeight: Self.rowHeight)
        .contentShape(Rectangle())
    }
}
// MARK: - ActivityView

/// The system share sheet, presented after the `···` sheet has dismissed.
private struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif
