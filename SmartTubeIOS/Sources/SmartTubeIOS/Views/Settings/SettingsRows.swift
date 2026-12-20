import SmartTubeIOSCore
import SwiftUI

// MARK: - Settings row groups (#11)
//
// Each group is a View whose body is several Form rows, so the same rows serve the iOS root's sub-pages and the
// flat tvOS / native-macOS form (which keeps its layout and labels).

// MARK: Player

struct PlayerSettingsRows: View {
    @Environment(SettingsStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Picker("Playback Speed", selection: $store.settings.playbackSpeed) {
            ForEach(AppSettings.availableSpeeds, id: \.self) { s in
                Text(s == 1.0 ? "Normal" : "\(s, specifier: "%.2g")×").tag(s)
            }
        }

        #if !os(iOS)
        Picker("Default Quality", selection: $store.settings.preferredQuality) {
            ForEach(AppSettings.VideoQuality.allCases, id: \.self) { q in
                Text(q.rawValue.capitalized).tag(q)
            }
        }
        .accessibilityIdentifier("settings.preferredQualityPicker")

        Picker("Preferred Audio Language", selection: $store.settings.preferredAudioLanguage) {
            Text("System Default").tag(nil as String?)
            Divider()
            Text("English").tag("en" as String?)
            Text("Spanish").tag("es" as String?)
            Text("French").tag("fr" as String?)
            Text("German").tag("de" as String?)
            Text("Japanese").tag("ja" as String?)
            Text("Korean").tag("ko" as String?)
            Text("Portuguese (Brazil)").tag("pt-BR" as String?)
            Text("Chinese (Simplified)").tag("zh-Hans" as String?)
            Divider()
            Text("Original Track Only").tag("original" as String?)
        }
        .accessibilityIdentifier("settings.preferredAudioLanguageRow")
        #endif

        #if os(tvOS)
        Picker("Seek Back", selection: $store.settings.seekBackSeconds) {
            ForEach(AppSettings.availableSeekOptions, id: \.self) { s in
                Text("\(s) s").tag(s)
            }
        }
        .accessibilityIdentifier("settings.seekBackRow")
        Picker("Seek Forward", selection: $store.settings.seekForwardSeconds) {
            ForEach(AppSettings.availableSeekOptions, id: \.self) { s in
                Text("\(s) s").tag(s)
            }
        }
        .accessibilityIdentifier("settings.seekForwardRow")
        #elseif os(macOS)
        Stepper(
            "Seek Back: \(store.settings.seekBackSeconds) s",
            value: $store.settings.seekBackSeconds,
            in: 5...60,
            step: 5
        )
        .accessibilityIdentifier("settings.seekBackRow")
        Stepper(
            "Seek Forward: \(store.settings.seekForwardSeconds) s",
            value: $store.settings.seekForwardSeconds,
            in: 5...60,
            step: 5
        )
        .accessibilityIdentifier("settings.seekForwardRow")
        #endif

        #if !os(iOS)
        Picker("Hide Controls After", selection: $store.settings.controlsHideTimeout) {
            Text("2s").tag(2)
            Text("3s").tag(3)
            Text("4s").tag(4)
            Text("5s").tag(5)
            Text("8s").tag(8)
            Text("10s").tag(10)
        }

        Picker("Video Fit", selection: $store.settings.videoGravityMode) {
            Text("Fit (letterbox)").tag(AppSettings.VideoGravityMode.fit)
            Text("Fill (crop)").tag(AppSettings.VideoGravityMode.fill)
        }
        #endif

        Toggle("Loop Video", isOn: $store.settings.loopEnabled)
        Toggle("Shuffle", isOn: $store.settings.shuffleEnabled)

        Toggle("Autoplay next video", isOn: $store.settings.autoplayEnabled)
        Toggle("Background Playback", isOn: $store.settings.backgroundPlaybackEnabled)
        #if !os(iOS)
        Toggle("Prefer H.264 Codec", isOn: $store.settings.preferH264)
            .accessibilityIdentifier("settings.preferH264Toggle")
        #endif
    }
}

// MARK: Thumbnails and columns

struct ThumbnailLayoutRows: View {
    @Environment(SettingsStore.self) private var store

    private enum ThumbnailStyle: Hashable {
        case standard, highResolution, compact
    }

    /// UI-only view over the two independent `compactThumbnails` / `highResThumbnails` flags.
    private var thumbnailStyle: Binding<ThumbnailStyle> {
        Binding(
            get: {
                if store.settings.compactThumbnails { return .compact }
                return store.settings.highResThumbnails ? .highResolution : .standard
            },
            set: { style in
                store.settings.compactThumbnails = style == .compact
                store.settings.highResThumbnails = style == .highResolution
            }
        )
    }

