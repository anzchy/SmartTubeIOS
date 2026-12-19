import Foundation

// MARK: - SectionVisibility (#11)

/// The Visible Sections editor's model. It lists exactly the chips `HomeSectionPolicy` gives Home, and its edits
/// change only the saved preference (`enabledSections`, `recommendedWhenSignedIn`), never one derived from the
/// current sign-in state, so signing in or out cannot overwrite them.
///
/// `Hide Shorts` is a separate filter: the editor still lists `Shorts` while it is on (the view says so).
public enum SectionVisibility {
    public struct Rows: Equatable, Sendable {
        /// In Home's order.
        public let visible: [BrowseSection.SectionType]
        /// In canonical order.
        public let hidden: [BrowseSection.SectionType]
    }

    public static func rows(for settings: AppSettings, isSignedIn: Bool) -> Rows {
        let visible = visibleTypes(settings, isSignedIn: isSignedIn)
        let hidden = BrowseSection.allSections.map(\.type).filter { !visible.contains($0) }
        return Rows(visible: visible, hidden: hidden)
    }

    /// Guests always get `Recommended` (the public feed), so it cannot be hidden while signed out.
    public static func isLocked(_ type: BrowseSection.SectionType, isSignedIn: Bool) -> Bool {
        type == .recommended && !isSignedIn
    }

    /// False for a locked section and for the last visible one.
    public static func canHide(_ type: BrowseSection.SectionType, in settings: AppSettings, isSignedIn: Bool) -> Bool {
        let visible = visibleTypes(settings, isSignedIn: isSignedIn)
        return !isLocked(type, isSignedIn: isSignedIn) && visible.contains(type) && visible.count > 1
    }

    public static func hide(_ type: BrowseSection.SectionType, in settings: inout AppSettings, isSignedIn: Bool) {
        guard canHide(type, in: settings, isSignedIn: isSignedIn) else { return }
        if type == .recommended {
            settings.recommendedWhenSignedIn = false
        }
        settings.enabledSections = savedOrder(settings).filter { $0 != type }
    }

    /// Recommended returns to its saved place (after Home by default); any other section goes to the end.
    public static func show(_ type: BrowseSection.SectionType, in settings: inout AppSettings, isSignedIn: Bool) {
        if type == .recommended {
            settings.recommendedWhenSignedIn = true
            return
        }
        var order = savedOrder(settings)
        guard !order.contains(type) else { return }
        order.append(type)
        settings.enabledSections = order
    }

    /// Reorders the visible list (offsets as in `rows(for:isSignedIn:).visible`) and saves that order.
    public static func move(
        fromOffsets source: IndexSet,
        toOffset destination: Int,
        in settings: inout AppSettings,
        isSignedIn: Bool
    ) {
        // `move(fromOffsets:toOffset:)` lives in SwiftUI; Core is Foundation-only.
        let visible = visibleTypes(settings, isSignedIn: isSignedIn)
        let moving = source.filter { visible.indices.contains($0) }.map { visible[$0] }
        var rest = visible.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        let insertAt = min(destination - source.filter { $0 < destination }.count, rest.count)
        rest.insert(contentsOf: moving, at: max(insertAt, 0))
        settings.enabledSections = rest
    }

    private static func visibleTypes(_ settings: AppSettings, isSignedIn: Bool) -> [BrowseSection.SectionType] {
        HomeSectionPolicy.visibleSections(
            enabled: settings.enabledSections,
            isSignedIn: isSignedIn,
            hideShorts: false,
            recommendedWhenSignedIn: settings.recommendedWhenSignedIn
        ).map(\.type)
    }

    /// The saved list, with the default sections standing in for an empty one (as `HomeSectionPolicy` does).
    private static func savedOrder(_ settings: AppSettings) -> [BrowseSection.SectionType] {
        settings.enabledSections.isEmpty ? BrowseSection.defaultSections.map(\.type) : settings.enabledSections
    }
}
