import SmartTubeIOSCore
import SwiftUI

#if os(iOS)
import UIKit
#endif

/// Chapter tick marks on the progress bar: small notches at each chapter boundary,
/// each with a 24x44 pt transparent tap area that seeks to the chapter.
struct PlayerChapterMarkers: View {
    let vm: PlaybackViewModel
    /// Distance from each edge to the track.
    var horizontalPadding: CGFloat = 20

    var body: some View {
        GeometryReader { geo in
            let hPad = horizontalPadding
            let trackW = geo.size.width - hPad * 2
            ForEach(vm.chapters) { chapter in
                let x = hPad + trackW * CGFloat(chapter.startTime / max(vm.duration, 1))
                ZStack {
                    // Invisible enlarged hit area
                    Color.clear
                        .frame(width: 24, height: 44)
                    // Visible tick
                    Rectangle()
                        .fill(Color.white.opacity(0.85))
                        .frame(width: 2, height: 12)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    guard !vm.isScrubbing else { return }
                    vm.seek(to: chapter.startTime)
                }
                .position(x: x, y: geo.size.height / 2)
            }
        }
    }
}

/// SponsorBlock segment markers on the progress bar.
struct PlayerSponsorMarkers: View {
    let vm: PlaybackViewModel
    /// Distance from each edge to the track.
    var horizontalPadding: CGFloat = 20

    var body: some View {
        GeometryReader { geo in
            let hPad = horizontalPadding
            let trackW = geo.size.width - hPad * 2
            ForEach(vm.sponsorSegments) { seg in
                let x = hPad + trackW * CGFloat(seg.start / max(vm.duration, 1))
                let w = trackW * CGFloat((seg.end - seg.start) / max(vm.duration, 1))
                Rectangle()
                    .fill(seg.category.color.opacity(0.8))
                    .frame(width: max(w, 2), height: 4)
                    .position(x: x + w / 2, y: geo.size.height / 2)
            }
        }
    }
}

#if !os(tvOS)
// MARK: - PlayerScrubBar
//
// The drag-to-seek progress bar, shared by the legacy controls overlay and the
// variant D layout (#13). Extracted verbatim from PlayerControlsOverlay.
struct PlayerScrubBar: View {
    let vm: PlaybackViewModel
    /// iPhone variant D passes the user's seek steps to expose the bar as one adjustable VoiceOver element.
    /// `nil` (the iPad legacy overlay) leaves the bar's accessibility exactly as it was.
    var voiceOverSeek: PlayerScrubVoiceOver.Step?
    @GestureState private var dragActive = false

