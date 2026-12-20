import SwiftUI

// MARK: - SettingsLock (#126, #11)

/// Whether the current Settings visit has passed the PIN check. One instance per Settings screen, shared with the
/// pages it pushes: the tab's NavigationStack keeps a pushed page when the root locks, so each page checks too.
@MainActor @Observable
final class SettingsLock {
    var isUnlocked = false
}

/// Shows the PIN lock instead of `content` while a PIN is set and this visit is locked (iOS sub-pages, #11).
/// Unlocking here unlocks the whole visit. Without a lock (tvOS, native macOS, previews) it shows `content`.
struct SettingsPINGate<Content: View>: View {
    @Environment(SettingsStore.self) private var store
    let lock: SettingsLock?
    @ViewBuilder let content: () -> Content

    var body: some View {
        if let lock, let hash = store.settings.settingsPINHash, !lock.isUnlocked {
            SettingsPINLockView(expectedHash: hash) { lock.isUnlocked = true }
        } else {
            content()
                .environment(lock)
        }
    }
}