    var body: some View {
        @Bindable var store = store
        Picker("Thumbnails", selection: thumbnailStyle) {
            Text("Standard").tag(ThumbnailStyle.standard)
            Text("High Resolution").tag(ThumbnailStyle.highResolution)
            Text("Compact").tag(ThumbnailStyle.compact)
        }
        .accessibilityIdentifier("settings.thumbnailStylePicker")
        #if !os(tvOS)
        Picker(
            "Columns (Portrait)",
            selection: Binding(
                get: { store.settings.gridColumnsPortrait(phone: isPhoneIdiom) },
                set: { store.settings.gridColumnsPortrait = $0 }
            )
        ) {
            ForEach(AppSettings.availableGridColumnCounts, id: \.self) { Text("\($0)").tag($0) }
        }
        .disabled(store.settings.compactThumbnails)
        .accessibilityIdentifier("settings.gridColumnsPortraitPicker")
        Picker("Columns (Landscape)", selection: $store.settings.gridColumnsLandscape) {
            ForEach(AppSettings.availableGridColumnCounts, id: \.self) { Text("\($0)").tag($0) }
        }
        .disabled(store.settings.compactThumbnails)
        .accessibilityIdentifier("settings.gridColumnsLandscapePicker")
        if store.settings.compactThumbnails {
            // Disabled rows show why (#3).
            Text("Column counts don't apply to Compact thumbnails.")
                .font(.caption)
                .foregroundStyle(.secondaryText)
        }
        #endif
    }
}

// MARK: Content filters

struct HideShortsRow: View {
    @Environment(SettingsStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Toggle("Hide Shorts", isOn: $store.settings.hideShorts)
            .accessibilityIdentifier("settings.hideShortsToggle")
    }
}

struct ContentFilterRows: View {
    @Environment(SettingsStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Toggle("Hide Live Shorts", isOn: $store.settings.hideLiveShorts)
            .accessibilityIdentifier("settings.hideLiveShortsToggle")
        Toggle("Hide Video Premieres", isOn: $store.settings.hideVideoPremieres)
            .accessibilityIdentifier("settings.hideVideoPremieresToggle")
        Toggle("Per-Device Recommendations", isOn: $store.settings.perDeviceRecommendationsEnabled)
            .accessibilityIdentifier("settings.perDeviceRecommendationsToggle")
        Toggle("Hide Watched Videos", isOn: $store.settings.hideWatchedVideos)
            .accessibilityIdentifier("settings.hideWatchedVideosToggle")
        Toggle("Hide Most Relevant section", isOn: $store.settings.hideMostRelevantSection)
            .accessibilityIdentifier("settings.hideMostRelevantSectionToggle")
        if store.settings.hideWatchedVideos {
            #if os(tvOS)
            // tvOS has no Stepper.
            Picker("Watched threshold", selection: $store.settings.hideWatchedThreshold) {
                ForEach(Array(stride(from: 50, through: 100, by: 5)), id: \.self) { percent in
                    Text("\(percent)%").tag(Double(percent) / 100)
                }
            }
            .accessibilityIdentifier("settings.hideWatchedThresholdStepper")
            #else
            Stepper(
                "Watched threshold: \(Int(store.settings.hideWatchedThreshold * 100))%",
                value: $store.settings.hideWatchedThreshold, in: 0.5...1.0, step: 0.05
            )
            .accessibilityIdentifier("settings.hideWatchedThresholdStepper")
            #endif
        }
    }
}

// MARK: SponsorBlock

/// The SponsorBlock categories, minimum length and excluded channels. iOS names the actions `Skip`,
/// `Show skip button` and `Play through` (#11); tvOS and native macOS keep `Skip` / `Show Toast` / `Nothing`.
struct SponsorBlockCategoryRows: View {
    @Environment(SettingsStore.self) private var store
    /// Set by `SettingsPINGate` on iOS, so the nested Excluded Channels page locks with the visit too.
    @Environment(SettingsLock.self) private var lock: SettingsLock?

    var body: some View {
        @Bindable var store = store
        ForEach(SponsorSegment.Category.allCases, id: \.self) { cat in
            HStack {
                dot(cat)
                Picker(
                    cat.displayName,
                    selection: Binding(
                        get: { store.settings.sponsorBlockActions[cat] ?? .nothing },
                        set: { store.settings.sponsorBlockActions[cat] = $0 }
                    )
                ) {
                    ForEach(AppSettings.SponsorBlockAction.allCases, id: \.self) { action in
                        action.settingsLabel.tag(action)
                    }
                }
                .accessibilityIdentifier("settings.sponsorBlock.\(cat.rawValue)")
            }
        }

        // Minimum segment duration
        Picker("Min. Segment Length", selection: $store.settings.sponsorBlockMinSegmentDuration) {
            Text("Off").tag(0.0)
            Text("1s").tag(1.0)
            Text("2s").tag(2.0)
            Text("5s").tag(5.0)
            Text("10s").tag(10.0)
        }

        // Excluded channels
        NavigationLink("Excluded Channels (\(store.settings.sponsorBlockExcludedChannels.count))") {
            SettingsPINGate(lock: lock) { SponsorBlockExcludedChannelsView() }
        }
        .accessibilityIdentifier("settings.sponsorBlockExcludedChannels")
    }

