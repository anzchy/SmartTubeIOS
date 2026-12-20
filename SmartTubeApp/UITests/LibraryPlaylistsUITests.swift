// LibraryPlaylistsUITests.swift
// All tests merged into LibraryUITests.swift (Group 5).
// See LibraryUITests for testLibraryTabOpens, testLibraryPlaylistsSegmentIsReachable,
// testPlaylistsScreenShowsContentOrSignInPrompt, testNoErrorAlertOnPlaylistsLoad,
// testLibraryPlaylistsNavigationDoesNotCrash, testPlaylistsFeedPopulates,
// testTappingPlaylistOpensPlaylistView, testPlaylistViewShowsVideoCardsOrEmpty,
// testTappingVideoInPlaylistOpensPlayer, testPlaylistsScrollRestorationAfterPlayback,
// testPlaylistLoadsMoreVideosOnScroll.
//
// This file also hosts the triage rule table of `AccessibilityAuditUITests` (#14), whose tests live in
// LibraryHistoryUITests.swift. UI-test files are explicit project file references, so these types share two
// existing files instead of adding new ones.

import XCTest

#if os(iOS)

/// One accessibility-audit issue with everything a triage rule may look at.
struct AuditObservation {
    let screen: String
    let ax: Bool
    let type: XCUIAccessibilityAuditType
    let summary: String
    /// False when the audit gave no element, or an empty one (no identifier, no label, zero frame).
    let hasElement: Bool
    let identifier: String
    let label: String
    let elementType: XCUIElement.ElementType?
    let isEnabled: Bool
    let frame: CGRect
    let window: CGRect
    let tabBar: CGRect
    /// Evaluated on demand: walking the web view's accessibility tree is slow.
    let insideWebView: () -> Bool

    /// The tab buttons share the tab bar's frame, so a frame test alone cannot tell them from the content under it.
    static let tabNames: Set<String> = ["Home", "Search", "Library", "Settings"]

    var isTabBarButton: Bool { elementType == .button && Self.tabNames.contains(label) }
    /// Content the tab bar occludes: identified (identifier or label), never a tab button, and its centre lies at
    /// or below the top of the bar, so most of it is under the glass. Text that is merely near the bar is not.
    var occludedByTabBar: Bool {
        hasElement && !isTabBarButton && !(identifier.isEmpty && label.isEmpty) && !tabBar.isEmpty
            && frame.height > 0 && frame.intersects(tabBar) && frame.midY >= tabBar.minY
    }
    /// A feed card: a tall text element nearly as wide as the content column (the margins differ per text size).
    var isFeedCard: Bool {
        hasElement && identifier.isEmpty && elementType == .staticText && frame.height > 150
            && frame.width > window.width * 0.8 && frame.width <= window.width - 16
    }
}

/// Which element an audit rule applies to.
enum AuditElement {
    /// Exact accessibility identifiers.
    case identifiers([String])
    /// Exact accessibility labels of elements that have no identifier (system or content elements).
    case labels([String])
    /// A full-width feed card (live content: its label is the video title, so only its structure is stable).
    case feedCard
    /// The audit located no element; the rule must pin the symptom text and a per-audit maximum.
    case none
    /// A descendant of the YouTube embed's web view (not the web view wrapper itself).
    case webViewContent
    /// Identified content mostly occluded by the floating tab bar, never the tab buttons themselves.
    case occludedByTabBar
    /// A chip clipped by the screen edge (its frame extends beyond the window).
    case beyondWindowEdge(labels: [String])
}

/// A narrow, documented exception. A rule matches only when screen, text size, audit type, element and (when set)
/// the symptom text all match; nothing else is exempt. `id` is a defect (`D…`) or a non-defect reason (`N…`, `U…`).
struct AuditRule {
    enum Size { case any, defaultOnly, axOnly }
    enum Kind: String { case nonDefect = "NON-DEFECT", knownDefect = "KNOWN-DEFECT" }

    let id: String
    let kind: Kind
    let screens: Set<String>
    let size: Size
    let types: XCUIAccessibilityAuditType
    let element: AuditElement
    /// Required substring of the issue description (the symptom); mandatory for `.none`.
    var symptom: String?
    /// WCAG 1.4.3 exempts inactive components: only a verified disabled element may use such a rule.
    var requiresDisabled = false
    /// Most issues this rule may absorb in one audit (the measured count); one more is untriaged.
    var maxPerAudit: Int?
    /// Rules that describe the same issues (one attributed to an element, one not) share one per-audit budget.
    var budgetGroup: String?
    let reason: String

