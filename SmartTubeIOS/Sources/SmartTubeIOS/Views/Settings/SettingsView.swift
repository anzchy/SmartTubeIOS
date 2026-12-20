import AuthenticationServices
import SmartTubeIOSCore
import SwiftUI

// MARK: - SettingsView
//
// App preferences.  Mirrors the Android settings presenters
// (PlayerData, MainUIData, SponsorBlockData, DeArrowData, AccountsData).

public struct SettingsView: View {
    @Environment(AuthService.self) private var auth
    @Environment(SettingsStore.self) private var store
    @Environment(\.isSelectedTab) private var isSelectedTab
    @State private var showSignIn = false
    @State private var reportSent = false
    #if os(tvOS)
    @State private var showGithubQR = false
    #endif
    /// #126: whether the current visit to this screen has already passed the PIN
    /// check. Reset to `false` on `.onDisappear` (see body) so leaving and coming back
    /// to Settings (e.g. switching tabs) re-locks it — a parental-control PIN that
    /// only had to be entered once per app launch wouldn't stop a kid who's already
    /// seen the tab switch away and back.
    @State private var lock = SettingsLock()
    @State private var parentalControlsSheetMode: ParentalControlsMode?
    @State private var confirmClearLocalHistory = false
    @State private var confirmResetAll = false

    public init() {}

    public var body: some View {
        Group {
            if let pinHash = store.settings.settingsPINHash, !lock.isUnlocked {
                SettingsPINLockView(expectedHash: pinHash) { lock.isUnlocked = true }
            } else {
                settingsForm
            }
        }
        #if os(iOS)
        // Sub-pages push over the root, which fires onDisappear; lock when the Settings tab is left instead (#11).
        // A sub-page left open stays on the tab's stack, so each one is wrapped in `guarded` and locks too.
        .onChange(of: isSelectedTab) { _, selected in
            if !selected, store.settings.settingsPINHash != nil { lock.isUnlocked = false }
        }
        #else
        .onDisappear {
            if store.settings.settingsPINHash != nil { lock.isUnlocked = false }
        }
        #endif
    }

    /// Whoever just set the PIN in this view's sheet has entered it twice: keep this visit open; the next visit
    /// locks (#10). Only this view, so another window's Settings stays locked.
    private func keepUnlockedAfterSettingPIN() {
        #if os(iOS)
        lock.isUnlocked = true
        #endif
    }

    /// iOS: a pushed Settings page shows the PIN lock while this visit is locked (#11). Elsewhere, the page itself.
    @ViewBuilder
    private func guarded<Page: View>(_ page: Page) -> some View {
        #if os(iOS)
        SettingsPINGate(lock: lock) { page }
        #else
        page
        #endif
    }

    private var settingsForm: some View {
        Form {
            #if os(iOS)
            // #11: grouped root with sub-pages, so the root fits in about two screens.
            accountSection
            appearanceSection
            feedSection
            sponsorBlockRootSection
            privacySection
            aboutSection
            dangerZoneSection
            #else
            accountSection
            playerSection
            generalSection
            uiSection
            sponsorBlockSection
            deArrowSection
            parentalControlsSection
            #if os(macOS)
            experimentalSection
            #endif
            aboutSection
            #endif
        }
        #if os(macOS)
        .formStyle(.grouped)
        #endif
        // The clear row (and its dialog) disappears when history empties, e.g. via iCloud
        // sync; drop a pending confirmation so it cannot reappear later unprompted.
        .onChange(of: LocalWatchHistoryStore.shared.entries.isEmpty) { _, isEmpty in
            if isEmpty { confirmClearLocalHistory = false }
        }
        // Hide the navigation bar on tvOS only — a visible nav bar there conflicts with the
        // TabView tab bar scroll-hide animation (issue #102 / gh-34). On iOS a hidden bar let
        // the form scroll under the status bar (#3), so iOS shows a large title instead.
        // .navigationBar placement is unavailable on macOS.
        #if os(tvOS)
        .toolbar(.hidden, for: .navigationBar)
        #elseif os(iOS)
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        #endif
        #if os(tvOS)
        .sheet(isPresented: $showGithubQR) {
            GitHubQRView()
        }
        #endif
        .sheet(item: $parentalControlsSheetMode) { mode in
            ParentalControlsSheet(mode: mode, onPINSet: keepUnlockedAfterSettingPIN)
        }
    }

