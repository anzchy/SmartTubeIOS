import SwiftUI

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

    var showsPlaceholder: Bool { self != .loaded }
    var showsProgress: Bool { self == .loading }
}

// MARK: - ThumbnailPlaceholder

/// `thumbPlaceholder` fill, 1 pt `borderSubtle` border and a centered play indicator. Fills whatever frame the
/// caller gives it (16:9 cards, 9:16 Shorts). Decorative: the surrounding play button carries the label.
struct ThumbnailPlaceholder: View {
    var state: ThumbnailState = .missing

    var body: some View {
        Rectangle()
            .fill(AppColor.thumbPlaceholder)
            .overlay {
                Rectangle().strokeBorder(AppColor.borderSubtle, lineWidth: AppMetrics.borderWidth)
            }
            .overlay {
                VStack(spacing: AppMetrics.Spacing.small) {
                    Image(systemName: AppSymbol.playFill)
                        .font(.title3)
                        .foregroundStyle(AppColor.textSecondary)
                    if state.showsProgress {
                        // Tinted with the secondary text color so it stays visible on light covers.
                        ProgressView()
                            .controlSize(.small)
                            .tint(AppColor.textSecondary)
                    }
                }
            }
            .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("Thumbnail placeholder") {
    VStack(spacing: 16) {
        ForEach([ThumbnailState.missing, .loading, .failed], id: \.self) { state in
            ThumbnailPlaceholder(state: state)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: AppMetrics.Radius.card))
        }
        ThumbnailPlaceholder(state: .loading)
            .aspectRatio(9 / 16, contentMode: .fit)
            .frame(height: 200)
    }
    .padding()
}
#endif
