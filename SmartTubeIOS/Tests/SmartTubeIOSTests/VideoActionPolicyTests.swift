import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - Video action availability (#8)

@Suite("Video action policy (#8)")
struct VideoActionPolicyTests {
    private func context(
        card: VideoActionContext.Card = .video, signedIn: Bool = false, share: Bool = true, channel: Bool = true,
        playlistId: String? = nil, upcoming: Bool = false, container: Bool = false, downloads: Bool = false
    ) -> VideoActionContext {
        VideoActionContext(
            card: card, isSignedIn: signedIn, hasShareURL: share, hasChannel: channel, playlistId: playlistId,
            isUpcoming: upcoming, isPlaylistContainer: container, supportsDownloads: downloads)
    }

    @Test("A guest sees share, channel and playback actions only")
    func guestVideo() {
        #expect(
            VideoActionPolicy.actions(for: context())
                == [.share, .openChannel, .addToQueue, .playNext, .playIncognito])
    }

    @Test("A signed-in user also gets Watch Later, playlists and feedback, in menu order")
    func signedInVideo() {
        #expect(
            VideoActionPolicy.actions(for: context(signedIn: true, downloads: true))
                == [
                    .share, .openChannel, .saveToWatchLater, .copyToPlaylist, .addToQueue, .playNext,
                    .playIncognito, .notInterested, .dontRecommendChannel, .download,
                ])
    }

    @Test("Inside Watch Later the card offers Remove and Move instead of Save")
    func watchLaterPlaylist() {
        let actions = VideoActionPolicy.actions(for: context(signedIn: true, playlistId: "WL"))
        #expect(actions.contains(.removeFromWatchLater))
        #expect(!actions.contains(.saveToWatchLater))
        #expect(actions.contains(.moveToPlaylist))
    }

    @Test("Individual videos in another playlist keep Move to Playlist")
    func otherPlaylist() {
        let actions = VideoActionPolicy.actions(for: context(signedIn: true, playlistId: "PL123"))
        #expect(actions.contains(.saveToWatchLater))
        #expect(actions.contains(.moveToPlaylist))
    }

    @Test("Upcoming premieres drop queue, incognito and download actions")
    func upcoming() {
        let actions = VideoActionPolicy.actions(for: context(signedIn: true, upcoming: true, downloads: true))
        #expect(
            actions == [
                .share, .openChannel, .saveToWatchLater, .copyToPlaylist, .notInterested, .dontRecommendChannel,
            ]
        )
    }

    @Test("Playlist container cards get no video actions")
    func container() {
        #expect(VideoActionPolicy.actions(for: context(signedIn: true, container: true)).isEmpty)
    }

    @Test("Without a channel ID there is no Open Channel or Don't Recommend Channel")
    func noChannel() {
        let actions = VideoActionPolicy.actions(for: context(signedIn: true, channel: false))
        #expect(!actions.contains(.openChannel))
        #expect(!actions.contains(.dontRecommendChannel))
        #expect(actions.contains(.notInterested))
    }

    @Test("Without a share URL there is no Share")
    func noShare() {
        #expect(!VideoActionPolicy.actions(for: context(share: false)).contains(.share))
    }

    @Test("Shorts keep their own set: Save, queue, Don't Like, no playlists or incognito")
    func short() {
        #expect(
            VideoActionPolicy.actions(for: context(card: .short, signedIn: true, playlistId: "WL", downloads: true))
                == [
                    .share, .openChannel, .saveToWatchLater, .addToQueue, .playNext, .notInterested, .dontLike,
                    .dontRecommendChannel, .download,
                ])
    }

    @Test("Only Don't Recommend Channel asks for confirmation")
    func confirmation() {
        #expect(VideoAction.allCases.filter(\.requiresConfirmation) == [.dontRecommendChannel])
    }

    @Test("Feedback and removal actions are destructive")
    func destructive() {
        #expect(
            Set(VideoAction.allCases.filter(\.isDestructive))
                == [.removeFromWatchLater, .notInterested, .dontLike, .dontRecommendChannel])
    }
}
