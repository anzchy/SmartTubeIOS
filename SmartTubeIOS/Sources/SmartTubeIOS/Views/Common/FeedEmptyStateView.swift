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
                    title: "Follow channels to see their latest videos here",
                    message: "Search for a channel and tap Follow.",
                    primary: AppEmptyStateAction("Find channels", identifier: "emptyState.findChannels") {
                        NotificationCenter.default.post(name: .findChannels, object: nil)
                    }
                )
            case .historyOff:
                AppEmptyStateView(
                    symbol: AppSymbol.historyOff,
                    title: "Watch history is off",
                    message: "Videos you watch are not saved while it is off.",
                    primary: AppEmptyStateAction("Turn On History", identifier: "emptyState.turnOnHistory") {
                        store.settings.historyState = .enabled
                    }
                )
            case .historyEmpty:
                AppEmptyStateView(
                    symbol: AppSymbol.clock,
                    title: "No watch history yet",
                    message: "Videos you watch on this device appear here."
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
