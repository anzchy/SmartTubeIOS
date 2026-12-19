import SmartTubeIOSCore
import SwiftUI
import os

// MARK: - ThumbnailState (#5)

/// What a video cover shows. Every state except `.loaded` draws `ThumbnailPlaceholder`, so a card reads as
/// playable (centered play indicator, stable aspect ratio, still tappable) before, without and instead of
/// its image.
enum ThumbnailState: Equatable {
    /// No URL to load.
    case missing
    /// Request in flight, or a failed request with a fallback URL still to try.
    case loading
    case loaded
    /// Every URL in the fallback chain failed.
    case failed

    /// - Parameter hasFallback: whether another URL will be tried after a failure.
    init(url: URL?, phase: AsyncImagePhase, hasFallback: Bool = false) {
        guard url != nil else {
            self = .missing
            return
        }
        switch phase {
        case .success: self = .loaded
        case .failure: self = hasFallback ? .loading : .failed
        default: self = .loading
        }
    }

    var showsProgress: Bool { self == .loading }
}

// MARK: - ThumbnailFallback

enum ThumbnailFallback {
    /// The fallback step to try after `step` failed while showing `current`: the next entry of `fallbacks`
    /// whose URL differs from `current` (a repeated URL would start no new request and stall the chain), or
    /// `nil` when the chain is exhausted. Step `-1` is the primary URL.
    static func nextStep(after step: Int, current: URL?, fallbacks: [URL]) -> Int? {
        var candidate = max(step + 1, 0)
        while candidate < fallbacks.count {
            if fallbacks[candidate] != current { return candidate }
            candidate += 1
        }
        return nil
    }

    /// Records a failed cover request: fallback step and error domain/code only (no video or playlist IDs,
    /// no URLs).
    static func logFailure(step: Int, error: Error, willRetry: Bool) {
        let nsError = error as NSError
        thumbnailLog.debug(
            "cover failed step=\(step) domain=\(nsError.domain, privacy: .public) code=\(nsError.code) retry=\(willRetry)"
        )
    }

    /// Records a card that has no cover URL at all.
    static func logMissing() {
        thumbnailLog.debug("cover missing: no URL")
    }

    private static let thumbnailLog = Logger(subsystem: appSubsystem, category: "thumbnail")
}

// MARK: - ThumbnailPlaceholder

#if os(iOS)

/// `thumbPlaceholder` fill, optional 1 pt `borderSubtle` border and a centered play indicator. Fills whatever
/// frame the caller gives it (16:9 cards, 9:16 Shorts). The play indicator stays at the center in every state;
/// while loading a small spinner sits below it. Decorative: the surrounding play button carries the label.
struct ThumbnailPlaceholder: View {
    var state: ThumbnailState = .missing
    var cornerRadius: CGFloat = 0
    /// `false` when the caller already draws the cover border (the video card strokes all its states once).
    var bordered = true

    /// Distance from the center of the play indicator to the center of the spinner; scales with the glyph.
    @ScaledMetric(relativeTo: .title3) private var spinnerOffset: CGFloat = 28

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        shape
            .fill(AppColor.thumbPlaceholder)
            .overlay {
                if bordered {
                    shape.strokeBorder(AppColor.borderSubtle, lineWidth: AppMetrics.borderWidth)
                }
            }
            .overlay {
                Image(systemName: AppSymbol.playFill)
                    .font(.title3)
                    .foregroundStyle(AppColor.textSecondary)
            }
            .overlay {
                if state.showsProgress {
                    // Tinted with the secondary text color so it stays visible on light covers.
                    ProgressView()
                        .controlSize(.small)
                        .tint(AppColor.textSecondary)
                        .offset(y: spinnerOffset)
                }
            }
            .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("Thumbnail placeholder") {
    VStack(spacing: 16) {
        ForEach([ThumbnailState.missing, .loading, .failed], id: \.self) { state in
            ThumbnailPlaceholder(state: state, cornerRadius: AppMetrics.Radius.card)
                .aspectRatio(16 / 9, contentMode: .fit)
        }
        ThumbnailPlaceholder(state: .loading, cornerRadius: ThumbnailFillView.cornerRadius)
            .aspectRatio(9 / 16, contentMode: .fit)
            .frame(height: 200)
    }
    .padding()
}
#endif
#endif
