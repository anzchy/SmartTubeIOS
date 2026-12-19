import SwiftUI

// MARK: - ThumbnailFillView
//
// Loads a thumbnail URL and fills its frame with the image, cropped to fit
// (scaledToFill + clipped). Falls back through `fallbackURLs` on load error.
//
// Uses GeometryReader to give AsyncImage explicit pixel dimensions so that
// scaledToFill is always constrained to exactly the offered frame — the only
// reliable way to prevent SwiftUI layout bleed with fill-mode images.

struct ThumbnailFillView: View {
    /// Matches the Shorts card's clip shape.
    static let cornerRadius: CGFloat = 8

    /// Primary URL to try first.
    let primaryURL: URL?
    /// Ordered fallbacks tried after `primaryURL` fails.
    var fallbackURLs: [URL] = []

    @State private var fallbackIndex: Int = -1

    private var activeURL: URL? {
        if fallbackIndex < 0 { return primaryURL }
        guard fallbackIndex < fallbackURLs.count else { return nil }
        return fallbackURLs[fallbackIndex]
    }

    var body: some View {
        GeometryReader { geo in
            AsyncImage(url: activeURL) { phase in
                switch phase {
                case .success(let img):
                    img.resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                case .failure(let error):
                    let url = activeURL
                    let next = ThumbnailFallback.nextStep(after: fallbackIndex, current: url, fallbacks: fallbackURLs)
                    placeholder(ThumbnailState(url: url, phase: phase, hasFallback: next != nil), inFlight: false)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .onAppear {
                            ThumbnailFallback.logFailure(step: fallbackIndex, error: error, willRetry: next != nil)
                            if let next { fallbackIndex = next }
                        }
                default:
                    placeholder(ThumbnailState(url: activeURL, phase: phase), inFlight: true)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .onAppear { if activeURL == nil { ThumbnailFallback.logMissing() } }
                }
            }
        }
        // Reset fallback chain when the primary URL changes (new video reused in cell).
        .task(id: primaryURL) { fallbackIndex = -1 }
    }

    /// iOS (including Mac Catalyst): the design-system placeholder (#5); its spinner is tinted so it stays
    /// visible on light covers. The Shorts card clips the tile to its rounded shape, so the border is drawn with
    /// the same radius. tvOS keeps the previous grey fill with a white spinner while the request is in flight.
    @ViewBuilder
    private func placeholder(_ state: ThumbnailState, inFlight: Bool) -> some View {
        #if os(iOS)
        ThumbnailPlaceholder(state: state, cornerRadius: Self.cornerRadius)
        #else
        if inFlight {
            Color.secondary.opacity(0.15).overlay { ProgressView().tint(.white) }
        } else {
            Color.secondary.opacity(0.15)
        }
        #endif
    }
}
