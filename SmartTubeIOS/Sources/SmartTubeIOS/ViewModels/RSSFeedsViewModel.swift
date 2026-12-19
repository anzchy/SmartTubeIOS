import Foundation
import SmartTubeIOSCore

// MARK: - RSSFeedsViewModel

/// Fetches and merges videos from all active RSS feed subscriptions.
/// Deduplicates by video ID and sorts newest-first.

@MainActor
@Observable
public final class RSSFeedsViewModel {

    // MARK: - State

    public private(set) var videos: [Video] = []
    public private(set) var isLoading = false
    /// Feeds the user added, active or not; nil until the first load. Zero means only the add-feed CTA shows
    /// (#9).
    public private(set) var configuredFeedCount: Int?
    /// Configured feeds that are turned on; zero means Refresh cannot bring videos back.
    public private(set) var activeFeedCount = 0
    /// Identifies the newest load; an older load that finishes later never publishes (#9).
    private var loadGeneration = 0
    private var loadTask: Task<Void, Never>?
    public var error: Error?

    // MARK: - Dependencies

    private let feedStore: RSSFeedStore
    private let session: URLSession

    // MARK: - Init

    public init(feedStore: RSSFeedStore = .shared, session: URLSession = .shared) {
        self.feedStore = feedStore
        self.session = session
        #if os(iOS)
        observeFeedHides()
        #endif
    }

    // MARK: - Feed hides (#8)

    public func removeVideo(id: String) {
        videos.removeAll { $0.id == id }
    }

    public func removeChannel(id: String) {
        videos.removeAll { $0.channelId == id }
    }

    #if os(iOS)
    /// Not Interested and Don't Recommend Channel from an RSS card remove it from this screen, like other feeds.
    /// The loops end once the view model is gone.
    private func observeFeedHides() {
        Task { [weak self] in
            for await note in NotificationCenter.default.notifications(named: .hideVideoFromFeed) {
                guard let self else { return }
                if let id = note.userInfo?["videoId"] as? String { self.removeVideo(id: id) }
            }
        }
        Task { [weak self] in
            for await note in NotificationCenter.default.notifications(named: .hideChannelFromFeed) {
                guard let self else { return }
                if let id = note.userInfo?["channelId"] as? String { self.removeChannel(id: id) }
            }
        }
    }
    #endif

    // MARK: - Load

    public func load() {
        isLoading = true
        loadGeneration += 1
        let generation = loadGeneration
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            guard let self else { return }
            await self.fetchAll(generation: generation)
            if generation == self.loadGeneration { self.isLoading = false }
        }
    }

    private func fetchAll(generation: Int) async {
        let feeds = await feedStore.allFeeds()
        let activeFeeds = feeds.filter { $0.isActive }
        guard generation == loadGeneration else { return }
        // Published before any feed is fetched, so Add and Manage show even while a feed is slow.
        configuredFeedCount = feeds.count
        activeFeedCount = activeFeeds.count
        guard !activeFeeds.isEmpty else {
            videos = []
            return
        }

        let sessionCopy = session
        var allVideos: [Video] = []

        await withTaskGroup(of: [Video].self) { group in
            for feed in activeFeeds {
                let feedURL = feed.feedURL
                let channelId = RSSFeedInfo.channelId(from: feedURL) ?? "unknown"
                group.addTask {
                    guard let (data, response) = try? await sessionCopy.data(from: feedURL),
                        let http = response as? HTTPURLResponse,
                        (200..<300).contains(http.statusCode)
                    else { return [] }
                    return parseYouTubeRSS(data, channelId: channelId).videos
                }
            }
            for await feedVideos in group {
                allVideos.append(contentsOf: feedVideos)
            }
        }

        // A newer load (e.g. after a feed was removed) owns the screen.
        guard generation == loadGeneration else { return }
        var seen = Set<String>()
        videos =
            allVideos
            .sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }
            .filter { seen.insert($0.id).inserted }
    }

    public func removeFeed(id: UUID) {
        Task {
            await feedStore.removeFeed(id: id)
            load()
        }
    }
}
