import Foundation

// MARK: - SearchQuickFilter (#7)

/// Capsule shortcuts above Search results. They edit the same applied `SearchFilter` as the filter sheet.
///
/// - `videos` sets the content type; `today` / `thisWeek` set the upload date. A type and a date compose.
/// - Tapping an active shortcut clears that criterion only.
/// - `all` resets every Search criterion (global preferences such as Hide Shorts live elsewhere) and is
///   selected when the filter is at its default.
public enum SearchQuickFilter: CaseIterable, Sendable {
    case all
    case videos
    case today
    case thisWeek

    public var label: String {
        switch self {
        case .all: return "All"
        case .videos: return "Videos"
        case .today: return "Today"
        case .thisWeek: return "This week"
        }
    }

    public func isSelected(in filter: SearchFilter) -> Bool {
        switch self {
        case .all: return filter.isDefault
        case .videos: return filter.type == .video
        case .today: return filter.uploadDate == .today
        case .thisWeek: return filter.uploadDate == .thisWeek
        }
    }

    /// The filter after tapping this shortcut.
    public func toggled(in filter: SearchFilter) -> SearchFilter {
        var next = filter
        switch self {
        case .all:
            return .default
        case .videos:
            next.type = filter.type == .video ? .any : .video
        case .today:
            next.uploadDate = filter.uploadDate == .today ? .anytime : .today
        case .thisWeek:
            next.uploadDate = filter.uploadDate == .thisWeek ? .anytime : .thisWeek
        }
        return next
    }
}
