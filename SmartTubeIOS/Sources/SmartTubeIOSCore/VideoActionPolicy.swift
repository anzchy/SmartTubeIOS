import Foundation

// MARK: - VideoAction

/// An action offered for one video, from the `···` sheet or the long-press menu (#8).
public enum VideoAction: String, CaseIterable, Sendable {
    case share
    case openChannel
    case saveToWatchLater
    case removeFromWatchLater
    case copyToPlaylist
    case moveToPlaylist
    case addToQueue
    case playNext
    case playIncognito
    case notInterested
    case dontLike
    case dontRecommendChannel
    case download

    /// Removes something or sends negative feedback; shown in the destructive color.
    public var isDestructive: Bool {
        switch self {
        case .removeFromWatchLater, .notInterested, .dontLike, .dontRecommendChannel: true
        default: false
        }
    }

    /// Asks before running. Don't Recommend Channel also adds an on-device channel exclusion, so it is
    /// confirmed; Not Interested runs in one step.
    public var requiresConfirmation: Bool { self == .dontRecommendChannel }
}

// MARK: - VideoActionContext

/// What decides which actions a card offers.
public struct VideoActionContext: Sendable, Equatable {
    /// Regular video cards and Shorts tiles carry different action sets.
    public enum Card: Sendable, Equatable {
        case video
        case short
    }

    public var card: Card
    public var isSignedIn: Bool
    public var hasShareURL: Bool
    /// The video has a non-empty channel ID.
    public var hasChannel: Bool
    /// The playlist being browsed (`"WL"` inside Watch Later), or nil outside a playlist.
    public var playlistId: String?
    public var isUpcoming: Bool
    /// Playlist container cards (Watch Later, Liked, a playlist tile) open details instead.
    public var isPlaylistContainer: Bool
    /// The build ships the Download to Gallery feature.
    public var supportsDownloads: Bool

    public init(
        card: Card = .video, isSignedIn: Bool, hasShareURL: Bool, hasChannel: Bool, playlistId: String? = nil,
        isUpcoming: Bool = false, isPlaylistContainer: Bool = false, supportsDownloads: Bool = false
    ) {
        self.card = card
        self.isSignedIn = isSignedIn
        self.hasShareURL = hasShareURL
        self.hasChannel = hasChannel
        self.playlistId = playlistId
        self.isUpcoming = isUpcoming
        self.isPlaylistContainer = isPlaylistContainer
        self.supportsDownloads = supportsDownloads
    }
}

// MARK: - VideoActionPolicy

/// The single availability rule for video actions on iOS: both the `···` sheet and the long-press menu list
/// exactly these actions, in this order (#8).
public enum VideoActionPolicy {
    public static func actions(for context: VideoActionContext) -> [VideoAction] {
        guard !context.isPlaylistContainer else { return [] }
        let isVideo = context.card == .video
        // Shorts are never premieres; regular upcoming videos cannot be queued, played or downloaded yet.
        let playable = !isVideo || !context.isUpcoming
        var actions: [VideoAction] = []

        if context.hasShareURL { actions.append(.share) }
        if context.hasChannel { actions.append(.openChannel) }
        if context.isSignedIn {
            if isVideo {
                actions.append(context.playlistId == "WL" ? .removeFromWatchLater : .saveToWatchLater)
                actions.append(.copyToPlaylist)
                if context.playlistId != nil { actions.append(.moveToPlaylist) }
            } else {
                actions.append(.saveToWatchLater)
            }
        }
        if playable {
            actions += [.addToQueue, .playNext]
            if isVideo { actions.append(.playIncognito) }
        }
        if context.isSignedIn {
            actions.append(.notInterested)
            if !isVideo { actions.append(.dontLike) }
            if context.hasChannel { actions.append(.dontRecommendChannel) }
        }
        if context.supportsDownloads, playable { actions.append(.download) }
        return actions
    }
}
