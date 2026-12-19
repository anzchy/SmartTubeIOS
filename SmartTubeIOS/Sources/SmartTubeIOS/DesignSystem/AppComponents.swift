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
