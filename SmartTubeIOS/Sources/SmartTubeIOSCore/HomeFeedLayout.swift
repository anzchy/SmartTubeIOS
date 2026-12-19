import Foundation

// MARK: - HomeFeedLayout (#6)

/// Splits a feed into ordinary videos before the Shorts shelf, the shelf, and ordinary videos after it.
///
/// The shelf sits after the third ordinary video (rounded up to a full grid row), after every ordinary video
/// when there are fewer, and first when there are none. With no Shorts there is no shelf and `leading` holds the
/// whole feed. Because the split point depends only on the first videos, pagination appends to `trailing` and
/// never moves the shelf. Both lists are deduplicated by video ID; a Short already in the feed is not repeated.
public struct HomeFeedLayout: Sendable {
    /// Ordinary videos shown before the shelf.
    public let leading: [Video]
    /// Shorts for the shelf; empty means no shelf.
    public let shelf: [Video]
    /// Ordinary videos shown after the shelf.
    public let trailing: [Video]

    /// Number of ordinary videos before the shelf (on a one-column feed).
    public static let videosBeforeShelf = 3

    public init(regular: [Video], shorts: [Video], columns: Int = 1) {
        var seen = Set<String>()
        let feed = regular.filter { seen.insert($0.id).inserted }
        let shelf = shorts.filter { seen.insert($0.id).inserted }
        let columns = max(columns, 1)
        let rowAligned = (Self.videosBeforeShelf + columns - 1) / columns * columns
        let split = shelf.isEmpty ? feed.count : min(rowAligned, feed.count)
        self.leading = Array(feed[..<split])
        self.shelf = shelf
        self.trailing = Array(feed[split...])
    }
}