    /// iOS: the dot token with a `textSecondary` ring, so yellow and cyan read on white rows too (#11).
    @ViewBuilder
    private func dot(_ category: SponsorSegment.Category) -> some View {
        #if os(iOS)
        Circle()
            .fill(category.dotColor)
            .frame(width: AppMetrics.categoryDotSize, height: AppMetrics.categoryDotSize)
            .overlay(Circle().strokeBorder(AppColor.textSecondary, lineWidth: AppMetrics.borderWidth))
            .accessibilityHidden(true)
        #else
        Circle()
            .fill(category.color)
            .frame(width: 10, height: 10)
        #endif
    }
}

extension AppSettings.SponsorBlockAction {
    var settingsLabel: Text {
        #if os(iOS)
        switch self {
        case .skip: Text("Skip", bundle: .module)
        case .showToast: Text("Show skip button", bundle: .module)
        case .nothing: Text("Play through", bundle: .module)
        }
        #else
        // Unchanged labels and lookup on tvOS and native macOS.
        switch self {
        case .skip: Text("Skip")
        case .showToast: Text("Show Toast")
        case .nothing: Text("Nothing")
        }
        #endif
    }
}

/// The SponsorBlock row's value on the iOS Settings root (#11).
enum SponsorBlockSummary {
    static func text(for settings: AppSettings) -> String {
        guard settings.sponsorBlockEnabled else { return String(localized: "Off", bundle: .module) }
        let actions = SponsorSegment.Category.allCases.map { settings.sponsorAction(for: $0) }
        let skipped = actions.filter { $0 == .skip }.count
        let withButton = actions.filter { $0 == .showToast }.count
        var parts: [String] = []
        if skipped > 0 { parts.append(String(localized: "\(skipped) skipped", bundle: .module)) }
        if withButton > 0 { parts.append(String(localized: "\(withButton) with a skip button", bundle: .module)) }
        return parts.isEmpty
            ? String(localized: "All segments play through", bundle: .module)
            : parts.joined(separator: ", ")
    }
}

#if os(iOS)

// MARK: - iOS sub-pages (#11)

/// Accent Color as a pushed list: a colour dot, the name and a checkmark.
struct AccentColorListView: View {
    @Environment(SettingsStore.self) private var store

    var body: some View {
        List {
            ForEach(AppSettings.AccentColorChoice.allCases, id: \.self) { choice in
                Button {
                    store.settings.accentColor = choice
                } label: {
                    HStack(spacing: AppMetrics.Spacing.medium) {
                        Circle()
                            .fill(choice.color ?? AppColor.accent)
                            .frame(width: AppMetrics.swatchSize, height: AppMetrics.swatchSize)
                            .overlay(Circle().strokeBorder(AppColor.textSecondary, lineWidth: AppMetrics.borderWidth))
                            .accessibilityHidden(true)
                        Text(choice.displayName)
                            .foregroundStyle(AppColor.textPrimary)
                        Spacer()
                        if store.settings.accentColor == choice {
                            Image(systemName: AppSymbol.checkmark)
                                .fontWeight(.semibold)
                                .foregroundStyle(AppColor.accent)
                                .accessibilityHidden(true)
                        }
                    }
                    .frame(minHeight: AppMetrics.minTouchTarget)
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(store.settings.accentColor == choice ? .isSelected : [])
                .accessibilityIdentifier("settings.accent.\(choice.rawValue)")
            }
        }
        .navigationTitle("Accent Color")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct LayoutSettingsView: View {
    @Environment(SettingsStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                ThumbnailLayoutRows()
            }
            if #available(iOS 26.0, *) {
                Section {
                    Toggle("Disable Liquid Glass", isOn: $store.settings.disableLiquidGlass)
                        .accessibilityIdentifier("settings.disableLiquidGlassToggle")
                }
            }
        }
        .navigationTitle("Layout")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ContentFiltersView: View {
    @Environment(SettingsStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                ContentFilterRows()
            }
            Section {
                Toggle("DeArrow", isOn: $store.settings.deArrowEnabled)
                    .accessibilityIdentifier("settings.deArrowToggle")
            } footer: {
                Text("Replaces clickbait titles and thumbnails with community-sourced ones.")
                    .foregroundStyle(.secondaryText)
            }
        }
        .navigationTitle("Content Filters")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PlaybackSettingsView: View {
    var body: some View {
        Form {
            Section {
                PlayerSettingsRows()
            }
        }
        .navigationTitle("Playback")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct SponsorBlockSettingsView: View {
    var body: some View {
        Form {
            Section {
                SponsorBlockCategoryRows()
            } footer: {
                Text(
                    "Skip: jumps past the segment. Show skip button: you choose. Play through: no action."
                )
                .foregroundStyle(.secondaryText)
            }
        }
        .navigationTitle("SponsorBlock")
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif
