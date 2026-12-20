import Foundation

// MARK: - SectionVisibility (#11)

/// The Visible Sections editor's model. It lists exactly the chips `HomeSectionPolicy` gives Home, and its edits
/// change only the saved preference (`enabledSections`, `recommendedWhenSignedIn`), so signing in or out cannot
/// overwrite them.
///
/// - Edits save the order the editor shows, so they never write the empty list (which means "all defaults").
/// - A guest's `Recommended` is implicit: it is locked visible and not saved by a guest's edits.
/// - `Hide Shorts` is a separate filter: the editor still lists `Shorts` while it is on (the view says so), but the
///   last-section guard counts only what Home shows.
public enum SectionVisibility {
    public struct Rows: Equatable, Sendable {
        /// In Home's order (Shorts included even while Hide Shorts is on).
        public let visible: [BrowseSection.SectionType]
        /// In canonical order.
        public let hidden: [BrowseSection.SectionType]
    }

    public static func rows(for settings: AppSettings, isSignedIn: Bool) -> Rows {
        var visible = visibleTypes(settings, isSignedIn: isSignedIn)
        // Only Shorts saved and Hide Shorts on: Home falls back to a Home chip, so the editor lists it as visible
        // too (and `canHide` keeps it).
        if settings.hideShorts, visible.allSatisfy({ $0 == .shorts }) {
            visible.insert(.home, at: 0)
        }
        let hidden = BrowseSection.allSections.map(\.type).filter { !visible.contains($0) }
        return Rows(visible: visible, hidden: hidden)
    }

    /// Guests always get `Recommended` (the public feed), so it cannot be hidden or moved while signed out.
    public static func isLocked(_ type: BrowseSection.SectionType, isSignedIn: Bool) -> Bool {
        type == .recommended && !isSignedIn
    }

    /// False for a locked section, and when hiding it would leave Home without a chip it can edit.
    public static func canHide(_ type: BrowseSection.SectionType, in settings: AppSettings, isSignedIn: Bool) -> Bool {
        guard !isLocked(type, isSignedIn: isSignedIn),
            visibleTypes(settings, isSignedIn: isSignedIn).contains(type)
        else { return false }
        let remaining = visibleTypes(settings, isSignedIn: isSignedIn)
            .filter { $0 != type }
            .filter { !(settings.hideShorts && $0 == .shorts) }
            .filter { !isLocked($0, isSignedIn: isSignedIn) }
        return !remaining.isEmpty
    }

    public static func hide(_ type: BrowseSection.SectionType, in settings: inout AppSettings, isSignedIn: Bool) {
        guard canHide(type, in: settings, isSignedIn: isSignedIn) else { return }
        if type == .recommended {
            settings.recommendedWhenSignedIn = false
        }
        let order = visibleTypes(settings, isSignedIn: isSignedIn).filter { $0 != type }
        settings.enabledSections = saved(order, settings: settings, isSignedIn: isSignedIn)
    }

    /// Recommended goes back after Home (first when there is no Home); any other section goes to the end.
    public static func show(_ type: BrowseSection.SectionType, in settings: inout AppSettings, isSignedIn: Bool) {
        var order = savedOrder(settings)
        if type == .recommended {
            settings.recommendedWhenSignedIn = true
            guard !order.contains(.recommended) else { return }
            let anchor = order.firstIndex(of: .home).map { $0 + 1 } ?? 0
            order.insert(.recommended, at: anchor)
        } else {
            guard !order.contains(type) else { return }
            order.append(type)
        }
        settings.enabledSections = order
    }

    /// Reorders the visible list (offsets as in `rows(for:isSignedIn:).visible`) and saves that order.
    public static func move(
        fromOffsets source: IndexSet,
        toOffset destination: Int,
        in settings: inout AppSettings,
        isSignedIn: Bool
    ) {
        // `move(fromOffsets:toOffset:)` lives in SwiftUI; Core is Foundation-only. Offsets index the editor's rows.
        let visible = rows(for: settings, isSignedIn: isSignedIn).visible
        let moving = source.filter { visible.indices.contains($0) }.map { visible[$0] }
        var rest = visible.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        let insertAt = min(destination - source.filter { $0 < destination }.count, rest.count)
        rest.insert(contentsOf: moving, at: max(insertAt, 0))
        settings.enabledSections = saved(rest, settings: settings, isSignedIn: isSignedIn)
    }

    private static func visibleTypes(_ settings: AppSettings, isSignedIn: Bool) -> [BrowseSection.SectionType] {
        HomeSectionPolicy.visibleSections(
            enabled: settings.enabledSections,
            isSignedIn: isSignedIn,
            hideShorts: false,
            recommendedWhenSignedIn: settings.recommendedWhenSignedIn,
            neverEmpty: false
        ).map(\.type)
    }

    /// The order to save: a guest's implicit Recommended is left out, so it never leaks into the signed-in list.
    private static func saved(
        _ order: [BrowseSection.SectionType],
        settings: AppSettings,
        isSignedIn: Bool
    ) -> [BrowseSection.SectionType] {
        guard !isSignedIn, !settings.enabledSections.contains(.recommended) else { return order }
        return order.filter { $0 != .recommended }
    }

    /// The saved list, with the default sections standing in for an empty one (as `HomeSectionPolicy` does).
    private static func savedOrder(_ settings: AppSettings) -> [BrowseSection.SectionType] {
        settings.enabledSections.isEmpty ? BrowseSection.defaultSections.map(\.type) : settings.enabledSections
    }
}
