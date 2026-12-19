import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - Search quick filters (#7)

@Suite("Search quick filters (#7)")
struct SearchQuickFilterTests {

    @Test("All is selected only when the applied filter is at its default")
    func allSelection() {
        #expect(SearchQuickFilter.all.isSelected(in: .default))
        #expect(!SearchQuickFilter.all.isSelected(in: SearchFilter(sortOrder: .viewCount)))
        #expect(!SearchQuickFilter.all.isSelected(in: SearchFilter(type: .video)))
    }

    @Test("Videos and a date compose")
    func composition() {
        let filter = SearchQuickFilter.today.toggled(in: SearchQuickFilter.videos.toggled(in: .default))
        #expect(filter == SearchFilter(uploadDate: .today, type: .video))
        #expect(SearchQuickFilter.videos.isSelected(in: filter))
        #expect(SearchQuickFilter.today.isSelected(in: filter))
        #expect(!SearchQuickFilter.thisWeek.isSelected(in: filter))
        #expect(!SearchQuickFilter.all.isSelected(in: filter))
    }

    @Test("Today and This week replace each other")
    func datesAreExclusive() {
        let filter = SearchQuickFilter.thisWeek.toggled(in: SearchQuickFilter.today.toggled(in: .default))
        #expect(filter.uploadDate == .thisWeek)
        #expect(!SearchQuickFilter.today.isSelected(in: filter))
    }

    @Test("Tapping an active criterion clears it and keeps the others")
    func tappingActiveClears() {
        let start = SearchFilter(sortOrder: .viewCount, uploadDate: .today, type: .video)
        #expect(SearchQuickFilter.videos.toggled(in: start) == SearchFilter(sortOrder: .viewCount, uploadDate: .today))
        #expect(SearchQuickFilter.today.toggled(in: start) == SearchFilter(sortOrder: .viewCount, type: .video))
    }

    @Test("Videos replaces another content type picked in the sheet")
    func videosReplacesOtherType() {
        let filter = SearchQuickFilter.videos.toggled(in: SearchFilter(type: .playlist))
        #expect(filter.type == .video)
    }

    @Test("All resets every Search criterion, including sheet-only ones")
    func allResets() {
        let start = SearchFilter(sortOrder: .rating, uploadDate: .thisYear, type: .channel, duration: .long)
        #expect(SearchQuickFilter.all.toggled(in: start) == .default)
        #expect(SearchQuickFilter.all.toggled(in: .default) == .default)
    }

    @Test("Quick chips appear in the selected Search order")
    func order() {
        #expect(SearchQuickFilter.allCases == [.all, .videos, .today, .thisWeek])
    }
}

@MainActor
@Suite("Search suggestions (#7)")
struct SearchSuggestionTermsTests {
    @Test("Recommended terms contain no hard-coded year")
    func noYear() {
        let year = /\b(19|20)\d{2}\b/
        for term in SearchViewModel.recommendedTerms {
            #expect(term.firstMatch(of: year) == nil, "\(term) contains a year")
        }
    }
}
