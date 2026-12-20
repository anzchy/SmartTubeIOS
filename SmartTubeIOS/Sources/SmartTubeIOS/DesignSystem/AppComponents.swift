import SwiftUI

// Shared design-system components. Spec: docs/design/smarttube-ios-design-style.md §5–6.
// Views adopt these in the follow-up issues of #15; this file only defines them.

/// Chip shape for Home and Search chip bars (background and hit shape).
typealias AppChipShape = Capsule

/// The primary tap target of a video card (thumbnail + title). Gives visible pressed feedback in light and dark.
/// Scale is dropped under Reduce Motion; the opacity change stays. Disabled cards are dimmed.
struct VideoCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PressedBody(configuration: configuration)
    }

    private struct PressedBody: View {
        let configuration: Configuration
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let pressed = configuration.isPressed && isEnabled
            configuration.label
                .contentShape(Rectangle())
                .opacity(isEnabled ? (pressed ? AppMetrics.Press.opacity : 1) : AppMetrics.disabledOpacity)
                .scaleEffect(pressed && !reduceMotion ? AppMetrics.Press.scale : 1)
                .animation(.easeOut(duration: AppMetrics.Press.duration), value: pressed)
        }
    }
}

/// Inverse-neutral pill for primary calls to action (Sign In, Add RSS Feed, Find channels).
/// Uses fixed `ctaFill`/`ctaText` instead of the user accent so contrast is always ≥ 7:1.
struct PrimaryPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PillBody(configuration: configuration)
    }

    private struct PillBody: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let pressed = configuration.isPressed && isEnabled
            configuration.label
                .font(.callout.weight(.semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(AppColor.ctaText)
                .padding(.horizontal, AppMetrics.pillHorizontalPadding)
                // Keeps an inset when Dynamic Type or a long localization wraps the label.
                .padding(.vertical, AppMetrics.Spacing.small)
                .frame(minHeight: AppMetrics.minTouchTarget)
                .background(Capsule().fill(AppColor.ctaFill))
                .contentShape(Capsule())
                // Dim fill and label as one layer so disabled text keeps its contrast against the fill.
                .compositingGroup()
                .opacity(isEnabled ? (pressed ? AppMetrics.Press.opacity : 1) : AppMetrics.disabledOpacity)
                .animation(.easeOut(duration: AppMetrics.Press.duration), value: pressed)
        }
    }
}

extension ButtonStyle where Self == VideoCardButtonStyle {
    static var videoCard: VideoCardButtonStyle { VideoCardButtonStyle() }
}

extension ButtonStyle where Self == PrimaryPillButtonStyle {
    static var primaryPill: PrimaryPillButtonStyle { PrimaryPillButtonStyle() }
}

// MARK: - Empty state (#9)

/// A button in an `AppEmptyStateView`.
struct AppEmptyStateAction {
    let title: LocalizedStringKey
    let identifier: String
    let action: () -> Void

    init(_ title: LocalizedStringKey, identifier: String, action: @escaping () -> Void) {
        self.title = title
        self.identifier = identifier
        self.action = action
    }
}

/// The one empty state (design doc §5): a 40 pt symbol, a headline title, one line of help, one primary pill CTA
/// and an optional quiet secondary action, inset 32 pt from the screen edges and centered in the space it gets.
struct AppEmptyStateView: View {
    let symbol: String
    let title: LocalizedStringKey
    var message: LocalizedStringKey?
    var primary: AppEmptyStateAction?
    var secondary: AppEmptyStateAction?

    var body: some View {
        // Centered when it fits; at accessibility text sizes it can be taller than the screen, so it scrolls
        // instead of overflowing and pushing the view above it (Library's section picker) under the status bar (#14).
        ViewThatFits(in: .vertical) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            ScrollView {
                content
                    .frame(maxWidth: .infinity)
            }
        }
        .contentShape(Rectangle())
        // A container, so an identifier set on this view does not replace its buttons' identifiers.
        .accessibilityElement(children: .contain)
    }

    private var content: some View {
        VStack(spacing: AppMetrics.Spacing.medium) {
            Image(systemName: symbol)
                .font(.system(size: AppMetrics.emptyStateSymbolSize))
                .foregroundStyle(AppColor.textSecondary)
                .accessibilityHidden(true)
            Text(title, bundle: .module)
                .font(.headline)
                .foregroundStyle(AppColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            if let message {
                Text(message, bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(AppColor.textSecondary)
            }
            if let primary {
                Button(action: primary.action) { Text(primary.title, bundle: .module) }
                    .buttonStyle(.primaryPill)
                    .padding(.top, AppMetrics.Spacing.small)
                    .accessibilityIdentifier(primary.identifier)
            }
            if let secondary {
                Button(action: secondary.action) {
                    Text(secondary.title, bundle: .module)
                        .font(.callout)
                        .frame(minWidth: AppMetrics.minTouchTarget, minHeight: AppMetrics.minTouchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(AppColor.textSecondary)
                .accessibilityIdentifier(secondary.identifier)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, AppMetrics.emptyStateInset)
        // Keeps clear of the views above and below even when it only just fits.
        .padding(.vertical, AppMetrics.Spacing.large)
    }
}

#Preview("Empty state") {
    AppEmptyStateView(
        symbol: AppSymbol.personBadgePlus,
        title: "Follow channels to see their latest videos here",
        message: "Search for a channel and tap Follow.",
        primary: AppEmptyStateAction("Find channels", identifier: "preview.primary") {}
    )
    .background(AppColor.canvas)
}

#Preview("Design system buttons") {
    VStack(spacing: AppMetrics.Spacing.xLarge) {
        Button("Sign In") {}.buttonStyle(.primaryPill)
        Button("Disabled") {}.buttonStyle(.primaryPill).disabled(true)
        Button {
        } label: {
            RoundedRectangle(cornerRadius: AppMetrics.Radius.card)
                .fill(AppColor.thumbPlaceholder)
                .aspectRatio(16 / 9, contentMode: .fit)
        }
        .buttonStyle(.videoCard)
    }
    .padding()
    .background(AppColor.canvas)
}