    // MARK: - Parental Controls

    @ViewBuilder
    private var pinRows: some View {
        if store.settings.settingsPINHash == nil {
            Button("Set PIN") { parentalControlsSheetMode = .set }
                .accessibilityIdentifier("settings.setPINButton")
        } else {
            Button("Change PIN") { parentalControlsSheetMode = .change }
                .accessibilityIdentifier("settings.changePINButton")
            Button("Remove PIN", role: .destructive) { parentalControlsSheetMode = .remove }
                .accessibilityIdentifier("settings.removePINButton")
        }
    }

    private var parentalControlsSection: some View {
        Section {
            pinRows
        } header: {
            Text("Parental Controls")
        } footer: {
            Text("When a PIN is set, it must be entered every time this Settings screen is opened.")
                .foregroundStyle(.secondaryText)
        }
    }

    // MARK: - Account

    private var accountSection: some View {
        Section("Account") {
            if auth.isSignedIn {
                HStack {
                    #if os(tvOS)
                    let avatarSize: CGFloat = 64
                    #else
                    let avatarSize: CGFloat = 40
                    #endif
                    AsyncImage(url: auth.accountAvatarURL) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                        case .failure, .empty:
                            Circle().fill(Color.secondary.opacity(0.3))
                                .overlay(Image(systemName: "person.fill").foregroundStyle(.secondaryText))
                        @unknown default:
                            Circle().fill(Color.secondary.opacity(0.3))
                        }
                    }
                    .frame(width: avatarSize, height: avatarSize)
                    .clipShape(Circle())
                    Text(auth.accountName ?? "Unknown")
                }
                NavigationLink {
                    guarded(ChannelSwitcherView())
                } label: {
                    LabeledContent {
                        Text(auth.activeChannel?.name ?? "").foregroundStyle(.secondaryText)
                    } label: {
                        Text("Channel")
                    }
                }
                .accessibilityIdentifier("settings.channelLink")
                Button("Sign Out", role: .destructive) { auth.signOut() }
            } else {
                Button("Sign in with Google") { showSignIn = true }
                    .accessibilityIdentifier("settings.signInButton")
                    .sheet(isPresented: $showSignIn) { SignInView() }
            }
        }
    }

    // MARK: - iOS groups (#11)

    #if os(iOS)
    private var appearanceSection: some View {
        Section("Appearance") {
            themeRow
            NavigationLink {
                guarded(AccentColorListView())
            } label: {
                LabeledContent("Accent Color") {
                    HStack(spacing: AppMetrics.Spacing.small) {
                        Circle()
                            .fill(store.settings.accentColor.color ?? AppColor.accent)
                            .frame(width: AppMetrics.swatchPreviewSize, height: AppMetrics.swatchPreviewSize)
                            .overlay(Circle().strokeBorder(AppColor.textSecondary, lineWidth: AppMetrics.borderWidth))
                            .accessibilityHidden(true)
                        Text(store.settings.accentColor.displayName)
                            .foregroundStyle(.secondaryText)
                    }
                }
            }
            .accessibilityIdentifier("settings.accentColorLink")
            NavigationLink("Layout") { guarded(LayoutSettingsView()) }
                .accessibilityIdentifier("settings.layoutLink")
        }
    }

    private var feedSection: some View {
        Section("Feed") {
            visibleSectionsLink
            HideShortsRow()
            NavigationLink("Content Filters") { guarded(ContentFiltersView()) }
                .accessibilityIdentifier("settings.contentFiltersLink")
            NavigationLink("Playback") { guarded(PlaybackSettingsView()) }
                .accessibilityIdentifier("settings.playbackLink")
        }
    }

    private var sponsorBlockRootSection: some View {
        @Bindable var store = store
        return Section("SponsorBlock") {
            Toggle("Enable SponsorBlock", isOn: $store.settings.sponsorBlockEnabled)
                .accessibilityIdentifier("settings.sponsorBlockToggle")
            // Always shown, so the summary can say "Off" (#11).
            NavigationLink {
                guarded(SponsorBlockSettingsView())
            } label: {
                LabeledContent {
                    Text(SponsorBlockSummary.text(for: store.settings)).foregroundStyle(.secondaryText)
                } label: {
                    Text("Segments")
                }
            }
            .accessibilityIdentifier("settings.sponsorBlockSegmentsLink")
        }
    }

    private var privacySection: some View {
        Section {
            watchHistoryPicker
            iCloudSyncToggle
            analyticsRows
            pinRows
        } header: {
            Text("Privacy")
        } footer: {
            Text(
                "Watch history is saved on this device. Analytics changes apply after a restart. With a PIN, Settings asks for it each time it opens."
            )
            .foregroundStyle(.secondaryText)
        }
    }

    private var dangerZoneSection: some View {
        Section("Danger Zone") {
            clearLocalHistoryRow
            resetAllRow
        }
    }
    #endif

    // MARK: - Player

    private var playerSection: some View {
        Section("Player") {
            PlayerSettingsRows()
        }
    }

    // MARK: - General

    private var watchHistoryPicker: some View {
        @Bindable var store = store
        return Picker("Watch History", selection: $store.settings.historyState) {
            Text("Enabled").tag(AppSettings.HistoryState.enabled)
            Text("Disabled").tag(AppSettings.HistoryState.disabled)
        }
    }

    @ViewBuilder
    private var clearLocalHistoryRow: some View {
        if !LocalWatchHistoryStore.shared.entries.isEmpty {
            Button("Clear Watch History on This Device", role: .destructive) {
                requestClearLocalHistory()
            }
            .accessibilityIdentifier("settings.clearLocalHistoryButton")
            .confirmationDialog(
                "Clear Watch History on This Device?",
                isPresented: $confirmClearLocalHistory,
                titleVisibility: .visible
            ) {
                Button("Clear History", role: .destructive) { LocalWatchHistoryStore.shared.clear() }
                    .accessibilityIdentifier("settings.clearLocalHistoryConfirmButton")
                Button("Cancel", role: .cancel) {}
                    .accessibilityIdentifier("settings.clearLocalHistoryCancelButton")
            } message: {
                Text(
                    "Removes the videos listed in this device's watch history. Your YouTube account history and saved playback positions are kept."
                )
            }
        }
    }

    private var iCloudSyncToggle: some View {
        @Bindable var store = store
        return Toggle("Sync to iCloud", isOn: $store.settings.iCloudSyncEnabled)
            .accessibilityIdentifier("settings.iCloudSyncToggle")
    }

    private var generalSection: some View {
        Section {
            watchHistoryPicker
            clearLocalHistoryRow
            iCloudSyncToggle
        } header: {
            Text("General")
        } footer: {
            Text(
                "Watch history is saved on this device. SmartTube also tries to report watches to your YouTube account, but YouTube may not always record them."
            )
            .foregroundStyle(.secondaryText)
        }
    }

    // MARK: - UI

    private var themeRow: some View {
        @Bindable var store = store
        return Picker("Theme", selection: $store.settings.themeName) {
            ForEach(AppSettings.ThemeName.allCases, id: \.self) { t in
                Text(t.rawValue).tag(t)
            }
        }
        .accessibilityIdentifier("settings.themeRow")
    }

    private var visibleSectionsLink: some View {
        NavigationLink("Visible Sections") {
            guarded(
                SectionsSettingsView()
                    .environment(store)
            )
        }
        .accessibilityIdentifier("settings.visibleSectionsLink")
    }

    private var uiSection: some View {
        @Bindable var store = store
        return Section("Interface") {
            themeRow
            Picker("Accent Color", selection: $store.settings.accentColor) {
                ForEach(AppSettings.AccentColorChoice.allCases, id: \.self) { choice in
                    Label {
                        Text(choice.displayName)
                    } icon: {
                        choice.swatch
                    }
                    .tag(choice)
                }
            }
            .accessibilityIdentifier("settings.accentColorPicker")
            ThumbnailLayoutRows()
            HideShortsRow()
            ContentFilterRows()
            visibleSectionsLink
        }
    }

    // MARK: - SponsorBlock

    private var sponsorBlockSection: some View {
        @Bindable var store = store
        return Section {
            Toggle("Enable SponsorBlock", isOn: $store.settings.sponsorBlockEnabled)
                .accessibilityIdentifier("settings.sponsorBlockToggle")

            if store.settings.sponsorBlockEnabled {
                SponsorBlockCategoryRows()
            }
        } header: {
            Text("SponsorBlock")
        } footer: {
            Text("Skip \u{2014} auto-skips. Show Toast \u{2014} shows a skip button. Nothing \u{2014} plays through.")
                .foregroundStyle(.secondaryText)
        }
    }

    // MARK: - DeArrow

    private var deArrowSection: some View {
        @Bindable var store = store
        return Section {
            Toggle("Enable DeArrow", isOn: $store.settings.deArrowEnabled)
        } header: {
            Text("DeArrow")
        } footer: {
            Text("Replace clickbait titles and thumbnails with community-sourced alternatives.")
                .foregroundStyle(.secondaryText)
        }
    }

    // MARK: - Experimental (macOS)

    #if os(macOS)
    private var experimentalSection: some View {
        @Bindable var store = store
        return Section {
            Toggle("IFrame Player (TOS-compliant, shows ads)", isOn: $store.settings.useTOSPlayerOnMac)
                .accessibilityIdentifier("settings.useTOSPlayerOnMacToggle")
        } header: {
            Text("Experimental")
        } footer: {
            Text(
                "Uses YouTube's official embedded player instead of the direct stream pipeline. Quality selection is unavailable. Ads will play. Useful for videos that refuse to play via the standard path."
            )
        }
    }
    #endif

    // MARK: - About

    @ViewBuilder
    private var analyticsRows: some View {
        @Bindable var store = store
        Toggle("Disable Analytics & Crash Reporting", isOn: $store.settings.disableAnalytics)
            .accessibilityIdentifier("settings.disableAnalyticsToggle")
        #if !os(iOS)
        // iOS says this in the Privacy footer (#11).
        Text("Restart the app for this to take effect.")
            .font(.caption)
            .foregroundStyle(.secondaryText)
        #endif
    }

    @ViewBuilder
    private var githubRow: some View {
        #if os(tvOS)
        Button {
            showGithubQR = true
        } label: {
            Label("View on GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
        }
        #else
        Link(destination: URL(string: "https://github.com/milika/SmartTubeIOS")!) {
            Label("View on GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
        }
        #endif
    }

    private var diagnosticRow: some View {
        Button {
            CrashlyticsLogger.sendDiagnosticReport()
            reportSent = true
        } label: {
            if reportSent {
                Label("Report Sent", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.secondaryText)
            } else {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Send Diagnostic Report")
                        #if !os(tvOS)
                        if let reason = diagnosticReportUnavailableReason {
                            // Disabled rows show why (#3).
                            Text(reason)
                                .font(.caption)
                                .foregroundStyle(.secondaryText)
                        }
                        #endif
                    }
                } icon: {
                    Image(systemName: "ladybug")
                }
            }
        }
        .disabled(reportSent || diagnosticReportUnavailableReason != nil)
        .accessibilityIdentifier("settings.sendDiagnosticReportButton")
    }

    private var resetAllRow: some View {
        Button("Reset All Settings", role: .destructive) { requestResetAll() }
            .accessibilityIdentifier("settings.resetAllButton")
            .confirmationDialog(
                "Reset All Settings?",
                isPresented: $confirmResetAll,
                titleVisibility: .visible
            ) {
                Button("Reset Settings", role: .destructive) { store.reset() }
                    .accessibilityIdentifier("settings.resetAllConfirmButton")
                Button("Cancel", role: .cancel) {}
                    .accessibilityIdentifier("settings.resetAllCancelButton")
            } message: {
                Text(
                    "Restores every setting to its default, including watch-history recording and analytics and crash reporting. Your parental-controls PIN, sign-in, watch history and subscriptions are kept."
                )
            }
    }

    private var aboutSection: some View {
        Section {
            LabeledContent {
                Text(appVersion).foregroundStyle(.secondaryText)
            } label: {
                Text("Version")
            }
            #if !os(iOS)
            analyticsRows
            #endif
            githubRow
            diagnosticRow
            #if !os(iOS)
            resetAllRow
            #endif
        } header: {
            Text("About")
        }
    }

    // MARK: - Helpers

    /// #3: iOS confirms destructive actions; tvOS and macOS keep their one-tap behaviour (the epic is iOS-only).
    private func requestClearLocalHistory() {
        #if os(iOS)
        confirmClearLocalHistory = true
        #else
        LocalWatchHistoryStore.shared.clear()
        #endif
    }

    private func requestResetAll() {
        #if os(iOS)
        confirmResetAll = true
        #else
        store.reset()
        #endif
    }

    /// Why "Send Diagnostic Report" is disabled, or `nil` when a report can be sent.
    /// Crashlytics is configured once at launch, so turning analytics back on needs a restart.
    private var diagnosticReportUnavailableReason: String? {
        if store.settings.disableAnalytics {
            return String(localized: "Unavailable while analytics and crash reporting are disabled.", bundle: .module)
        }
        if !CrashlyticsLogger.isEnabled {
            return String(
                localized: "Crash reporting is not active in this session. Restart SmartTube.", bundle: .module)
        }
        return nil
    }

    private var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(v) (\(b))"
    }
}

