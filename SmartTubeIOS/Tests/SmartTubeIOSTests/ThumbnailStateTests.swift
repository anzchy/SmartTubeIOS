import SwiftUI
import Testing

@testable import SmartTubeIOS

@Suite("Thumbnail display state (#5)")
struct ThumbnailStateTests {
    private struct LoadError: Error {}
    private let url = URL(string: "https://i.ytimg.com/vi/abc/hqdefault.jpg")

    @Test("No URL shows the missing placeholder, whatever the loader reports")
    func missingURL() {
        #expect(ThumbnailState(url: nil, phase: .empty) == .missing)
        #expect(ThumbnailState(url: nil, phase: .failure(LoadError())) == .missing)
    }

    @Test("A requested URL is loading until the loader answers")
    func loading() {
        #expect(ThumbnailState(url: url, phase: .empty) == .loading)
    }

    @Test("A loaded image is shown")
    func loaded() {
        #expect(ThumbnailState(url: url, phase: .success(Image(systemName: "photo"))) == .loaded)
    }

    @Test("A failure with fallbacks left keeps loading; the last failure shows the failed placeholder")
    func failure() {
        #expect(ThumbnailState(url: url, phase: .failure(LoadError()), hasFallback: true) == .loading)
        #expect(ThumbnailState(url: url, phase: .failure(LoadError()), hasFallback: false) == .failed)
    }

    @Test("Only the loaded state hides the placeholder; every other state shows the play indicator")
    func placeholderVisibility() {
        #expect(!ThumbnailState.loaded.showsPlaceholder)
        for state in [ThumbnailState.missing, .loading, .failed] {
            #expect(state.showsPlaceholder)
        }
        #expect(ThumbnailState.loading.showsProgress)
        #expect(!ThumbnailState.failed.showsProgress)
        #expect(!ThumbnailState.missing.showsProgress)
    }
}
