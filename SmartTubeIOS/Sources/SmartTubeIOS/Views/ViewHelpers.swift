import SmartTubeIOSCore
import SwiftUI

// MARK: - ShortsPresentation
//
// Shared Identifiable wrapper used by BrowseView and ChannelView to present
// ShortsPlayerView via .fullScreenCover(item:).

struct ShortsPresentation: Identifiable {
    let id = UUID()
    let videos: [Video]
    let startIndex: Int
}

// MARK: - ChannelDestination
//
// Identifiable wrapper used to drive navigationDestination(item:) for channel navigation
// triggered by the .openChannel NotificationCenter event.

struct ChannelDestination: Identifiable, Hashable {
    let channelId: String
    var id: String { channelId }
}

// MARK: - Shared layout constants

/// tvOS: fixed 4 columns (flexible) — predictable across all TV sizes.
#if os(tvOS)
let videoGridColumns = [
    GridItem(.flexible(), spacing: 40),
    GridItem(.flexible(), spacing: 40),
    GridItem(.flexible(), spacing: 40),
    GridItem(.flexible(), spacing: 40),
]
let videoGridRowSpacing: CGFloat = 40
#else
let videoGridRowSpacing: CGFloat = 12

/// Fixed (not adaptive) columns avoid the rotation hit-test mismatch of issue #82.
/// Pass `dynamicTypeSize.isAccessibilitySize` so iOS grids drop to one column at accessibility text sizes (#14).
@MainActor
func videoGridColumns(_ settings: AppSettings, landscape: Bool, isAccessibilitySize: Bool) -> [GridItem] {
    let configured = landscape ? settings.gridColumnsLandscape : settings.gridColumnsPortrait(phone: isPhoneIdiom)
    let count = videoGridColumnCount(configured: configured, isAccessibilitySize: isAccessibilitySize)
    return Array(repeating: GridItem(.flexible(), spacing: videoGridRowSpacing), count: count)
}

/// `true` on iPhone; picks the unset portrait column default (#4).
@MainActor
var isPhoneIdiom: Bool {
    #if os(iOS)
    UIDevice.current.userInterfaceIdiom == .phone
    #else
    false
    #endif
}
#endif

/// The grid's column count: one column at accessibility text sizes on iOS (#14), so titles and metadata get the
/// full width; otherwise the configured count. tvOS and native macOS keep the configured count.
func videoGridColumnCount(configured: Int, isAccessibilitySize: Bool) -> Int {
    #if os(iOS)
    isAccessibilitySize ? 1 : configured
    #else
    configured
    #endif
}

// MARK: - Card selection (#4)

/// The card's own `onSelect` for rows wrapped in `cardRowTap`: iOS cards own their play button; tvOS and
/// macOS get `nil` and keep the caller's tap gesture exactly as before.
func iosCardSelect(_ action: @escaping () -> Void) -> (() -> Void)? {
    #if os(iOS)
    action
    #else
    nil
    #endif
}

extension View {
    /// Tap handler for a padded card row. On iOS it makes the row insets open the video too (the card's
    /// buttons still take their own taps); on tvOS and macOS it is the original caller tap gesture.
    func cardRowTap(_ action: @escaping () -> Void) -> some View {
        #if os(iOS)
        contentShape(Rectangle()).onTapGesture(perform: action)
        #else
        onTapGesture(perform: action)
        #endif
    }
}

// MARK: - Layout orientation

private struct IsLandscapeLayoutKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// `true` when the root window is wider than tall; set by `RootView`.
    var isLandscapeLayout: Bool {
        get { self[IsLandscapeLayoutKey.self] }
        set { self[IsLandscapeLayoutKey.self] = newValue }
    }

    /// `true` inside multi-column video grids: cards sit on `surfaceElevated` with a border (#4).
    @Entry var videoCardElevated = false

    /// Whether this view's tab is the selected one (iOS tab bar). Settings re-locks its PIN when its tab is left,
    /// not when it pushes a sub-page (#11).
    @Entry var isSelectedTab = true
}