// MARK: - GitHubQRView (tvOS)

#if os(tvOS)
private struct GitHubQRView: View {
    @Environment(\.dismiss) private var dismiss

    private let githubURL = "https://github.com/milika/SmartTubeIOS"

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.opacity(0.85).ignoresSafeArea()

            VStack(spacing: 32) {
                VStack(spacing: 12) {
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: 56))
                        .foregroundStyle(.white)

                    Text("SmartTube on GitHub")
                        .font(.largeTitle).fontWeight(.bold)

                    Text("Scan the QR code with your phone to view the project on GitHub.")
                        .font(.title3)
                        .foregroundStyle(.secondaryText)
                        .multilineTextAlignment(.center)
                }

                QRCodeView(content: githubURL)
                    .frame(width: 280, height: 280)
                    .padding(16)
                    .background(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 20))

                Text(githubURL)
                    .font(.title3)
                    .foregroundStyle(.secondaryText)
            }
            .padding(60)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Button {
                dismiss()
            } label: {
                Label("Close", systemImage: "xmark")
                    .font(.headline)
            }
            .padding(40)
        }
    }
}
#endif

// MARK: - SectionsSettingsView

/// Lets the user configure which sections appear in the sidebar / tab bar.
/// Mirrors Android's `MainUIData` section ordering/enabling UI.
///
/// iOS (#11): lists exactly the chips Home shows (`SectionVisibility`), locks `Recommended` for guests, reorders
/// with Edit/Done, and uses 44 pt hide/show buttons. tvOS and native macOS keep the original list.
struct SectionsSettingsView: View {
    @Environment(SettingsStore.self) private var store
    #if os(iOS)
    @Environment(AuthService.self) private var auth
    @State private var editMode: EditMode = .inactive
    #endif

