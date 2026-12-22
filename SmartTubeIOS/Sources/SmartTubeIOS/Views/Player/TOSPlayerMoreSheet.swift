#if os(iOS)
import SmartTubeIOSCore
import SwiftUI

// MARK: - TOS more sheet (variant D, #13)
//
// The "…" control on the iPhone embed player opens this sheet instead of a SwiftUI `Menu`.
// A menu's popover can extend over the embedded player, which YouTube's embedded-player
// requirements forbid. Portrait presents a single-detent sheet whose top stays below the embed
// (no dimming layer over the video); landscape presents it as an opaque full-screen cover. Its presentation state also tells the player
// chrome exactly when to hold the controls, so no timer guesses at a menu being open.
//
// Speed and the sleep timer are pages of the same sheet (no NavigationStack).

struct TOSPlayerMoreSheet: View {
    enum Page { case root, speed, sleep }

    let vm: TOSPlayerViewModel
    let video: Video
    /// False while "Landscape Always Play" pins landscape: Comments and Chapters would need portrait.
    let panelsEnabled: Bool
    /// Portrait sheet height: the area below the embed, so the sheet's top stays under the video. Nil when
    /// shown as the landscape full-screen cover.
    let detentHeight: CGFloat?
    let speedLabel: (Double) -> String
    let skipLabel: (SponsorSegment.Category) -> String
    /// Lock Controls. Nil in landscape, where the lock is in the control band.
    let onLock: (() -> Void)?
    let onComments: () -> Void
    let onChapters: () -> Void
    let onClose: () -> Void

    @Environment(SettingsStore.self) private var store
    @Environment(AuthService.self) private var authService
    @State private var page = Page.root
    /// The segment the Skip row is about. Kept when the segment ends, so the row is disabled instead of the list
    /// jumping under a finger, and never changed to another segment while the sheet is open.
    @State private var skipRowSegment: SponsorSegment?

    var body: some View {
        VStack(spacing: 0) {
            header
            List {
                switch page {
                case .root: rootRows
                case .speed: speedRows
                case .sleep: sleepRows
                }
            }
            .listStyle(.insetGrouped)
        }
        .presentationDetents([.height(detentHeight ?? 320)])
        .presentationBackgroundInteraction(.enabled)
        .presentationDragIndicator(.visible)
        // Opaque: over the black player the system's translucent sheet leaves its blue rows unreadable.
        .presentationBackground(Color(uiColor: .systemGroupedBackground))
        .onChange(of: vm.skippableSponsorSegment, initial: true) { _, segment in
            if skipRowSegment == nil { skipRowSegment = segment }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            if page != .root {
                Button {
                    page = .root
                } label: {
                    Image(systemName: AppSymbol.chevronLeft)
                        .frame(width: AppMetrics.minTouchTarget, height: AppMetrics.minTouchTarget)
                }
                .accessibilityLabel(Text("Back", bundle: .module))
                .accessibilityIdentifier("tosPlayer.moreSheet.backButton")
            }
            Spacer()
            Button {
                onClose()
            } label: {
                Text("Done", bundle: .module)
                    .frame(minWidth: AppMetrics.minTouchTarget, minHeight: AppMetrics.minTouchTarget)
            }
            .accessibilityIdentifier("tosPlayer.moreSheet.doneButton")
        }
        .padding(.horizontal, AppMetrics.Spacing.medium)
        .padding(.top, AppMetrics.Spacing.large)
    }

    // MARK: Pages