    func matches(_ obs: AuditObservation) -> Bool {
        guard screens.contains(obs.screen), types.contains(obs.type), matchesSize(obs), matchesElement(obs) else {
            return false
        }
        if requiresDisabled, obs.isEnabled { return false }
        return symptom.map { obs.summary.localizedCaseInsensitiveContains($0) } ?? true
    }

    private func matchesSize(_ obs: AuditObservation) -> Bool {
        switch size {
        case .any: true
        case .defaultOnly: !obs.ax
        case .axOnly: obs.ax
        }
    }

    private func matchesElement(_ obs: AuditObservation) -> Bool {
        switch element {
        case .identifiers(let ids): obs.hasElement && ids.contains(obs.identifier)
        case .labels(let labels): obs.hasElement && obs.identifier.isEmpty && labels.contains(obs.label)
        case .feedCard: obs.isFeedCard
        case .none: !obs.hasElement && symptom != nil && maxPerAudit != nil
        case .webViewContent: obs.hasElement && obs.elementType != .webView && obs.insideWebView()
        case .occludedByTabBar: obs.occludedByTabBar
        case .beyondWindowEdge(let labels):
            obs.hasElement && labels.contains(obs.label) && obs.frame.maxX > obs.window.maxX
        }
    }
}

enum AuditRules {
    /// The first matching rule, counting it against its per-audit maximum; `nil` is an untriaged issue.
    static func match(_ obs: AuditObservation, counts: inout [String: Int]) -> AuditRule? {
        guard let rule = table.first(where: { $0.matches(obs) }) else { return nil }
        let key = "\(rule.budgetGroup ?? rule.id)|\(obs.screen)|\(obs.ax)"
        counts[key, default: 0] += 1
        if let limit = rule.maxPerAudit, counts[key, default: 0] > limit { return nil }
        return rule
    }

    static let table: [AuditRule] = nonDefects + knownDefects + unlocated

    private static let titleAndChannel = AuditElement.identifiers(["player.titleLabel", "player.channelName"])
    private static let sizeTypes: XCUIAccessibilityAuditType = [.dynamicType, .textClipped]

    // MARK: Non-defects: system or third-party content, or false positives that were verified

    private static let nonDefects: [AuditRule] = [
        AuditRule(
            id: "N1", kind: .nonDefect, screens: ["tos-portrait"], size: .any, types: .all, element: .webViewContent,
            reason: "YouTube embed DOM (its own controls, captions, labels): third-party. The wrapper is not exempt."),
        AuditRule(
            id: "N2", kind: .nonDefect,
            screens: [
                "home", "search-empty", "search-results", "library", "channel", "settings-root", "settings-layout",
            ], size: .any,
            types: .contrast, element: .occludedByTabBar, budgetGroup: "under-tab-bar",
            reason:
                "Identified rows mostly under the Liquid Glass tab bar (centre below the bar top): the audit samples the glass. Tab buttons and visible text are never exempt."
        ),
        AuditRule(
            id: "N3", kind: .nonDefect, screens: ["settings-root"], size: .defaultOnly, types: .contrast,
            element: .labels(["Account", "Appearance", "Feed"]), symptom: "nearly passed", maxPerAudit: 3,
            budgetGroup: "settings-headers",
            reason:
                "System-styled section headers of the grouped Settings form (secondary label on grouped background)."),
        AuditRule(
            id: "N4a", kind: .nonDefect, screens: ["library"], size: .defaultOnly, types: .dynamicType,
            element: .identifiers(["emptyState.refresh", "emptyState.findChannels"]),
            reason: "Text-style fonts flagged at the default size; the AX-XXXL run of this screen has no such issue."),
        AuditRule(
            id: "N4b", kind: .nonDefect, screens: ["library"], size: .defaultOnly, types: .dynamicType,
            element: .labels([
                "Search for a channel and tap Follow.", "Follow channels to see their latest videos here",
            ]),
            reason: "As N4a: empty-state copy; the AX-XXXL run is clean."),
        AuditRule(
            id: "N4c", kind: .nonDefect, screens: ["settings-root"], size: .defaultOnly, types: .dynamicType,
            element: .labels(["Playback"]), reason: "As N4a: row label; the AX-XXXL run of Settings is clean."),
        AuditRule(
            id: "N4d", kind: .nonDefect, screens: ["channel"], size: .defaultOnly, types: .dynamicType,
            element: .identifiers(["video.card.channelName"]),
            reason: "As N4a: card metadata; the AX-XXXL run is clean."),
        AuditRule(
            id: "N4e", kind: .nonDefect, screens: ["native-portrait"], size: .defaultOnly, types: .dynamicType,
            element: .identifiers(["player.currentTimeLabel", "player.durationLabel"]),
            reason: "As N4a: caption-style time labels; the AX-XXXL run has no such issue for them."),
        AuditRule(
            id: "N5", kind: .nonDefect, screens: ["search-empty", "search-results"], size: .any, types: .textClipped,
            element: .identifiers(["search.bar"]),
            reason: "Single-line UITextField: the audit flags every text field; it grows to 64 pt at AX-XXXL."),
        AuditRule(
            id: "N6", kind: .nonDefect, screens: ["home"], size: .defaultOnly, types: .contrast,
            element: .beyondWindowEdge(labels: ["History"]),
            reason: "Chip partly under the trailing fade mask of the chip bar, extending past the screen edge."),
        AuditRule(
            id: "N8", kind: .nonDefect, screens: ["native-landscape"], size: .axOnly, types: sizeTypes,
            element: titleAndChannel,
            reason:
                "Landscape title and channel name are capped at xxxLarge and one line by design (OptionalTextSizeCap, #13)."
        ),
        AuditRule(
            id: "N9", kind: .nonDefect, screens: ["native-portrait", "native-landscape"], size: .any, types: .contrast,
            element: .identifiers(["player.channelName"]), requiresDisabled: true,
            reason:
                "Disabled button (the deep-linked video has no channel id): inactive components are exempt (WCAG 1.4.3)."
        ),
        AuditRule(
            id: "N10a", kind: .nonDefect, screens: ["native-portrait", "native-landscape"], size: .any,
            types: .contrast,
            element: .labels(["Auto"]), requiresDisabled: true,
            reason: "Quality chip dimmed while no formats are loaded: inactive component (WCAG 1.4.3)."),
        AuditRule(
            id: "N10b", kind: .nonDefect, screens: ["tos-portrait"], size: .defaultOnly, types: .contrast,
            element: .labels(["CC"]), requiresDisabled: true,
            reason: "Captions button dimmed while the embed has no caption tracks: inactive component (WCAG 1.4.3)."),
    ]

