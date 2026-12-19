#if DEBUG
import Foundation
import SmartTubeIOSCore

// MARK: - UITestFixtures (#9)

/// Seeds on-device stores from launch arguments so UI tests start from a known state. Runs before any store
/// reads UserDefaults (from `SettingsStore.init`, the first object the app creates). Debug builds only, and only
/// with `--uitesting`: it replaces this device's stored history, queue, follows and RSS feeds.
///
/// - `--uitesting-history=empty|seeded`: local watch history.
/// - `--uitesting-queue=empty|seeded`: Current Queue.
/// - `--uitesting-rss=none|inactive`: RSS feeds (`inactive` is one configured feed that is never fetched).
/// - `--uitesting-follows=none`: no locally followed channels.
enum UITestFixtures {
    static let seededVideo = Video(
        id: "uitest-fixture-1", title: "Fixture video", channelTitle: "Fixture channel", channelId: "UCfixture")

    static func apply(arguments: [String] = ProcessInfo.processInfo.arguments, defaults: UserDefaults = .standard) {
        let encoder = JSONEncoder()
        switch value(of: "--uitesting-history", in: arguments) {
        case "empty":
            defaults.removeObject(forKey: LocalWatchHistoryStore.defaultsKey)
        case "seeded":
            let entries = [LocalWatchHistoryEntry(video: seededVideo, watchedAt: Date())]
            defaults.set(try? encoder.encode(entries), forKey: LocalWatchHistoryStore.defaultsKey)
        default: break
        }
        switch value(of: "--uitesting-queue", in: arguments) {
        case "empty":
            defaults.removeObject(forKey: CurrentQueueStore.defaultsKey)
        case "seeded":
            defaults.set(try? encoder.encode([seededVideo]), forKey: CurrentQueueStore.defaultsKey)
        default: break
        }
        if value(of: "--uitesting-follows", in: arguments) == "none" {
            defaults.removeObject(forKey: LocalSubscriptionStore.defaultsKey)
        }
        switch value(of: "--uitesting-rss", in: arguments) {
        case "none":
            defaults.removeObject(forKey: RSSFeedStore.defaultsKey)
        case "inactive":
            guard let url = URL(string: "https://www.youtube.com/feeds/videos.xml?channel_id=UCfixture") else { break }
            let feed = RSSFeedInfo(title: "Fixture feed", feedURL: url, isActive: false)
            defaults.set(try? encoder.encode([feed.id.uuidString: feed]), forKey: RSSFeedStore.defaultsKey)
        default: break
        }
    }

    private static func value(of flag: String, in arguments: [String]) -> String? {
        arguments.first { $0.hasPrefix(flag + "=") }.map { String($0.dropFirst(flag.count + 1)) }
    }
}
#endif
