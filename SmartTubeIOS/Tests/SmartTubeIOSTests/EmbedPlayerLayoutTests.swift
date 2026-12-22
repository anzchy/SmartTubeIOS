import CoreGraphics
import Testing

@testable import SmartTubeIOS

/// Variant D frame math for the YouTube embed player (#13): the video is a 16:9 rectangle and every
/// app control sits outside it.
@Suite("Embed player layout")
struct EmbedPlayerLayoutTests {
    private let aspect: CGFloat = 16.0 / 9.0

    @Test("Portrait: the video is full width, 16:9, directly under the header")
    func portraitVideo() {
        let layout = EmbedPlayerLayout(
            container: CGSize(width: 393, height: 759), headerHeight: 64, controlBandWidth: 64)
        #expect(!layout.isLandscape)
        #expect(layout.video.minX == 0)
        #expect(layout.video.minY == 64)
        #expect(layout.video.width == 393)
        #expect(abs(layout.video.height - 393 / aspect) < 0.001)
    }

    @Test("Portrait: header above, controls below, nothing overlaps the video")
    func portraitRegionsDisjoint() {
        let layout = EmbedPlayerLayout(
            container: CGSize(width: 393, height: 759), headerHeight: 64, controlBandWidth: 64)
        #expect(layout.header == CGRect(x: 0, y: 0, width: 393, height: 64))
        #expect(layout.controls.minY == layout.video.maxY)
        #expect(layout.controls.maxY == 759)
        #expect(!layout.controls.intersects(layout.video))
        #expect(!layout.header.intersects(layout.video))
    }

    @Test("Landscape: the video is 16:9 against the leading edge with the band on the right")
    func landscapeVideo() {
        let layout = EmbedPlayerLayout(
            container: CGSize(width: 750, height: 353), headerHeight: 64, controlBandWidth: 64)
        #expect(layout.isLandscape)
        #expect(layout.video.minX == 0)
        #expect(abs(layout.video.width / layout.video.height - aspect) < 0.001)
        #expect(layout.controls.minX >= layout.video.maxX)
        #expect(layout.controls.maxX == 750)
        #expect(layout.controls.width >= 64)
        #expect(!layout.controls.intersects(layout.video))
        #expect(layout.header == .zero)
    }

    @Test("Landscape: a narrow container shrinks the video to leave room for the band")
    func landscapeShrinksForBand() {
        // Full height 353 would need 627 wide; 750 leaves 123 for the band.
        let roomy = EmbedPlayerLayout(
            container: CGSize(width: 750, height: 353), headerHeight: 0, controlBandWidth: 64)
        #expect(roomy.video.height == 353)
        // 640 wide cannot fit the full height plus a 64 pt band.
        let tight = EmbedPlayerLayout(
            container: CGSize(width: 640, height: 353), headerHeight: 0, controlBandWidth: 64)
        #expect(tight.video.height < 353)
        #expect(tight.controls.width >= 64)
        // The shrunken video stays vertically centred.
        #expect(abs(tight.video.midY - 353 / 2) < 0.001)
    }

    @Test("Landscape: the video never exceeds the container height")
    func landscapeClamped() {
        let layout = EmbedPlayerLayout(
            container: CGSize(width: 2000, height: 300), headerHeight: 0, controlBandWidth: 64)
        #expect(layout.video.height == 300)
        #expect(layout.video.maxX <= 2000 - 64)
    }

    @Test("A square container is treated as portrait")
    func squareIsPortrait() {
        let layout = EmbedPlayerLayout(
            container: CGSize(width: 500, height: 500), headerHeight: 64, controlBandWidth: 64)
        #expect(!layout.isLandscape)
    }

    @Test("Degenerate containers produce empty frames instead of negative sizes")
    func degenerate() {
        let layout = EmbedPlayerLayout(
            container: CGSize(width: 0, height: 0), headerHeight: 64, controlBandWidth: 64)
        #expect(layout.video.width >= 0 && layout.video.height >= 0)
        #expect(layout.controls.width >= 0 && layout.controls.height >= 0)
    }

    @Test("Portrait columns: seek buttons clear the play button on a 375 pt phone")
    func seekButtonsClearPlayButton() {
        let total: CGFloat = 375 - 16
        let centres = PlayerControlColumns.centres(total: total)
        let middle = total / 2
        let playRadius: CGFloat = 24
        let seekRadius: CGFloat = 23
        #expect(centres.count == 4)
        #expect(abs(centres[1] + centres[2] - total) < 0.001)
        #expect(middle - centres[1] - playRadius - seekRadius >= 4)
        #expect(centres[2] - middle - playRadius - seekRadius >= 4)
    }

    @Test("Portrait columns add up to the row width")
    func columnsFillTheRow() {
        let widths = PlayerControlColumns.widths(total: 393)
        #expect(abs(widths.reduce(0, +) - 393) < 0.001)
    }

    @Test("Swipe regions never intersect the embedded video")
    func swipeRegionsAvoidVideo() {
        let sizes = [CGSize(width: 393, height: 759), CGSize(width: 852, height: 393), CGSize(width: 375, height: 603)]
        for size in sizes {
            let layout = EmbedPlayerLayout(container: size, headerHeight: 72, controlBandWidth: 60)
            #expect(!layout.appRegions.isEmpty)
            for region in layout.appRegions { #expect(!region.intersects(layout.video)) }
        }
    }
}

/// Spacing of the TOS player's own controls (#38, #39).
@Suite("TOS control spacing")
struct TOSControlSpacingTests {
    @Test("Portrait: seek sits 90 pt from play, closer below 375 pt", arguments: [430, 393, 375, 360, 320, 280])
    func portraitSeekOffset(width: CGFloat) {
        let offset = TOSControlSpacing.portraitSeekOffset(width: width)
        #expect(width >= 375 ? offset == 90 : offset < 90)
        let radius: CGFloat = 24
        #expect(offset - radius >= radius, "Seek must not overlap play")
        #expect(width / 2 - offset - radius >= 44, "Seek must not reach the 44 pt Back target")
    }

    @Test("Landscape: full spacing on a 16e-size band and taller", arguments: [355, 369, 372, 393, 440])
    func bandFullSpacing(height: CGFloat) {
        #expect(TOSControlSpacing.bandGroupSpacing(height: height) == 25)
    }

    @Test(
        "Landscape: short bands shrink the spacing evenly",
        arguments: [(340, 20), (320, 40.0 / 3), (295, 5), (280, 0)])
    func bandShrinks(height: CGFloat, expected: CGFloat) throws {
        let spacing = try #require(TOSControlSpacing.bandGroupSpacing(height: height))
        #expect(abs(spacing - expected) < 0.001)
    }

    @Test("Landscape: the group and both ends always fit, with no jump in spacing")
    func bandAlwaysFits() throws {
        var previous: CGFloat = 0
        for height in stride(from: CGFloat(280), through: 440, by: 1) {
            let spacing = try #require(TOSControlSpacing.bandGroupSpacing(height: height))
            let group = 4 * 44 + 3 * spacing
            #expect((height - group) / 2 - 44 >= 8 - 0.001, "The centred group must clear both ends")
            #expect(spacing >= previous && spacing - previous <= 0.34)
            previous = spacing
        }
    }

    @Test("Landscape: below 280 pt the band scrolls", arguments: [279, 200, 0])
    func bandScrolls(height: CGFloat) {
        #expect(TOSControlSpacing.bandGroupSpacing(height: height) == nil)
    }
}
