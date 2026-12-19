import SmartTubeIOSCore
import SwiftUI

// MARK: - FeedEmptyStateView (#9)

/// The copy and actions for each `FeedEmptyState`. Home and Library both render through this view, so a section
/// reads the same on both screens.
struct FeedEmptyStateView: View {
    let state: FeedEmptyState
    let onSignIn: () -> Void
    let onRefresh: () -> Void
    @Environment(SettingsStore.self) private var store
    @Environment(AuthService.self) private var auth

    var body: some View {
        Group {
            switch state {
            case .signIn:
                AppEmptyStateView(
                    symbol: AppSymbol.personCircleWarning,
                    title: "Sign in to see this section",
                    message: "Your Google account is required.",
                    primary: AppEmptyStateAction("Sign In", identifier: "emptyState.signIn", action: onSignIn)
                )
            case .findChannels:
                AppEmptyStateView(
                    symbol: AppSymbol.personBadgePlus,
                    // Guests follow channels on this device; signed-in feeds come from YouTube subscriptions.
                    // (The channel page shows Follow only to guests.)
                    title: auth.isSignedIn
                        ? "No subscriptions yet"
                        : "Follow channels to see their latest videos here",
                    message: auth.isSignedIn
                        ? "Channels you subscribe to on YouTube appear here."
                        : "Search for a channel and tap Follow.",
                    primary: AppEmptyStateAction("Find channels", identifier: "emptyState.findChannels") {
                        NotificationCenter.default.post(name: .findChannels, object: nil)
                    },
                    // A failed load also lands here; Refresh keeps a retry within reach.
                    secondary: AppEmptyStateAction("Refresh", identifier: "emptyState.refresh", action: onRefresh)
                )
            case .historyOff:
                AppEmptyStateView(
                    symbol: AppSymbol.historyOff,
                    title: "Watch history is off",
                    message: "Videos you watch are not saved while it is off.",
                    // Home and Library forward the setting to their view models, which reload History.
                    primary: AppEmptyStateAction("Turn On History", identifier: "emptyState.turnOnHistory") {
                        store.settings.historyState = .enabled
                    }
                )
            case .historyEmpty:
                AppEmptyStateView(
                    symbol: AppSymbol.clock,
                    title: "No watch history yet",
                    message: "Videos you watch on this device appear here.",
                    secondary: AppEmptyStateAction("Refresh", identifier: "emptyState.refresh", action: onRefresh)
                )
            case .nothingYet:
                AppEmptyStateView(
                    symbol: AppSymbol.tvPlay,
                    title: "Nothing here yet",
                    primary: AppEmptyStateAction("Refresh", identifier: "emptyState.refresh", action: onRefresh)
                )
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("emptyState")
    }
}
