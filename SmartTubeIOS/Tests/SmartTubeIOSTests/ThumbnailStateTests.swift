import SwiftUI
import Testing

@testable import SmartTubeIOS

@Suite("Thumbnail display state (#5)")
struct ThumbnailStateTests {
    private struct LoadError: Error {}

    private func url(_ name: String) throws -> URL {
        try #require(URL(string: "https://i.ytimg.com/vi/abc/\(name).jpg"))
    }

    @Test("No URL shows the missing placeholder, whatever the loader reports")
    func missingURL() {
        #expect(ThumbnailState(url: nil, phase: .empty) == .missing)
        #expect(ThumbnailState(url: nil, phase: .failure(LoadError())) == .missing)
        #expect(ThumbnailState(url: nil, phase: .failure(LoadError()), hasFallback: true) == .missing)
    }

    @Test("A requested URL is loading until the loader answers")
    func loading() throws {
        #expect(ThumbnailState(url: try url("hq"), phase: .empty) == .loading)
    }

    @Test("A loaded image is shown")
    func loaded() throws {
        #expect(ThumbnailState(url: try url("hq"), phase: .success(Image(systemName: "photo"))) == .loaded)
    }

    @Test("A failure with fallbacks left keeps loading; the last failure shows the failed placeholder")
    func failure() throws {
        #expect(ThumbnailState(url: try url("hq"), phase: .failure(LoadError()), hasFallback: true) == .loading)
        #expect(ThumbnailState(url: try url("hq"), phase: .failure(LoadError()), hasFallback: false) == .failed)
    }

    @Test("Only the loading state shows a spinner")
    func progressVisibility() {
        #expect(ThumbnailState.loading.showsProgress)
        for state in [ThumbnailState.missing, .loaded, .failed] {
            #expect(!state.showsProgress)
        }
    }

    // MARK: Fallback chain

    @Test("After the primary fails, the first fallback is tried")
    func firstFallback() throws {
        let chain = [try url("sd"), try url("hq"), try url("mq")]
        #expect(ThumbnailFallback.nextStep(after: -1, current: try url("maxres"), fallbacks: chain) == 0)
    }

    @Test("A fallback equal to the failed URL is skipped, so the chain never stalls on the same request")
    func skipsRepeatedURL() throws {
        // No primary URL: step -1 already showed fallbacks.first.
        let chain = [try url("sd"), try url("hq"), try url("mq")]
        #expect(ThumbnailFallback.nextStep(after: -1, current: chain[0], fallbacks: chain) == 1)
        #expect(ThumbnailFallback.nextStep(after: 0, current: chain[0], fallbacks: [chain[0], chain[0]]) == nil)
    }

    @Test("The chain ends after the last fallback")
    func exhausted() throws {
        let chain = [try url("sd"), try url("hq")]
        #expect(ThumbnailFallback.nextStep(after: 1, current: chain[1], fallbacks: chain) == nil)
        #expect(ThumbnailFallback.nextStep(after: -1, current: try url("hq"), fallbacks: []) == nil)
    }
}

// MARK: - Rendered placeholder geometry

#if os(iOS)

/// Renders the real views and inspects pixels: the cover fills the frame it is given (16:9 cards, 9:16 Shorts)
/// and the play indicator sits at the center in every state.
@MainActor
@Suite("Thumbnail placeholder rendering (#5)")
struct ThumbnailPlaceholderRenderingTests {
    private static let card = CGSize(width: 320, height: 180)
    private static let shorts = CGSize(width: 180, height: 320)

    /// Bounding box of pixels that differ clearly from the fill color sampled near the top-left corner,
    /// ignoring a 3 pt margin (border and rounded corners).
    private func glyphBounds(_ view: some View, size: CGSize, scheme: ColorScheme = .light) throws -> CGRect {
        let renderer = ImageRenderer(
            content: view.frame(width: size.width, height: size.height).environment(\.colorScheme, scheme))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        #expect(image.width == Int(size.width))
        #expect(image.height == Int(size.height))
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        // Draw inside the buffer's lifetime; the context must not outlive the pointer.
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        try #require(drawn)
        func rgb(_ x: Int, _ y: Int) -> (Int, Int, Int) {
            let i = (y * width + x) * 4
            return (Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]))
        }
        let fill = rgb(10, 10)
        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1
        for y in 3..<(height - 3) {
            for x in 3..<(width - 3) {
                let p = rgb(x, y)
                if abs(p.0 - fill.0) + abs(p.1 - fill.1) + abs(p.2 - fill.2) > 60 {
                    minX = min(minX, x)
                    minY = min(minY, y)
                    maxX = max(maxX, x)
                    maxY = max(maxY, y)
                }
            }
        }
        try #require(maxX >= 0, "no play indicator drawn")
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    @Test(
        "Missing and failed covers draw a centered play indicator in 16:9 and 9:16",
        arguments: [ThumbnailState.missing, .failed])
    func centeredGlyph(state: ThumbnailState) throws {
        for scheme in [ColorScheme.light, .dark] {
            for size in [Self.card, Self.shorts] {
                let view = ThumbnailPlaceholder(state: state, cornerRadius: ThumbnailFillView.cornerRadius)
                let box = try glyphBounds(view, size: size, scheme: scheme)
                #expect(abs(box.midX - size.width / 2) <= 3, "glyph off-center horizontally in \(size) \(scheme)")
                #expect(abs(box.midY - size.height / 2) <= 3, "glyph off-center vertically in \(size) \(scheme)")
            }
        }
    }

    /// `ImageRenderer` does not rasterize the indeterminate spinner, so this checks only that the play glyph
    /// keeps its position when the placeholder switches to the loading state.
    @Test("While loading, the play indicator stays where it is")
    func loadingKeepsGlyphInPlace() throws {
        for size in [Self.card, Self.shorts] {
            let idle = try glyphBounds(ThumbnailPlaceholder(state: .missing), size: size)
            let loading = try glyphBounds(ThumbnailPlaceholder(state: .loading), size: size)
            #expect(abs(loading.minY - idle.minY) <= 1, "glyph moved while loading in \(size)")
            #expect(abs(loading.midX - idle.midX) <= 1, "glyph moved while loading in \(size)")
        }
    }

    @Test("Shorts tile without a URL fills its 9:16 frame and shows the centered play indicator")
    func shortsTileWithoutURL() throws {
        for scheme in [ColorScheme.light, .dark] {
            let box = try glyphBounds(ThumbnailFillView(primaryURL: nil), size: Self.shorts, scheme: scheme)
            #expect(abs(box.midX - Self.shorts.width / 2) <= 3)
            #expect(abs(box.midY - Self.shorts.height / 2) <= 3)
        }
    }
}
#endif