    // MARK: Known defects in our UI, not fixed yet (docs/verification/ios-sim-verification.md)

    private static let knownDefects: [AuditRule] = [
        AuditRule(
            id: "D1", kind: .knownDefect, screens: ["native-portrait"], size: .axOnly, types: .textClipped,
            element: .identifiers(["player.titleLabel"]),
            reason: "Native player at AX-XXXL: the title is still clipped inside its fixed layout (no scrolling)."),
        AuditRule(
            id: "D3a", kind: .knownDefect, screens: ["native-portrait"], size: .defaultOnly, types: .textClipped,
            element: .identifiers(["player.titleLabel"]),
            reason: "Default size: fixed single-line title frame flagged as clipped at larger sizes."),
        AuditRule(
            id: "D3b", kind: .knownDefect, screens: ["native-portrait"], size: .defaultOnly, types: sizeTypes,
            element: .labels(["Auto", "Off", "Normal"]),
            reason: "Default size: the speed, quality and sleep-timer pills use fixed-height single-line labels."),
        AuditRule(
            id: "D3c", kind: .knownDefect, screens: ["native-landscape"], size: .defaultOnly, types: sizeTypes,
            element: titleAndChannel,
            reason: "Default size: landscape title and channel name are single-line, fixed-height."),
        AuditRule(
            id: "D4", kind: .knownDefect, screens: ["tos-portrait"], size: .any, types: .dynamicType,
            element: .identifiers(["tosPlayer.stateLabel"]),
            reason: "tosPlayer.stateLabel is an invisible (clear) test hook that VoiceOver still reads."),
        AuditRule(
            id: "D5", kind: .knownDefect, screens: ["channel"], size: .defaultOnly, types: .contrast,
            element: .labels(["Follow"]), symptom: "nearly passed", reason: "Channel Follow button text contrast."),
        AuditRule(
            id: "D7a", kind: .knownDefect, screens: ["channel"], size: .any, types: .contrast, element: .feedCard,
            reason: "Contrast inside a video card (grey glyph on a placeholder thumbnail, or secondary text)."),
        AuditRule(
            id: "D7c", kind: .knownDefect, screens: ["home"], size: .defaultOnly, types: .contrast,
            element: .identifiers(["video.card.metadata"]),
            reason:
                "Secondary text of a feed card (views, age) on the card background; flagged for some live thumbnails."),
        AuditRule(
            id: "D8a", kind: .knownDefect, screens: ["native-landscape"], size: .any, types: .contrast,
            element: .identifiers(["player.durationLabel", "player.currentTimeLabel"]),
            reason: "White time labels drawn over the live video frame: contrast depends on the frame (intermittent)."),
        AuditRule(
            id: "D8b", kind: .knownDefect, screens: ["native-landscape"], size: .any, types: .contrast,
            element: .labels(["Portrait", "Off"]),
            reason:
                "White Portrait button and Sleep Timer pill (label Off) drawn over the live video frame: contrast depends on the frame (intermittent)."
        ),
        AuditRule(
            id: "D7d", kind: .knownDefect, screens: ["home"], size: .axOnly, types: .contrast, element: .feedCard,
            maxPerAudit: 2,
            reason:
                "Home feed card at AX-XXXL flagged for contrast (measured 1 per audit; formerly exempted as under the tab bar, but its text lies above the bar)."
        ),
        AuditRule(
            id: "D11", kind: .knownDefect, screens: ["settings-root"], size: .defaultOnly, types: .contrast,
            element: .labels(["SponsorBlock"]), maxPerAudit: 1,
            reason:
                "Last visible Settings row (label SponsorBlock), drawn mostly above the tab bar, flagged for contrast; not occluded, so not a tab-bar non-defect."
        ),
        AuditRule(
            id: "D14", kind: .knownDefect, screens: ["settings-root"], size: .axOnly, types: .contrast,
            element: .labels(["Accent Color"]), maxPerAudit: 1,
            reason:
                "Settings row Accent Color at AX-XXXL, centre above the tab bar top, flagged for contrast; not occluded, so not a tab-bar non-defect."
        ),
        AuditRule(
            id: "D15", kind: .knownDefect, screens: ["search-empty"], size: .defaultOnly, types: .contrast,
            element: .labels(["workout"]), maxPerAudit: 1,
            reason:
                "Last visible Search suggestion (label workout) sits just above the tab bar, not under it, and is flagged for contrast (intermittent)."
        ),
        AuditRule(
            id: "D7b", kind: .knownDefect, screens: ["channel"], size: .defaultOnly, types: sizeTypes,
            element: .feedCard,
            reason:
                "Video card flagged for Dynamic Type and clipped text at the default size (the AX run shows only contrast)."
        ),
    ]

