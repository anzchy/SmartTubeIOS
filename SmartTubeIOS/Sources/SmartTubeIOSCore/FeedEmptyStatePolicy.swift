import Foundation

// MARK: - FeedEmptyState

/// What an empty feed section shows (#9). Home and Library use the same state, so the same section reads the
/// same everywhere.
public enum FeedEmptyState: Equatable, Sendable {
    /// The section needs a Google account.
    case signIn
    /// No followed channels yet: offer Find channels.
    case findChannels
    /// History is turned off in Settings.
    case historyOff
    /// History is on but nothing has been watched on this device yet.
    case historyEmpty
    /// Anything else with no items: offer a refresh.
    case nothingYet
}

// MARK: - FeedEmptyStatePolicy

public enum FeedEmptyStatePolicy {
    /// A state shown instead of the section's content, before or regardless of loading: History turned off, or
    /// an account-only section for a guest. Nil when the section should load normally.
    public static func blockingState(
        for section: BrowseSection.SectionType, isSignedIn: Bool, historyEnabled: Bool
    ) -> FeedEmptyState? {
        switch section {
        case .history where !historyEnabled: .historyOff
        case .playlists, .watchLater: isSignedIn ? nil : .signIn
        default: nil
        }
    }

    /// The state for a section that loaded with no items. History is local first, so an empty History never asks
    /// a guest to sign in.
    public static func emptyState(
        for section: BrowseSection.SectionType, isSignedIn: Bool, historyEnabled: Bool, authRequired: Bool
    ) -> FeedEmptyState {
        if let blocking = blockingState(for: section, isSignedIn: isSignedIn, historyEnabled: historyEnabled) {
            return blocking
        }
        switch section {
        case .history: return .historyEmpty
        case .subscriptions, .channels: return .findChannels
        default: return authRequired && !isSignedIn ? .signIn : .nothingYet
        }
    }
}