// MARK: - Accent color

extension AppSettings.AccentColorChoice {
    /// `.system` is the design-system accent (`AppColor.accent`) on iOS so `Default` and `Blue` differ.
    /// tvOS and macOS keep the system default (`nil`): the UI polish epic (#15) is iOS-only.
    public var color: Color? {
        switch self {
        case .system:
            #if os(iOS)
            return AppColor.accent
            #else
            return nil
            #endif
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .mint: return .mint
        case .teal: return .teal
        case .blue: return .blue
        case .indigo: return .indigo
        case .purple: return .purple
        case .pink: return .pink
        }
    }

    var displayName: String {
        switch self {
        case .system: return String(localized: "Default", bundle: .module)
        case .red: return String(localized: "Red", bundle: .module)
        case .orange: return String(localized: "Orange", bundle: .module)
        case .yellow: return String(localized: "Yellow", bundle: .module)
        case .green: return String(localized: "Green", bundle: .module)
        case .mint: return String(localized: "Mint", bundle: .module)
        case .teal: return String(localized: "Teal", bundle: .module)
        case .blue: return String(localized: "Blue", bundle: .module)
        case .indigo: return String(localized: "Indigo", bundle: .module)
        case .purple: return String(localized: "Purple", bundle: .module)
        case .pink: return String(localized: "Pink", bundle: .module)
        }
    }

    /// Pre-tinted, because Picker menus re-tint template images with the current accent.
    var swatch: Image {
        #if canImport(UIKit)
        let tint = color.map { UIColor($0) } ?? UIColor(named: "AccentColor") ?? .systemBlue
        let base = UIImage(systemName: AppSymbol.colorSwatch) ?? UIImage()
        return Image(uiImage: base.withTintColor(tint, renderingMode: .alwaysOriginal))
        #else
        let tint = color.map { NSColor($0) } ?? NSColor(named: "AccentColor") ?? .systemBlue
        let base = NSImage(systemSymbolName: AppSymbol.colorSwatch, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [tint]))
        return Image(nsImage: base ?? NSImage())
        #endif
    }
}

// MARK: - DownloadAlertItem

/// Shared alert payload used by views that trigger video downloads.
struct DownloadAlertItem: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

// MARK: - AppSymbol
//
// Single source of truth for SF Symbol names used across the app.
// Use these constants instead of raw strings in Image(systemName:) and Label(..., systemImage:).

enum AppSymbol {
    // MARK: - Navigation tabs
    static let home = "house.fill"
    static let search = "magnifyingglass"
    static let library = "square.stack.fill"
    static let channel = "person.crop.circle.fill"
    static let settings = "gearshape.fill"

    // MARK: - Navigation / chevrons
    static let chevronLeft = "chevron.left"
    static let chevronUp = "chevron.up"
    static let chevronDown = "chevron.down"
    static let chevronUpDown = "chevron.up.chevron.down"

    // MARK: - Player controls (variant D, #13)
    static let play = playFill
    static let pause = "pause.fill"
    static let captions = "captions.bubble"
    static let captionsOn = "captions.bubble.fill"
    /// Closed lock: enables the player touch lock.
    static let touchLock = sectionLocked
    /// Open lock: the centred unlock while the player is locked.
    static let touchUnlock = "lock.open.fill"
    static let returnToList = chevronDown
    static let replay = "arrow.counterclockwise"
    static let pipEnter = "pip.enter"
    static let pipExit = "pip.exit"
    /// Audio-only is on: the button switches back to video.
    static let videoMode = "video"
    static let speed = "speedometer"
    static let quality = "film.stack"
    static let audioTrack = "waveform"
    static let sleepTimer = "moon.zzz"
    /// Jump to the segment's end. Not `forward.end.fill`, which means Next video.
    static let skipSegment = "chevron.forward.to.line"
    /// The native player keeps its earlier skip glyph.
    static let skipSegmentNative = "forward.fill"
    static let undoSkip = "arrow.uturn.backward"
    static let reportSegment = "flag"
    static let thumbsUpFilled = "hand.thumbsup.fill"
    static let thumbsDownFilled = "hand.thumbsdown.fill"
    static let comments = "bubble.left.and.bubble.right"
    static let chapters = "list.bullet.rectangle"
    static let loop = "repeat"