    // MARK: Issues the audit reports without an element (status bar, glass chrome, unlabeled layers)

    /// Nothing can be located, so each rule pins screen, size, type, the symptom text and the measured count.
    /// One more issue of the same kind exceeds the count and fails. Screenshots were reviewed manually.
    private static let unlocated: [AuditRule] = [
        located("U1", ["home"], .any, .contrast, ("Contrast failed", 1)),
        located("U3", ["search-empty"], .defaultOnly, .contrast, ("Contrast failed", 2)),
        located("U4", ["search-results"], .defaultOnly, .contrast, ("Contrast failed", 1)),
        // Settings: the audit attributes these six rows (section headers, rows under the tab bar) to an element in
        // some runs (rules N2, N3) and to none in others; each pair shares one budget, so the total cannot grow.
        located("U8", ["settings-root"], .defaultOnly, .contrast, ("nearly passed", 3), group: "settings-headers"),
        located("U9", ["settings-root"], .defaultOnly, .contrast, ("Contrast failed", 3), group: "under-tab-bar"),
        located("U10", ["settings-root"], .axOnly, .contrast, ("Contrast failed", 1)),
        located("D1u", ["native-portrait"], .axOnly, .textClipped, ("Text clipped", 5)),
        // Unattributed and unverified: no element, so no cause was established. Listed as defects, not non-defects.
        located("D9", ["channel"], .any, .elementDetection, ("Potentially inaccessible text", 1)),
        located("D10", ["search-empty", "library", "native-portrait"], .axOnly, .contrast, ("Contrast failed", 1)),
        located("D3u", ["native-portrait"], .defaultOnly, .textClipped, ("Text clipped", 1)),
        located("D12", ["tos-portrait"], .defaultOnly, .contrast, ("Contrast failed", 1)),
        located("D13", ["tos-portrait"], .defaultOnly, .textClipped, ("Text clipped", 1)),
    ]

    private static func located(
        _ id: String, _ screens: Set<String>, _ size: AuditRule.Size, _ type: XCUIAccessibilityAuditType,
        _ budget: (symptom: String, count: Int), group: String? = nil
    ) -> AuditRule {
        AuditRule(
            id: id, kind: id.hasPrefix("D") ? .knownDefect : .nonDefect, screens: screens, size: size, types: type,
            element: .none, symptom: budget.symptom, maxPerAudit: budget.count, budgetGroup: group,
            reason: "Reported without an element; matched by screen, size, type, symptom and measured count.")
    }
}

#endif