    var body: some View {
        // Wrap in an outer GeometryReader so the highPriorityGesture below can
        // reference the bar's width.  The gesture is placed on the full-height
        // VStack (tooltip row + track row = 60 pt) so any touch in that area —
        // including the 28 pt invisible tooltip strip above the visible bar — will
        // activate the scrub drag.  Previously the gesture was only on the inner
        // 28 pt track ZStack, which meant touches on the empty tooltip row were
        // silently swallowed without triggering the seek.
        GeometryReader { outerGeo in
            let hPad: CGFloat = 20
            let trackW = outerGeo.size.width - hPad * 2

            VStack(spacing: 4) {
                // Tooltip row — always occupies space so layout doesn't jump
                GeometryReader { geo in
                    if vm.isScrubbing && vm.duration > 0 {
                        let fraction = CGFloat(vm.scrubTime / vm.duration)
                        let thumbX = hPad + trackW * fraction
                        let chapterAtScrub = vm.chapters.last(where: { $0.startTime <= vm.scrubTime })
                        let labelW: CGFloat = chapterAtScrub != nil ? min(outerGeo.size.width * 0.5, 180) : 64
                        let clampedX = min(max(thumbX, hPad + labelW / 2), outerGeo.size.width - hPad - labelW / 2)

                        VStack(spacing: 2) {
                            if let chapter = chapterAtScrub {
                                Text(chapter.title)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                            Text(formatDuration(vm.scrubTime))
                                .font(.caption.monospacedDigit())
                                .fontWeight(.semibold)
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 6))
                        .frame(width: labelW)
                        .position(x: clampedX, y: geo.size.height / 2)
                    }
                }
                .frame(height: 28)

                // Track + slider row (custom — fully transparent thumb and track)
                GeometryReader { geo in
                    let time = vm.isScrubbing ? vm.scrubTime : vm.currentTime
                    let progress = vm.duration > 0 ? CGFloat(time / vm.duration) : 0
                    let thumbX = hPad + trackW * progress

                    ZStack {
                        // Background track
                        Capsule()
                            .fill(Color.white.opacity(0.2))
                            .frame(height: 4)
                            .padding(.horizontal, hPad)

                        // Progress fill
                        HStack(spacing: 0) {
                            Capsule()
                                .fill(Color.red.opacity(0.5))
                                .frame(width: max(thumbX - hPad, 0), height: 4)
                            Spacer(minLength: 0)
                        }
                        .padding(.leading, hPad)

                        // Thumb
                        Circle()
                            .fill(Color.white.opacity(0.5))
                            .frame(width: 16, height: 16)
                            .position(x: thumbX, y: geo.size.height / 2)
                    }
                    .overlay(PlayerSponsorMarkers(vm: vm))
                    .overlay(PlayerChapterMarkers(vm: vm))
                }
                .frame(height: 28)
            }
            .contentShape(Rectangle())
            #if !os(tvOS)
            // highPriorityGesture on the full VStack (tooltip + track, 60 pt total)
            // ensures the seek-bar drag beats any child-view tap gestures (e.g.
            // chapter-marker hit areas) and activates even when the touch lands on
            // the invisible tooltip strip above the visible progress bar.
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .updating($dragActive) { _, active, _ in active = true }
                    .onChanged { value in
                        let fraction = min(max((value.location.x - hPad) / trackW, 0), 1)
                        if !vm.isScrubbing { vm.beginScrubbing() }
                        vm.updateScrub(to: Double(fraction) * vm.duration)
                    }
                    .onEnded { _ in vm.commitScrub() }
            )
            #endif
        }
        .frame(height: 60)
        // Rotation can remove the bar mid-drag, which would never deliver `onEnded`: drop the drag, no seek.
        .onDisappear { vm.cancelScrub() }
        #if os(iOS)
        // The bar survives a landscape-left to landscape-right turn, so disappearing is not enough.
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            vm.cancelScrub()
        }
        // The system can cancel the drag (an interruption, an edge gesture); `onEnded` never fires then.
        // The gesture state resets either way, and a committed drag has already cleared `isScrubbing`.
        .onChange(of: dragActive) { _, active in
            if !active { vm.cancelScrub() }
        }
        #endif
        .modifier(PlayerScrubVoiceOver(vm: vm, seek: voiceOverSeek))
        .accessibilityIdentifier("player.progressBar")
    }
}

/// VoiceOver for the scrub bar: one "Seek" element whose value is the position and whose increment and
/// decrement actions jump by the configured seek step, clamped to the video. Inert when `seek` is nil.
struct PlayerScrubVoiceOver: ViewModifier {
    struct Step {
        let forward: TimeInterval
        let back: TimeInterval
    }

    let vm: PlaybackViewModel
    let seek: Step?

    /// True when the video has a finite, positive length: the only case with a seekable range to adjust within.
    static func hasSeekableRange(duration: TimeInterval) -> Bool {
        duration.isFinite && duration > 0
    }

    /// The position after a step, kept inside 0...duration. Without a seekable range the position is unchanged.
    static func target(from time: TimeInterval, delta: TimeInterval, duration: TimeInterval) -> TimeInterval {
        guard hasSeekableRange(duration: duration), time.isFinite else { return time }
        return min(max(time + delta, 0), duration)
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if let seek, Self.hasSeekableRange(duration: vm.duration) {
            content
                // One element for VoiceOver: the drag surface and its markers have no useful children.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Seek", bundle: .module))
                .accessibilityValue(
                    Text(
                        "\(formatDuration(vm.isScrubbing ? vm.scrubTime : vm.currentTime)) of \(formatDuration(vm.duration))",
                        bundle: .module)
                )
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment:
                        vm.seek(to: Self.target(from: vm.currentTime, delta: seek.forward, duration: vm.duration))
                    case .decrement:
                        vm.seek(to: Self.target(from: vm.currentTime, delta: -seek.back, duration: vm.duration))
                    @unknown default:
                        break
                    }
                }
        } else {
            // Unknown duration (or inert): no value and no adjustable action until a seekable range exists.
            content
        }
    }
}

