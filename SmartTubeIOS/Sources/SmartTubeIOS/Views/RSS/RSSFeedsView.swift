import SmartTubeIOSCore
import SwiftUI

// MARK: - RSSFeedsView

/// Shows videos from all active user-added RSS feed subscriptions.
/// Mimics the queue/playlist layout (compact card list, newest-first).

struct RSSFeedsView: View {
    @Environment(SettingsStore.self) private var store
    @State private var vm = RSSFeedsViewModel()
    @State private var showAddFeed = false
    @State private var showManageFeeds = false

    #if os(iOS)
    @Environment(PlayerRouter.self) private var playerRouter
    #else
    @State private var selectedVideo: Video?
    #endif
    @Environment(\.innerTubeAPI) private var api

    var body: some View {
        VStack(spacing: 0) {
            #if os(iOS)
            // No title: the Library segment already names this page (#9). Add and manage appear once a feed exists;
            // with none, the empty state's single CTA is the only way in.
            if (vm.configuredFeedCount ?? 0) > 0 {
                feedActions
            }
            #endif

            Group {
                // Until the first read of the feed store, it is not known which empty state applies.
                if (vm.isLoading && vm.videos.isEmpty) || vm.configuredFeedCount == nil {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if vm.videos.isEmpty {
                    emptyState
                } else {
                    videoList
                }
            }
        }
        .sheet(isPresented: $showAddFeed, onDismiss: { vm.load() }) {
            AddRSSFeedView()
        }
        .sheet(isPresented: $showManageFeeds, onDismiss: { vm.load() }) {
            ManageRSSFeedsView()
        }
        #if os(tvOS)
        .navigationDestination(item: $selectedVideo) { video in
            PlayerView(video: video, api: api)
        }
        #endif
        .task {
            vm.load()
        }
        .refreshable {
            vm.load()
        }
    }

    // MARK: - Feed actions (iOS)

    #if os(iOS)
    private var feedActions: some View {
        HStack(spacing: 0) {
            Spacer()
            Button {
                showManageFeeds = true
            } label: {
                Image(systemName: AppSymbol.manageFeeds)
                    .frame(width: AppMetrics.minTouchTarget, height: AppMetrics.minTouchTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Manage RSS Feeds")
            .accessibilityIdentifier("rss.manageFeedsButton")
            Button {
                showAddFeed = true
            } label: {
                Image(systemName: AppSymbol.plus)
                    .frame(width: AppMetrics.minTouchTarget, height: AppMetrics.minTouchTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Add RSS Feed")
            .accessibilityIdentifier("rss.addFeedButton")
        }
        .font(.body.weight(.medium))
        .padding(.horizontal, AppMetrics.Spacing.xSmall)
    }
    #endif

    // MARK: - Empty State

    @ViewBuilder
    private var emptyState: some View {
        #if os(iOS)
        if (vm.configuredFeedCount ?? 0) > 0 {
            // Feeds exist but returned nothing; add and manage stay above.
            AppEmptyStateView(
                symbol: AppSymbol.rssFeed,
                title: "No videos from your feeds",
                message: vm.activeFeedCount == 0
                    ? "All your feeds are turned off. Turn one on in Manage."
                    : "Your feeds returned no videos. Try again, or check them in Manage.",
                primary: vm.activeFeedCount == 0
                    ? AppEmptyStateAction("Manage Feeds", identifier: "rss.emptyManageButton") {
                        showManageFeeds = true
                    }
                    : AppEmptyStateAction("Refresh", identifier: "rss.emptyRefreshButton") { vm.load() }
            )
        } else {
            AppEmptyStateView(
                symbol: AppSymbol.rssFeed,
                title: "No RSS Feeds",
                message: "Add a YouTube channel RSS feed to see videos here.",
                primary: AppEmptyStateAction("Add RSS Feed", identifier: "rss.emptyAddFeedButton") {
                    showAddFeed = true
                }
            )
        }
        #else
        VStack(spacing: 16) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 56))
                .foregroundStyle(.secondaryText)
            Text("No RSS Feeds")
                .font(.title3)
                .fontWeight(.semibold)
            Text("Add a YouTube channel RSS feed to see videos here.")
                .font(.subheadline)
                .foregroundStyle(.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button {
                showAddFeed = true
            } label: {
                Label("Add RSS Feed", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("rss.emptyAddFeedButton")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #endif
    }

    // MARK: - Video List

    private var videoList: some View {
        let hideShorts = store.settings.hideShorts
        let hideLiveShorts = store.settings.hideLiveShorts
        let hideVideoPremieres = store.settings.hideVideoPremieres
        let displayVideos = vm.videos
            .filter { !hideShorts || !$0.isShort }
            .filter { !hideLiveShorts || !($0.isLive && $0.isShort) }
            .filter { !hideVideoPremieres || !$0.isUpcoming }
        return ScrollView {
            VideoGridSection(
                videos: displayVideos,
                onSelect: { video in
                    #if os(iOS)
                    playerRouter.open(video: video, api: api)
                    #else
                    selectedVideo = video
                    #endif
                }
            )
            if vm.isLoading {
                ProgressView().frame(maxWidth: .infinity).padding()
            }
        }
    }
}