    private let allSections = BrowseSection.allSections

    /// #156: visible sections in the user's own order (drag-to-reorder below), each
    /// resolved back to its `BrowseSection` for a title/icon.
    private var visibleSections: [BrowseSection] {
        store.settings.enabledSections.compactMap { type in allSections.first { $0.type == type } }
    }

    private var hiddenSections: [BrowseSection] {
        allSections.filter { !store.settings.enabledSections.contains($0.type) }
    }

    var body: some View {
        #if os(iOS)
        editor
        #else
        legacyList
        #endif
    }

    #if os(iOS)
    private var rows: SectionVisibility.Rows {
        SectionVisibility.rows(for: store.settings, isSignedIn: auth.isSignedIn)
    }

    private var editor: some View {
        List {
            Section {
                ForEach(rows.visible, id: \.self) { type in
                    visibleRow(type)
                        .moveDisabled(SectionVisibility.isLocked(type, isSignedIn: auth.isSignedIn))
                }
                .onMove { offsets, destination in
                    // A locked row (a guest's Recommended) has no handle; everything else saves the new order.
                    SectionVisibility.move(
                        fromOffsets: offsets, toOffset: destination, in: &store.settings, isSignedIn: auth.isSignedIn)
                }
            } header: {
                Text("On Home")
            } footer: {
                Text(
                    auth.isSignedIn
                        ? "Tap Edit to reorder. A hidden section has no chip on Home; Subscriptions, History and Playlists stay in Library."
                        : "Tap Edit to reorder. Recommended is always shown while signed out. A hidden section has no chip on Home; Subscriptions, History and Playlists stay in Library."
                )
                .foregroundStyle(.secondaryText)
            }

            if !rows.hidden.isEmpty {
                Section("Hidden") {
                    ForEach(rows.hidden, id: \.self) { type in
                        hiddenRow(type)
                    }
                }
            }
        }
        .environment(\.editMode, $editMode)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(editMode.isEditing ? "Done" : "Edit") {
                    withAnimation { editMode = editMode.isEditing ? .inactive : .active }
                }
                .fontWeight(editMode.isEditing ? .semibold : .regular)
                .accessibilityIdentifier("sections.editButton")
            }
        }
        .navigationTitle("Visible Sections")
        .toolbar(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func visibleRow(_ type: BrowseSection.SectionType) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(BrowseSection(type: type).title)
                if SectionVisibility.isLocked(type, isSignedIn: auth.isSignedIn) {
                    Text("Always shown while signed out")
                        .font(.caption)
                        .foregroundStyle(AppColor.textSecondary)
                } else if type == .shorts && store.settings.hideShorts {
                    Text("Hidden while Hide Shorts is on")
                        .font(.caption)
                        .foregroundStyle(AppColor.textSecondary)
                }
            }
            Spacer()
            if SectionVisibility.isLocked(type, isSignedIn: auth.isSignedIn) {
                Image(systemName: AppSymbol.sectionLocked)
                    .foregroundStyle(AppColor.textSecondary)
                    .frame(width: AppMetrics.minTouchTarget, height: AppMetrics.minTouchTarget)
                    .accessibilityHidden(true)
            } else if !editMode.isEditing {
                Button {
                    SectionVisibility.hide(type, in: &store.settings, isSignedIn: auth.isSignedIn)
                } label: {
                    Image(systemName: AppSymbol.sectionHide)
                        .font(.title3)
                        .foregroundStyle(AppColor.destructive)
                        .frame(width: AppMetrics.minTouchTarget, height: AppMetrics.minTouchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!SectionVisibility.canHide(type, in: store.settings, isSignedIn: auth.isSignedIn))
                // The last section's button reads as unavailable.
                .opacity(SectionVisibility.canHide(type, in: store.settings, isSignedIn: auth.isSignedIn) ? 1 : 0.35)
                .accessibilityLabel(Text("Hide \(BrowseSection(type: type).title)"))
                .accessibilityIdentifier("sections.hide.\(type.rawValue)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sections.visible.\(type.rawValue)")
    }

    private func hiddenRow(_ type: BrowseSection.SectionType) -> some View {
        Button {
            SectionVisibility.show(type, in: &store.settings, isSignedIn: auth.isSignedIn)
        } label: {
            HStack {
                Text(BrowseSection(type: type).title).foregroundStyle(AppColor.textPrimary)
                Spacer()
                Image(systemName: AppSymbol.sectionShow)
                    .font(.title3)
                    .foregroundStyle(AppColor.accent)
                    .frame(width: AppMetrics.minTouchTarget, height: AppMetrics.minTouchTarget)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Show \(BrowseSection(type: type).title)"))
        .accessibilityIdentifier("sections.show.\(type.rawValue)")
    }
    #endif

    private var legacyList: some View {
        @Bindable var store = store
        return List {
            Section {
                ForEach(visibleSections) { section in
                    HStack {
                        Text(section.title)
                        Spacer()
                        Button {
                            // Don't allow disabling the last section.
                            guard store.settings.enabledSections.count > 1 else { return }
                            store.settings.enabledSections.removeAll { $0 == section.type }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.plain)
                        .disabled(store.settings.enabledSections.count <= 1)
                    }
                }
                .onMove { offsets, destination in
                    store.settings.enabledSections.move(fromOffsets: offsets, toOffset: destination)
                }
            } header: {
                Text("Visible — drag to reorder")
            }

            if !hiddenSections.isEmpty {
                Section("Hidden") {
                    ForEach(hiddenSections) { section in
                        Button {
                            // Append to the end of the user's current order, rather than
                            // recomputing from canonical order, so re-enabling a section
                            // doesn't discard any reordering already done above.
                            store.settings.enabledSections.append(section.type)
                        } label: {
                            HStack {
                                Text(section.title).foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "plus.circle.fill").foregroundStyle(.green)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .navigationTitle("Visible Sections")
        #if os(iOS)
        .toolbar(.visible, for: .navigationBar)
        #endif
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

// MARK: - SponsorBlockExcludedChannelsView

/// Lists channels excluded from SponsorBlock processing.
/// Channels can be added from ChannelView and removed here via swipe-to-delete.
struct SponsorBlockExcludedChannelsView: View {
    @Environment(SettingsStore.self) private var store

    var body: some View {
        @Bindable var store = store
        let sortedChannels = store.settings.sponsorBlockExcludedChannels
            .sorted { $0.value.localizedCompare($1.value) == .orderedAscending }
        return Group {
            #if os(iOS)
            if sortedChannels.isEmpty {
                // Outside the List and without Edit: there is nothing to edit (#9).
                AppEmptyStateView(
                    symbol: AppSymbol.excludedChannel,
                    title: "No Excluded Channels",
                    message: "Open a channel and tap \u{201C}Exclude from SponsorBlock\u{201D} to add it here.",
                    primary: AppEmptyStateAction("Find channels", identifier: "excludedChannels.findChannels") {
                        NotificationCenter.default.post(name: .findChannels, object: nil)
                    }
                )
                .accessibilityIdentifier("excludedChannels.empty")
            } else {
                excludedList(sortedChannels)
            }
            #else
            excludedList(sortedChannels)
            #endif
        }
        .navigationTitle("Excluded Channels")
        #if os(iOS)
        .toolbar(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !sortedChannels.isEmpty {
                EditButton()
            }
        }
        #endif
    }

    /// The channels, swipe or Edit to remove. On tvOS and native macOS the empty case stays inside the List.
    private func excludedList(_ sortedChannels: [(key: String, value: String)]) -> some View {
        List {
            if sortedChannels.isEmpty {
                ContentUnavailableView(
                    "No Excluded Channels",
                    systemImage: AppSymbol.excludedChannel,
                    description: Text(
                        "Open a channel and tap \u{201C}Exclude from SponsorBlock\u{201D} to add it here.")
                )
            } else {
                ForEach(sortedChannels, id: \.key) { _, title in
                    Text(title)
                }
                .onDelete { indices in
                    let ids = indices.map { sortedChannels[$0].key }
                    ids.forEach { store.settings.sponsorBlockExcludedChannels.removeValue(forKey: $0) }
                }
            }
        }
    }
}
