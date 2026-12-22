#if os(iOS)
import SmartTubeIOSCore
import SwiftUI

// MARK: - SponsorBlock prompts on the iPhone TOS player (#41)
//
// Presentation only: `SponsorPromptMachine` decides which offer is due and for how long. The prompts sit outside
// the video, in a row of their own in portrait and in place of More at the bottom of the landscape band.

extension TOSPlayerView {

    /// Portrait: the report flag and a labelled capsule, right-aligned under the control row.
    @ViewBuilder
    func promptRow(vm: TOSPlayerViewModel) -> some View {
        if let offer = vm.sponsorOffer {
            HStack(spacing: AppMetrics.Spacing.small) {
                Spacer(minLength: 0)
                reportFlag(offer.segment, vm: vm)
                offerButton(offer, vm: vm) {
                    Label(offerLabel(offer), systemImage: offerSymbol(offer))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, AppMetrics.Spacing.xSmall)
                        .frame(minHeight: PlayerDMetrics.target)
                        .background(PlayerDMetrics.neutralFill, in: Capsule())
                        .contentShape(Capsule())
                }
            }
            .padding(.horizontal, AppMetrics.Spacing.large)
        }
    }

    /// Portrait: the outcome of a report, in the area under the prompt for a few seconds. An alert would dim the
    /// video and cover the prompt.
    @ViewBuilder
    var reportFeedbackRow: some View {
        if let reportFeedback {
            Text(reportFeedback)
                .font(.footnote)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, AppMetrics.Spacing.large)
                .accessibilityIdentifier(AccessibilityID.TOSPlayer.reportFeedback)
                .task(id: reportFeedback) {
                    AccessibilityNotification.Announcement(reportFeedback).post()
                    try? await Task.sleep(for: .seconds(TOSDMetrics.reportFeedbackDuration))
                    guard !Task.isCancelled else { return }
                    self.reportFeedback = nil
                }
        }
    }

    /// Landscape: a light circle, unlike the grey transport circles above it. Empty when nothing is offered.
    @ViewBuilder
    func bandPrompt(vm: TOSPlayerViewModel) -> some View {
        if let offer = vm.sponsorOffer {
            offerButton(offer, vm: vm) {
                iconCircle(
                    offerSymbol(offer), diameter: TOSDMetrics.bandIconDiameter, fill: .white, tint: .black)
            }
        }
    }

    /// Skip or Undo. Each offer is its own button: when one replaces another under a finger, the press ends
    /// instead of acting on the newcomer. A press or focus keeps the offer, and the action checks it again.
    private func offerButton(
        _ offer: SponsorOffer, vm: TOSPlayerViewModel, @ViewBuilder label: () -> some View
    ) -> some View {
        let id = offerID(offer)
        return Button {
            chromeActivity += 1
            switch offer {
            case .skip(let segment): vm.skipSponsorSegment(segment)
            case .undo: vm.undoAutoSkip()
            }
        } label: {
            label()
        }
        .buttonStyle(PressReportingButtonStyle(isPressed: $promptIsPressed))
        .focused($focusedControl, equals: id)
        .accessibilityFocused($accessibilityFocusedControl, equals: id)
        .accessibilityLabel(offerLabel(offer))
        .accessibilityIdentifier(id)
        .id(vm.sponsorPrompt.offerNumber)
    }

    private func reportFlag(_ segment: SponsorSegment, vm: TOSPlayerViewModel) -> some View {
        Button {
            reportSegment(segment, vm: vm)
        } label: {
            iconCircle(AppSymbol.reportSegment, diameter: TOSDMetrics.reportFlagDiameter, font: 13)
        }
        .buttonStyle(.plain)
        .focused($focusedControl, equals: AccessibilityID.TOSPlayer.reportSegment)
        .accessibilityFocused($accessibilityFocusedControl, equals: AccessibilityID.TOSPlayer.reportSegment)
        .accessibilityLabel(Text("Report Incorrect Segment", bundle: .module))
        .accessibilityIdentifier(AccessibilityID.TOSPlayer.reportSegment)
    }

    /// The offer is being used, so it must not run out.
    var sponsorOfferIsHeld: Bool {
        let ids = [
            AccessibilityID.TOSPlayer.skipOffer, AccessibilityID.TOSPlayer.undoOffer,
            AccessibilityID.TOSPlayer.reportSegment,
        ]
        return promptIsPressed
            || [focusedControl, accessibilityFocusedControl].contains { id in
                id.map(ids.contains) ?? false
            }
    }

    /// Tells VoiceOver about a new offer once whatever it is saying has finished. Focus stays where it is.
    func announceSponsorOffer(vm: TOSPlayerViewModel) {
        guard usesVariantD, voiceOverEnabled, let offer = vm.takeSponsorOfferToAnnounce() else { return }
        var text = AttributedString(offerLabel(offer))
        text.accessibilitySpeechAnnouncementPriority = .low
        AccessibilityNotification.Announcement(text).post()
    }

    private func offerLabel(_ offer: SponsorOffer) -> String {
        switch offer {
        case .skip(let segment): skipLabel(for: segment.category)
        case .undo(let segment): "\(skippedLabel(for: segment.category)) — Undo"
        }
    }

    private func offerSymbol(_ offer: SponsorOffer) -> String {
        switch offer {
        case .skip: AppSymbol.skipSegment
        case .undo: AppSymbol.undoSkip
        }
    }

    private func offerID(_ offer: SponsorOffer) -> String {
        switch offer {
        case .skip: AccessibilityID.TOSPlayer.skipOffer
        case .undo: AccessibilityID.TOSPlayer.undoOffer
        }
    }
}

/// A plain button that also reports whether it is being pressed.
struct PressReportingButtonStyle: ButtonStyle {
    @Binding var isPressed: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? AppMetrics.Press.opacity : 1)
            .onChange(of: configuration.isPressed) { _, pressed in isPressed = pressed }
            // A button that goes away mid-press never reports the release.
            .onDisappear { isPressed = false }
    }
}
#endif