    /// SF Symbols ships numbered seek glyphs only for these intervals.
    private static let numberedSeekIntervals: Set<Int> = [5, 10, 15, 30, 45, 60, 75, 90]

    /// `gobackward.N` for a supported interval, otherwise the unnumbered glyph; labels carry the exact value.
    static func seekBack(_ seconds: Int) -> String {
        numberedSeekIntervals.contains(seconds) ? "gobackward.\(seconds)" : "gobackward"
    }

    static func seekForward(_ seconds: Int) -> String {
        numberedSeekIntervals.contains(seconds) ? "goforward.\(seconds)" : "goforward"
    }

    // MARK: - Playback controls
    static let previousTrack = "backward.end.fill"
    static let nextTrack = "forward.end.fill"
    static let previousChapter = "backward.end.alt.fill"
    static let nextChapter = "forward.end.alt.fill"
    static let thumbsUp = "hand.thumbsup"
    static let thumbsDown = "hand.thumbsdown"

    // MARK: - Actions
    static let checkmark = "checkmark"
    static let xmark = "xmark"
    static let xmarkCircle = "xmark.circle.fill"
    /// Search filters button (#7).
    static let filter = "line.3.horizontal.decrease"
    /// Fills the search field with a suggestion without searching.
    static let fillSuggestion = "arrow.up.left"
    static let share = "square.and.arrow.up"
    /// Play glyph on loaded video covers (#4) and thumbnail placeholders (#5).
    static let playFill = "play.fill"
    /// Horizontal `···` overflow for video cards and list rows (design style §5: vertical `⋮` is page-level only).
    static let more = "ellipsis"
    static let copyDoc = "doc.on.doc"
    static let download = "arrow.down.to.line"
    static let watchLater = "clock.badge"
    static let audioOnly = "waveform.circle"

    // MARK: - Video actions (#8)
    static let copyToPlaylist = "rectangle.stack.badge.plus"
    static let moveToPlaylist = "arrow.right.circle"
    static let addToQueue = "text.badge.plus"
    static let playNext = "text.insert"
    static let playIncognito = "eyeglasses"
    static let notInterested = "hand.raised"
    static let dontRecommendChannel = "person.slash"

    // MARK: - Status / info
    static let warning = "exclamationmark.triangle.fill"
    static let clock = "clock"
    static let questionCircle = "questionmark.circle"
    static let qrcode = "qrcode"
    static let colorSwatch = "circle.fill"

    // MARK: - People / account
    static let personCircle = "person.crop.circle"
    static let personRectangle = "person.crop.rectangle"
    static let personCircleQuestion = "person.crop.circle.badge.questionmark"
    static let personCircleWarning = "person.crop.circle.badge.exclamationmark"
    static let personBadgePlus = "person.badge.plus"
    static let pinDelete = "delete.left"
    // Visible Sections editor (#11)
    static let sectionLocked = "lock.fill"
    static let sectionHide = "minus.circle.fill"
    static let sectionShow = "plus.circle.fill"
    static let excludedChannel = "person.crop.circle.badge.minus"

    // MARK: - Content
    static let historyOff = "clock.badge.xmark"
    static let currentQueue = "list.number"
    static let rssFeed = "dot.radiowaves.left.and.right"
    static let manageFeeds = "list.bullet.indent"
    static let disclosure = "chevron.right"
    static let plus = "plus"
    static let stackLayers = "square.stack"
    static let tvMediabox = "tv.and.mediabox"
    static let tvPlay = "play.tv"
}