// MARK: - PlayerQuickAccessRow
//
// Compact pill buttons giving one-tap access to speed, quality, audio track and
// sleep-timer pickers (GitHub issue #52). Shared by both control layouts.
struct PlayerQuickAccessRow: View {
    let vm: PlaybackViewModel
    @Environment(SettingsStore.self) var store
    @Binding var showQualityPicker: Bool
    @Binding var showSpeedPicker: Bool
    @Binding var showAudioTrackPicker: Bool
    @Binding var showSleepTimerPicker: Bool
    var horizontalPadding: CGFloat = 20
    /// Minimum pill height; variant D passes the 44 pt touch target, the legacy overlay keeps its own.
    var minHeight: CGFloat = 0
    /// Variant D passes its focus state so a focused pill holds the controls on screen.
    var focus: FocusState<String?>.Binding?

    @ViewBuilder var body: some View {
        HStack(spacing: 8) {
            quickAccessButton(
                systemImage: AppSymbol.speed,
                label: speedLabel,
                accessibilityId: "player.quickAccess.speed"
            ) { showSpeedPicker = true }

            if !vm.isAudioOnlyMode {
                quickAccessButton(
                    systemImage: AppSymbol.quality,
                    label: qualityLabel,
                    accessibilityId: "player.quickAccess.quality"
                ) { showQualityPicker = true }
                .disabled(vm.availableFormats.isEmpty)
                .opacity(vm.availableFormats.isEmpty ? 0.4 : 1)
            }

            if vm.availableAudioTracks.count > 1 {
                quickAccessButton(
                    systemImage: AppSymbol.audioTrack,
                    label: audioTrackLabel,
                    accessibilityId: "player.quickAccess.audioTrack"
                ) { showAudioTrackPicker = true }
            }

            quickAccessButton(
                systemImage: AppSymbol.sleepTimer,
                label: sleepTimerLabel,
                accessibilityId: "player.quickAccess.sleepTimer"
            ) { showSleepTimerPicker = true }
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.top, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player.quickAccessRow")
    }

    // MARK: - Quick-access label helpers

    private var speedLabel: String {
        store.settings.playbackSpeed == 1.0
            ? "Normal"
            : String(format: "%.2g", store.settings.playbackSpeed) + "×"
    }

    private var qualityLabel: String {
        vm.selectedFormat?.qualityLabel
            ?? (vm.pendingQualityLabel.isEmpty ? "Auto" : vm.pendingQualityLabel)
    }

    private var audioTrackLabel: String {
        vm.selectedAudioTrack.map { $0.languageCode } ?? "Auto"
    }

    private var sleepTimerLabel: String {
        vm.sleepTimerMinutes.map { "\($0) min" } ?? "Off"
    }

    // MARK: - Single pill button

    @ViewBuilder
    private func quickAccessButton(
        systemImage: String,
        label: String,
        accessibilityId: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(label, systemImage: systemImage)
                .lineLimit(1)
                .font(.caption.weight(.medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.white.opacity(0.18))
                .clipShape(Capsule())
                .frame(minHeight: minHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(OptionalFocus(binding: focus, id: accessibilityId))
        .accessibilityIdentifier(accessibilityId)
    }
}

/// Tracks keyboard focus in the caller's focus state when it supplies one.
private struct OptionalFocus: ViewModifier {
    let binding: FocusState<String?>.Binding?
    let id: String

    func body(content: Content) -> some View {
        if let binding {
            content.focused(binding, equals: id)
        } else {
            content
        }
    }
}
#endif
