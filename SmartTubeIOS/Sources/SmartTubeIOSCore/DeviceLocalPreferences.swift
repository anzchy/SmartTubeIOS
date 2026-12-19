import Foundation

// MARK: - DeviceLocalPreferences (#6)

/// Preferences kept on this device only: plain `UserDefaults` keys, outside `AppSettings` and its iCloud sync.
/// They survive relaunches and sign-in cycles; Reset All Settings clears them.
public enum DeviceLocalPreferences {
    /// Set once the guest dismisses Home's sign-in banner.
    public static let signInBannerDismissedKey = "deviceLocal.signInBannerDismissed"

    public static func isSignInBannerDismissed(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: signInBannerDismissedKey)
    }

    public static func dismissSignInBanner(in defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: signInBannerDismissedKey)
    }

    /// Clears every device-local preference (Reset All Settings).
    public static func reset(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: signInBannerDismissedKey)
    }
}
