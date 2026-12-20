import Foundation

// MARK: - HomeSectionPolicy (#6)

/// Which Home chips are visible and which one is selected, for the current sign-in state.
///
/// The saved section list (`AppSettings.enabledSections`) is never rewritten here: visibility is derived from
/// it each time, so signing in or out cannot overwrite a preference.
public enum HomeSectionPolicy {
    /// The chips to show, in order.
    ///
    /// - Guests always get `Recommended` (the public feed), right after `Home`, or first when there is no `Home`.
    /// - Signed-in users get `Recommended` after `Home` unless `recommendedWhenSignedIn` is `false`.
    /// - A saved position for `Recommended` is kept.
    /// - `hideShorts` removes the `Shorts` chip.
    /// - `neverEmpty`: when filtering removes every chip, return `[Home]` instead of an empty strip.
    public static func visibleSections(
        enabled: [BrowseSection.SectionType],
        isSignedIn: Bool,
        hideShorts: Bool,
        recommendedWhenSignedIn: Bool = true,
        neverEmpty: Bool = true
    ) -> [BrowseSection] {
        var sections =
            enabled.isEmpty
            ? BrowseSection.defaultSections
            : enabled.compactMap { type in BrowseSection.allSections.first { $0.type == type } }
        let showsRecommended = !isSignedIn || recommendedWhenSignedIn
        if !showsRecommended {
            sections.removeAll { $0.type == .recommended }
        } else if !sections.contains(where: { $0.type == .recommended }) {
            if let home = sections.firstIndex(where: { $0.type == .home }) {
                sections.insert(BrowseSection(type: .recommended), at: home + 1)
            } else if !isSignedIn || recommendedFirstWithoutHome {
                sections.insert(BrowseSection(type: .recommended), at: 0)
            }
        }
        if hideShorts {
            sections.removeAll { $0.type == .shorts }
        }
        // Never an empty strip (e.g. Shorts as the only saved section with Hide Shorts on).
        return sections.isEmpty && neverEmpty ? [BrowseSection(type: .home)] : sections
    }

    /// iOS (#11): without a Home chip, a signed-in user who keeps Recommended on still gets it, first, e.g. after
    /// hiding Home as a guest. tvOS and native macOS keep the earlier rule (Recommended only after Home).
    private static var recommendedFirstWithoutHome: Bool {
        #if os(iOS)
        true
        #else
        false
        #endif
    }

    /// The section Home opens on: `Recommended` for guests (videos without extra taps), otherwise the first chip.
    public static func initialSection(in visible: [BrowseSection], isSignedIn: Bool) -> BrowseSection {
        if !isSignedIn, let recommended = visible.first(where: { $0.type == .recommended }) {
            return recommended
        }
        return visible.first ?? BrowseSection(type: .home)
    }

    /// Keeps `current` while it is visible; otherwise the first visible section for the new state.
    public static func reconciled(_ current: BrowseSection, in visible: [BrowseSection]) -> BrowseSection {
        visible.contains(current) ? current : (visible.first ?? current)
    }
}