    @ViewBuilder
    private var rootRows: some View {
        if let onLock {
            Section {
                Button {
                    onLock()
                } label: {
                    Label {
                        Text("Lock controls", bundle: .module)
                    } icon: {
                        Image(systemName: AppSymbol.touchLock)
                    }
                }
                .accessibilityIdentifier(AccessibilityID.TOSPlayer.moreSheetLock)
            }
        }
        if let skipRowSegment {
            Section {
                Button {
                    onClose()
                    vm.skipSponsorSegment(skipRowSegment)
                } label: {
                    Label(skipLabel(skipRowSegment.category), systemImage: AppSymbol.skipSegment)
                }
                .moreRowDisabled(vm.skippableSponsorSegment?.isSame(as: skipRowSegment) != true)
                .accessibilityIdentifier(AccessibilityID.TOSPlayer.moreSheetSkip)
            }
        }
        Section {
            Button {
                page = .speed
            } label: {
                Label(speedLabel(store.settings.playbackSpeed), systemImage: AppSymbol.speed)
            }
            .accessibilityIdentifier("tosPlayer.speedButton")
            Button {
                onClose()
                vm.playPrevious()
            } label: {
                Label(String(localized: "Previous video", bundle: .module), systemImage: AppSymbol.previousTrack)
            }
            .moreRowDisabled(!vm.hasPrevious)
            .accessibilityIdentifier("tosPlayer.previousButton")
            Button {
                onClose()
                vm.playNext()
            } label: {
                Label(String(localized: "Next video", bundle: .module), systemImage: AppSymbol.nextTrack)
            }
            .moreRowDisabled(!vm.hasNext)
            .accessibilityIdentifier("tosPlayer.nextButton")
        }
        if authService.isSignedIn {
            Section {
                Button {
                    vm.like()
                } label: {
                    Label(
                        vm.likeStatus == .like ? "Liked" : "Like",
                        systemImage: vm.likeStatus == .like ? AppSymbol.thumbsUpFilled : AppSymbol.thumbsUp)
                }
                .accessibilityIdentifier("tosPlayer.moreMenu.likeRow")
                Button {
                    vm.dislike()
                } label: {
                    Label(
                        vm.likeStatus == .dislike ? "Disliked" : "Dislike",
                        systemImage: vm.likeStatus == .dislike ? AppSymbol.thumbsDownFilled : AppSymbol.thumbsDown)
                }
                .accessibilityIdentifier("tosPlayer.moreMenu.dislikeRow")
            }
        }
        Section {
            Button {
                page = .sleep
            } label: {
                Label(sleepTimerLabel, systemImage: AppSymbol.sleepTimer)
            }
            .accessibilityIdentifier("tosPlayer.moreMenu.sleepTimerRow")
            if let url = video.shareURL {
                ShareLink(item: url) {
                    Label("Share", systemImage: AppSymbol.share)
                }
                .accessibilityIdentifier("tosPlayer.moreMenu.shareRow")
            }
            Button {
                onComments()
            } label: {
                Label("Comments", systemImage: AppSymbol.comments)
            }
            .moreRowDisabled(!panelsEnabled)
            .accessibilityHint(
                panelsEnabled ? Text("") : Text("Unavailable while Landscape Always Play is on", bundle: .module)
            )
            .accessibilityIdentifier("tosPlayer.moreMenu.commentsRow")
            if !vm.chapters.isEmpty {
                Button {
                    onChapters()
                } label: {
                    Label("Chapters", systemImage: AppSymbol.chapters)
                }
                .moreRowDisabled(!panelsEnabled)
                .accessibilityHint(
                    panelsEnabled ? Text("") : Text("Unavailable while Landscape Always Play is on", bundle: .module)
                )
                .accessibilityIdentifier("tosPlayer.moreMenu.chaptersRow")
            }
            Button {
                store.settings.loopEnabled.toggle()
            } label: {
                HStack {
                    Label("Loop", systemImage: AppSymbol.loop)
                    if store.settings.loopEnabled {
                        Spacer()
                        Image(systemName: AppSymbol.checkmark)
                    }
                }
            }
            .accessibilityAddTraits(store.settings.loopEnabled ? .isSelected : [])
            .accessibilityIdentifier("tosPlayer.moreMenu.loopRow")
        }
    }

    @ViewBuilder
    private var speedRows: some View {
        ForEach(AppSettings.availableSpeeds, id: \.self) { speed in
            Button {
                store.settings.playbackSpeed = speed
                vm.setPlaybackRate(speed)
                onClose()
            } label: {
                if abs(store.settings.playbackSpeed - speed) < 0.01 {
                    Label(speedLabel(speed), systemImage: AppSymbol.checkmark)
                } else {
                    Text(speedLabel(speed))
                }
            }
        }
    }

    @ViewBuilder
    private var sleepRows: some View {
        Button {
            vm.setSleepTimer(minutes: nil)
            onClose()
        } label: {
            if vm.sleepTimerMinutes == nil {
                Label("Off", systemImage: AppSymbol.checkmark)
            } else {
                Text("Off")
            }
        }
        ForEach(PlaybackViewModel.sleepTimerOptions, id: \.self) { mins in
            Button {
                vm.setSleepTimer(minutes: mins)
                onClose()
            } label: {
                if vm.sleepTimerMinutes == mins {
                    Label("\(mins) minutes", systemImage: AppSymbol.checkmark)
                } else {
                    Text("\(mins) minutes")
                }
            }
        }
    }

    private var sleepTimerLabel: String {
        guard let minutes = vm.sleepTimerMinutes else { return "Sleep Timer" }
        return "Sleep Timer (\(minutes)m)"
    }
}

extension View {
    /// Disables a row and dims all of it. The system only turns the text from blue to black, which reads as active.
    fileprivate func moreRowDisabled(_ isDisabled: Bool) -> some View {
        disabled(isDisabled).opacity(isDisabled ? AppMetrics.disabledOpacity : 1)
    }
}
#endif
