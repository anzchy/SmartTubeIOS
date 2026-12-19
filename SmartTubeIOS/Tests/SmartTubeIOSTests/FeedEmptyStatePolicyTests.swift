import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - Empty states (#9)

@Suite("Feed empty state policy (#9)")
struct FeedEmptyStatePolicyTests {
    private typealias Section = BrowseSection.SectionType

    @Test("Subscriptions and channels invite the user to find channels, signed in or not")
    func subscriptions() {
        for signedIn in [false, true] {
            for section in [Section.subscriptions, .channels] {
                #expect(
                    FeedEmptyStatePolicy.emptyState(
                        for: section, isSignedIn: signedIn, historyEnabled: true, authRequired: !signedIn)
                        == .findChannels)
            }
        }
    }

    @Test("Empty History is local: a guest sees the empty state, not a sign-in prompt")
    func historyEmpty() {
        #expect(
            FeedEmptyStatePolicy.emptyState(for: .history, isSignedIn: false, historyEnabled: true, authRequired: true)
                == .historyEmpty)
        #expect(
            FeedEmptyStatePolicy.emptyState(for: .history, isSignedIn: true, historyEnabled: true, authRequired: false)
                == .historyEmpty)
    }

    @Test("History turned off shows its own state, even before anything loads")
    func historyOff() {
        #expect(
            FeedEmptyStatePolicy.emptyState(
                for: .history, isSignedIn: false, historyEnabled: false, authRequired: false)
                == .historyOff)
        #expect(
            FeedEmptyStatePolicy.blockingState(for: .history, isSignedIn: true, historyEnabled: false) == .historyOff)
        #expect(FeedEmptyStatePolicy.blockingState(for: .history, isSignedIn: false, historyEnabled: true) == nil)
    }

    @Test("Account-only sections ask a guest to sign in")
    func accountSections() {
        for section in [Section.playlists, .watchLater] {
            #expect(
                FeedEmptyStatePolicy.blockingState(for: section, isSignedIn: false, historyEnabled: true) == .signIn)
            #expect(FeedEmptyStatePolicy.blockingState(for: section, isSignedIn: true, historyEnabled: true) == nil)
        }
        #expect(
            FeedEmptyStatePolicy.emptyState(for: .music, isSignedIn: false, historyEnabled: true, authRequired: true)
                == .signIn)
    }

    @Test("Anything else that is empty offers a refresh")
    func nothingYet() {
        #expect(
            FeedEmptyStatePolicy.emptyState(
                for: .playlists, isSignedIn: true, historyEnabled: true, authRequired: false)
                == .nothingYet)
        #expect(
            FeedEmptyStatePolicy.emptyState(for: .music, isSignedIn: false, historyEnabled: true, authRequired: false)
                == .nothingYet)
    }
}

@MainActor
@Suite("Find channels (#9)")
struct FindChannelsTests {
    @Test("Find channels empties the query and results, resets filters, keeps history, and asks for focus")
    func findChannels() async {
        let store = SearchHistoryStore(suiteName: "test-\(UUID().uuidString)")
        await store.add("earlier search")
        let mock = MockInnerTubeAPI()
        mock.suggestionsResult = ["swift concurrency"]
        let result = Video(id: "result_AAAA", title: "Result", channelTitle: "Channel")
        mock.searchResult = VideoGroup(title: "Search", videos: [result])
        let vm = SearchViewModel(api: mock, historyStore: store)
        await vm.loadHistory()
        vm.query = "swift"
        vm.filter = SearchFilter(uploadDate: .today, type: .video)
        vm.search()
        let deadline = Date().addingTimeInterval(2)
        while vm.results.isEmpty, Date() < deadline { await Task.yield() }
        #expect(!vm.results.isEmpty, "Results to clear")
        // `search()` records the query; leave the earlier entry as the only one we check for.
        await vm.loadHistory()
        await vm.updateSuggestions(for: "swift")
        let suggestDeadline = Date().addingTimeInterval(2)
        while vm.suggestions != ["swift concurrency"], Date() < suggestDeadline { await Task.yield() }
        #expect(vm.suggestions == ["swift concurrency"], "Suggestions for the old query, to be reset")

        vm.findChannels()

        #expect(vm.query.isEmpty)
        #expect(vm.results.isEmpty)
        #expect(vm.filter == .default)
        #expect(vm.isFocusRequested)
        #expect(vm.history.map(\.query).contains("earlier search"))
        #expect(vm.suggestions == SearchViewModel.recommendedTerms)
    }
}
