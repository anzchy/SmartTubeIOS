import SmartTubeIOSCore
import SwiftUI

// MARK: - SearchView
//
// Search interface with live suggestions and paginated results.
// Mirrors the Android `SearchTagsActivity`.

public struct SearchView: View {
    @Environment(SearchViewModel.self) private var vm
    @Environment(\.innerTubeAPI) private var api
    @Environment(SettingsStore.self) private var store
    @State private var selectedVideo: Video?
    @State private var channelDestination: ChannelDestination?
    @State private var showFilterSheet = false
    @FocusState private var isSearchFocused: Bool
    #if os(iOS)
    @Environment(PlayerRouter.self) private var playerRouter
    #endif

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            searchBar
            #if os(iOS)
            if !vm.query.isEmpty {
                quickFiltersRow
            }
            Divider()
            #else
            Divider()
            if !vm.query.isEmpty {
                filterChipsRow
            }
            #endif
            Group {
                #if os(tvOS)
                if vm.isLoading || !vm.results.isEmpty {
                    resultsView
                } else if vm.query.isEmpty {
                    suggestionsListView
                } else {
                    noResultsView
                }
                #else
                // One suggestions branch, so a focus change does not rebuild the list mid-tap (that swallowed
                // Clear History when the field lost focus on the same tap).
                if !isSearchFocused, vm.isLoading || !vm.results.isEmpty {
                    resultsView
                } else if !isSearchFocused, !vm.query.isEmpty {
                    noResultsView
                } else {
                    suggestionsListView
                }
                #endif
            }
        }
        #if os(tvOS)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $selectedVideo) { video in
            PlayerView(video: video, api: api)
        }
        #elseif os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
        .navigationDestination(item: $channelDestination) { dest in
            ChannelView(channelId: dest.channelId)
        }
        .onReceive(NotificationCenter.default.publisher(for: .openChannel)) { note in
            guard let channelId = note.userInfo?["channelId"] as? String, !channelId.isEmpty else { return }
            channelDestination = ChannelDestination(channelId: channelId)
        }
        .sheet(isPresented: $showFilterSheet) {
            SearchFilterSheet(current: vm.filter) { newFilter in
                vm.applyFilter(newFilter)
            }
        }
        .task(id: vm.query) { await vm.updateSuggestions(for: vm.query) }
        .onChange(of: isSearchFocused) { _, focused in
            if focused { Task { await vm.updateSuggestions(for: vm.query) } }
        }
        #if os(iOS)
        // Find channels (#9) asks for focus; opening the tab directly never does, so a previous search stays as
        // it was (#7). `initial` covers the request arriving before this tab's view first appears.
        .onChange(of: vm.isFocusRequested, initial: true) { _, requested in
            guard requested else { return }
            vm.consumeFocusRequest()
            // A channel opened from an earlier search would otherwise cover the field.
            channelDestination = nil
            // The field only accepts focus once the tab switch has put it in a window.
            Task { @MainActor in isSearchFocused = true }
        }
        #endif
    }

    // MARK: - Search bar

    #if os(iOS)
    /// Field with a 44 pt Clear button inside; Filter is a separate 44 pt button outside the field, with a dot
    /// badge while any filter is active (#7).
    private var searchBar: some View {
        @Bindable var vm = vm
        return HStack(spacing: AppMetrics.Spacing.small) {
            HStack(spacing: AppMetrics.Spacing.small) {
                Image(systemName: AppSymbol.search)
                    .foregroundStyle(AppColor.textSecondary)
                    .accessibilityHidden(true)
                // The system placeholder grey is 1.7:1 on the field; the token prompt keeps ≥ 4.5:1 (#14).
                TextField(
                    text: $vm.query,
                    prompt: Text("Search YouTube", bundle: .module).foregroundStyle(AppColor.textSecondary)
                ) {
                    Text("Search YouTube", bundle: .module)
                }
                .focused($isSearchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier("search.bar")
                .onSubmit {
                    vm.search()
                    isSearchFocused = false
                }
                if !vm.query.isEmpty {
                    Button {
                        vm.clearQuery()
                    } label: {
                        Image(systemName: AppSymbol.xmarkCircle)
                            .foregroundStyle(AppColor.textSecondary)
                            .frame(width: AppMetrics.minTouchTarget, height: AppMetrics.minTouchTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                    .accessibilityIdentifier("search.clearButton")
                }
            }
            .padding(.leading, AppMetrics.Spacing.medium)
            .padding(.trailing, vm.query.isEmpty ? AppMetrics.Spacing.medium : 0)
            .frame(minHeight: AppMetrics.minTouchTarget)
            .background(AppColor.surfaceContainer, in: RoundedRectangle(cornerRadius: AppMetrics.Radius.field))

            Button {
                showFilterSheet = true
            } label: {
                Image(systemName: AppSymbol.filter)
                    .font(.body.weight(.medium))
                    .foregroundStyle(AppColor.textPrimary)
                    .frame(width: AppMetrics.minTouchTarget, height: AppMetrics.minTouchTarget)
                    .overlay(alignment: .topTrailing) {
                        if !vm.filter.isDefault {
                            Circle()
                                .fill(AppColor.accent)
                                .frame(width: 8, height: 8)
                                .offset(x: -8, y: 8)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Filters")
            .accessibilityValue(vm.filter.isDefault ? "" : "Active")
            .accessibilityIdentifier("search.filterButton")
        }
        .padding(.horizontal)
        .padding(.vertical, AppMetrics.Spacing.xSmall)
    }

    // MARK: - Quick filters (#7)

    /// All · Videos · Today · This week, then a removable capsule for each criterion only the sheet can set.
    /// Every tap updates the applied filter, searches again, and ends editing so the results show.
    private var quickFiltersRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppMetrics.chipGap) {
                ForEach(SearchQuickFilter.allCases, id: \.self) { chip in
                    let selected = chip.isSelected(in: vm.filter)
                    Button {
                        applyQuickFilter(chip.toggled(in: vm.filter))
                    } label: {
                        SearchChipLabel(title: LocalizedStringKey(chip.label), isSelected: selected)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("search.quickFilter.\(chip.label)")
                }
                ForEach(sheetOnlyCriteria, id: \.label) { criterion in
                    Button {
                        applyQuickFilter(criterion.cleared)
                    } label: {
                        SearchChipLabel(
                            title: LocalizedStringKey(criterion.label), isSelected: true, removable: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(LocalizedStringKey(criterion.label)))
                    .accessibilityHint("Removes this filter")
                    .accessibilityIdentifier("search.activeFilter.\(criterion.label)")
                }
            }
            .padding(.horizontal)
        }
    }

    /// While typing, a chip submits the typed term like keyboard Search (recorded in Recent); otherwise it only
    /// re-runs the current search with the new filter. Either way editing ends so the results show.
    private func applyQuickFilter(_ filter: SearchFilter) {
        if isSearchFocused {
            vm.filter = filter
            vm.search()
        } else {
            vm.applyFilter(filter)
        }
        isSearchFocused = false
    }

    /// Applied criteria that no quick chip shows: sort order, duration, other content types and dates.
    private var sheetOnlyCriteria: [(label: String, cleared: SearchFilter)] {
        let filter = vm.filter
        var result: [(label: String, cleared: SearchFilter)] = []
        if filter.sortOrder != .relevance {
            var f = filter
            f.sortOrder = .relevance
            result.append((filter.sortOrder.label, f))
        }
        if ![.anytime, .today, .thisWeek].contains(filter.uploadDate) {
            var f = filter
            f.uploadDate = .anytime
            result.append((filter.uploadDate.label, f))
        }
        if ![.any, .video].contains(filter.type) {
            var f = filter
            f.type = .any
            result.append((filter.type.label, f))
        }
        if filter.duration != .any {
            var f = filter
            f.duration = .any
            result.append((filter.duration.label, f))
        }
        return result
    }
    #else
    private var searchBar: some View {
        @Bindable var vm = vm
        return HStack(spacing: 8) {
            Image(systemName: AppSymbol.search)
                .foregroundStyle(.secondaryText)
            TextField("Search YouTube", text: $vm.query)
                .focused($isSearchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .accessibilityIdentifier("search.bar")
                #if os(iOS)
            .textInputAutocapitalization(.never)
                #endif
                .onSubmit {
                    vm.search()
                    isSearchFocused = false
                }
            if !vm.query.isEmpty {
                Button {
                    vm.query = ""
                } label: {
                    Image(systemName: AppSymbol.xmarkCircle)
                        .foregroundStyle(.secondaryText)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("search.clearButton")
            }
            Button {
                showFilterSheet = true
            } label: {
                Image(
                    systemName: vm.filter.isDefault
                        ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill"
                )
                .foregroundStyle(vm.filter.isDefault ? .secondary : Color.accentColor)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("search.filterButton")
        }
        .padding(10)
        .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
    #endif

    #if !os(iOS)
    // MARK: - Active filter chips (tvOS and native macOS; iOS uses quickFiltersRow)

    @ViewBuilder
    private var filterChipsRow: some View {
        if !vm.filter.isDefault {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if vm.filter.sortOrder != .relevance {
                        FilterChip(label: LocalizedStringKey(vm.filter.sortOrder.label)) {
                            var f = vm.filter
                            f.sortOrder = .relevance
                            vm.applyFilter(f)
                        }
                    }
                    if vm.filter.uploadDate != .anytime {
                        FilterChip(label: LocalizedStringKey(vm.filter.uploadDate.label)) {
                            var f = vm.filter
                            f.uploadDate = .anytime
                            vm.applyFilter(f)
                        }
                    }
                    if vm.filter.type != .any {
                        FilterChip(label: LocalizedStringKey(vm.filter.type.label)) {
                            var f = vm.filter
                            f.type = .any
                            vm.applyFilter(f)
                        }
                    }
                    if vm.filter.duration != .any {
                        FilterChip(label: LocalizedStringKey(vm.filter.duration.label)) {
                            var f = vm.filter
                            f.duration = .any
                            vm.applyFilter(f)
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 6)
            }
            Divider()
        }
    }
    #endif

    // MARK: - Results

    private var resultsView: some View {
        let hideShorts = store.settings.hideShorts
        let hideLiveShorts = store.settings.hideLiveShorts
        let hideVideoPremieres = store.settings.hideVideoPremieres
        let displayResults = vm.results
            .filter { !hideShorts || !$0.isShort }
            .filter { !hideLiveShorts || !($0.isLive && $0.isShort) }
            .filter { !hideVideoPremieres || !$0.isUpcoming }
        return ScrollView {
            if vm.isLoading && vm.results.isEmpty {
                ProgressView().frame(maxWidth: .infinity).padding()
            }
            VideoGridSection(
                videos: displayResults,
                onSelect: { video in
                    let captured = displayResults
                    Task { @MainActor in
                        await CurrentQueueStore.shared.replaceAll(with: captured)
                        let startIdx = captured.firstIndex(where: { $0.id == video.id }) ?? 0
                        let toPlay = await CurrentQueueStore.shared.videoAt(index: startIdx) ?? video
                        #if os(iOS)
                        playerRouter.open(video: toPlay, api: api)
                        #else
                        selectedVideo = toPlay
                        #endif
                    }
                },
                loadMore: vm.loadMore
            )
            if vm.isLoading && !vm.results.isEmpty {
                ProgressView().frame(maxWidth: .infinity).padding()
            }
        }
        .accessibilityIdentifier("search.results")
        #if os(iOS)
        // Scrolling dismisses the keyboard; no outer tap gesture, so it never competes with card taps (#7).
        .scrollDismissesKeyboard(.immediately)
        #endif
    }

    // MARK: - Suggestions list (history + recommended/live)

    private var suggestionsListView: some View {
        let suggestionsHeader = vm.query.isEmpty ? "Recommended" : "Suggestions"
        return List {
            // History section — only shown when there are matching entries
            if !vm.filteredHistory.isEmpty {
                Section(header: Text("Recent").font(.caption).foregroundStyle(.secondaryText)) {
                    ForEach(vm.filteredHistory) { entry in
                        #if os(iOS)
                        // Row and remove control are siblings, so each has its own target (remove: 44 pt).
                        HStack(spacing: 0) {
                            Button {
                                vm.query = entry.query
                                vm.search()
                                isSearchFocused = false
                            } label: {
                                HStack(spacing: AppMetrics.Spacing.medium) {
                                    Image(systemName: AppSymbol.clock)
                                        .foregroundStyle(AppColor.textSecondary)
                                        .frame(width: 20)
                                    Text(entry.query)
                                        .foregroundStyle(AppColor.textPrimary)
                                    Spacer(minLength: 0)
                                }
                                .frame(minHeight: AppMetrics.minTouchTarget)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("search.history.\(entry.query)")
                            Button {
                                vm.removeHistoryEntry(entry.query)
                            } label: {
                                Image(systemName: AppSymbol.xmark)
                                    .foregroundStyle(AppColor.textSecondary)
                                    .font(.caption)
                                    .frame(width: AppMetrics.minTouchTarget, height: AppMetrics.minTouchTarget)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(entry.query) from history")
                        }
                        #else
                        Button {
                            vm.query = entry.query
                            vm.search()
                            isSearchFocused = false
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "clock")
                                    .foregroundStyle(.secondaryText)
                                    .frame(width: 20)
                                Text(entry.query)
                                    .foregroundStyle(.primary)
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("search.history.\(entry.query)")
                        #endif
                    }
                    Button(role: .destructive) {
                        vm.clearHistory()
                    } label: {
                        Text("Clear History")
                            .font(.subheadline)
                            .frame(maxWidth: .infinity)
                            #if os(iOS)
                        .foregroundStyle(AppColor.destructive)
                        .frame(minHeight: AppMetrics.minTouchTarget)
                        .contentShape(Rectangle())
                            #endif
                    }
                    #if os(iOS)
                    // Plain style, like the other rows: a list-row button loses its tap to the list's
                    // dismiss-keyboard gesture while the field is focused.
                    .buttonStyle(.plain)
                    #endif
                    .accessibilityIdentifier("search.history.clearAll")
                }
            }

            // Suggestions / Recommended section (existing behaviour)
            Section(header: Text(suggestionsHeader).font(.caption).foregroundStyle(.secondaryText)) {
                ForEach(vm.suggestions, id: \.self) { suggestion in
                    #if os(iOS)
                    // The fill arrow is its own 44 pt control beside the row, not nested inside it (#7).
                    HStack(spacing: 0) {
                        Button {
                            vm.query = suggestion
                            vm.search()
                            isSearchFocused = false
                        } label: {
                            HStack(spacing: AppMetrics.Spacing.medium) {
                                Image(systemName: AppSymbol.search)
                                    .foregroundStyle(AppColor.textSecondary)
                                    .frame(width: 20)
                                Text(suggestion)
                                    .foregroundStyle(AppColor.textPrimary)
                                Spacer(minLength: 0)
                            }
                            .frame(minHeight: AppMetrics.minTouchTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("search.suggestion.\(suggestion)")
                        Button {
                            vm.query = suggestion
                        } label: {
                            Image(systemName: AppSymbol.fillSuggestion)
                                .foregroundStyle(AppColor.textSecondary)
                                .font(.caption)
                                .frame(width: AppMetrics.minTouchTarget, height: AppMetrics.minTouchTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Edit \(suggestion)")
                        .accessibilityHint("Puts the suggestion in the search field without searching")
                        .accessibilityIdentifier("search.suggestion.fill.\(suggestion)")
                    }
                    #else
                    Button {
                        vm.query = suggestion
                        vm.search()
                        isSearchFocused = false
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: AppSymbol.search)
                                .foregroundStyle(.secondaryText)
                                .frame(width: 20)
                            Text(suggestion)
                                .foregroundStyle(.primary)
                            Spacer()
                            Button {
                                vm.query = suggestion
                            } label: {
                                Image(systemName: "arrow.up.left")
                                    .foregroundStyle(.secondaryText)
                                    .font(.caption)
                            }
                            .buttonStyle(.plain)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    #endif
                }
            }
        }
        .listStyle(.plain)
        .accessibilityIdentifier("search.suggestionsContainer")
        // Tapping empty list space (outside a row) must dismiss the keyboard.
        // Task #202: the resultsView and noResultsView already had this gesture
        // but suggestionsListView (shown while keyboard is open) was missing it.
        // .contentShape(Rectangle()) makes the transparent empty space tappable.
        .contentShape(Rectangle())
        .onTapGesture { isSearchFocused = false }
    }

    private var placeholderView: some View {
        VStack(spacing: 16) {
            Image(systemName: AppSymbol.search)
                .font(.system(size: 60))
                .foregroundStyle(.secondaryText)
            Text("Search for videos, channels & playlists")
                .font(.headline)
                .foregroundStyle(.secondaryText)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private var noResultsView: some View {
        VStack(spacing: 16) {
            Image(systemName: AppSymbol.questionCircle)
                .font(.system(size: 60))
                .foregroundStyle(.secondaryText)
            Text("No results for \"\(vm.query)\"")
                .font(.headline)
                .foregroundStyle(.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
        #if os(iOS)
        .contentShape(Rectangle())
        .onTapGesture { isSearchFocused = false }
        #endif
    }
}

// MARK: - FilterChip

#if !os(iOS)
private struct FilterChip: View {
    let label: LocalizedStringKey
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.caption)
            Button(action: onRemove) {
                Image(systemName: AppSymbol.xmark)
                    .font(.caption2)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.tint.opacity(0.15), in: Capsule())
        .foregroundStyle(.tint)
    }
}
#endif

// MARK: - SearchChipLabel

/// Capsule label for Search chips: 32 pt visual height inside a 44 pt hit area, design-system chip colors (#7).
struct SearchChipLabel: View {
    let title: LocalizedStringKey
    let isSelected: Bool
    var removable = false

    /// Half the gap between the 32 pt capsule and the 44 pt hit area. Applied inside the capsule so large text
    /// keeps breathing room, and outside it so wrapped rows never touch.
    private static let inset = (AppMetrics.minTouchTarget - AppMetrics.chipHeight) / 2

    var body: some View {
        HStack(spacing: AppMetrics.Spacing.xSmall) {
            Text(title)
            if removable {
                Image(systemName: AppSymbol.xmark)
                    .font(.caption2.weight(.semibold))
                    .accessibilityHidden(true)
            }
        }
        .font(.subheadline.weight(.medium))
        .padding(.horizontal, 14)
        .padding(.vertical, Self.inset)
        .frame(minHeight: AppMetrics.chipHeight)
        .background(isSelected ? AppColor.chipSelected : AppColor.chipUnselected, in: Capsule())
        .foregroundStyle(isSelected ? AppColor.chipSelectedText : AppColor.chipUnselectedText)
        .padding(.vertical, Self.inset)
        .frame(minWidth: AppMetrics.minTouchTarget, minHeight: AppMetrics.minTouchTarget)
        .contentShape(Rectangle())
    }
}

// MARK: - ChipFlowLayout

/// Lays chips out left to right and wraps to a new line when the width runs out. `lineSpacing` defaults to 0
/// because each chip already sits in a 44 pt hit area around its 32 pt capsule, which leaves a visible gap.
struct ChipFlowLayout: Layout {
    var spacing: CGFloat = AppMetrics.chipGap
    var lineSpacing: CGFloat = 0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, maxWidth: proposal.width ?? .infinity)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(subviews, maxWidth: bounds.width) {
            for item in row.items {
                subviews[item.index].place(
                    at: CGPoint(x: bounds.minX + item.x, y: bounds.minY + row.y),
                    proposal: ProposedViewSize(item.size))
            }
        }
    }

    private struct Row {
        var y: CGFloat
        var height: CGFloat = 0
        var width: CGFloat = 0
        var items: [(index: Int, x: CGFloat, size: CGSize)] = []
    }

    private func arrange(_ subviews: Subviews, maxWidth: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row(y: 0)
        for index in subviews.indices {
            var size = subviews[index].sizeThatFits(.unspecified)
            if size.width > maxWidth {
                // Too wide for one line (large text): measure at the available width so the label wraps.
                size = subviews[index].sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
                size.width = min(size.width, maxWidth)
            }
            if !row.items.isEmpty, row.width + spacing + size.width > maxWidth {
                rows.append(row)
                row = Row(y: row.y + row.height + lineSpacing)
            }
            let x = row.items.isEmpty ? 0 : row.width + spacing
            row.items.append((index, x, size))
            row.width = x + size.width
            row.height = max(row.height, size.height)
        }
        if !row.items.isEmpty { rows.append(row) }
        return rows
    }
}

// MARK: - SearchFilterSheet

struct SearchFilterSheet: View {
    let current: SearchFilter
    let onApply: (SearchFilter) -> Void

    @State private var draft: SearchFilter
    @Environment(\.dismiss) private var dismiss

    init(current: SearchFilter, onApply: @escaping (SearchFilter) -> Void) {
        self.current = current
        self.onApply = onApply
        _draft = State(initialValue: current)
    }

    var body: some View {
        NavigationStack {
            #if os(iOS)
            chipForm
            #else
            pickerForm
            #endif
        }
        #if os(iOS)
        // Full height so every group shows at standard text sizes; larger sizes scroll the form (#7).
        .presentationDetents([.large])
        #else
        .presentationDetents([.medium, .large])
        #endif
        .accessibilityIdentifier("search.filterSheet")
    }

    #if os(iOS)
    // MARK: iOS: chip groups

    /// Each group is a wrap of option chips. Reset clears the draft inside the form; Apply commits and is enabled
    /// only when the draft differs from the applied filter; Cancel or swiping the sheet away discards the draft.
    private var chipForm: some View {
        Form {
            optionGroup(
                Text("Sort by"), key: "sort", options: SearchFilter.SortOrder.allCases, selection: $draft.sortOrder)
            optionGroup(
                Text("Upload date"), key: "uploadDate", options: SearchFilter.UploadDate.allCases,
                selection: $draft.uploadDate)
            optionGroup(
                Text(String(localized: "search.filter.type", bundle: .module)), key: "type",
                options: SearchFilter.VideoType.allCases, selection: $draft.type)
            optionGroup(
                Text("Duration"), key: "duration", options: SearchFilter.Duration.allCases,
                selection: $draft.duration)
            Section {
                Button("Reset filters", role: .destructive) { draft = .default }
                    .disabled(draft.isDefault)
                    .frame(minHeight: AppMetrics.minTouchTarget)
                    .accessibilityIdentifier("search.filter.reset")
            }
        }
        // Compact spacing keeps every group and Reset on screen at standard text sizes (#7).
        .listSectionSpacing(.compact)
        .navigationTitle("Search filters")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Apply") {
                    onApply(draft)
                    dismiss()
                }
                .disabled(draft == current)
                .accessibilityIdentifier("search.filter.apply")
            }
        }
    }

    private func optionGroup<Option: SearchFilterOption>(
        _ title: Text, key: String, options: [Option], selection: Binding<Option>
    ) -> some View {
        Section {
            ChipFlowLayout {
                ForEach(options, id: \.self) { option in
                    let selected = selection.wrappedValue == option
                    Button {
                        selection.wrappedValue = option
                    } label: {
                        SearchChipLabel(title: LocalizedStringKey(option.label), isSelected: selected)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("search.filter.\(key).\(option.rawValue)")
                }
            }
        } header: {
            title.foregroundStyle(AppColor.textSecondary)
        }
    }
    #else
    // MARK: tvOS and native macOS: inline pickers (unchanged)

    private var pickerForm: some View {
        Form {
            Section("Sort by") {
                Picker("Sort", selection: $draft.sortOrder) {
                    ForEach(SearchFilter.SortOrder.allCases, id: \.self) { order in
                        Text(LocalizedStringKey(order.label)).tag(order)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }

            Section("Upload date") {
                Picker("Upload date", selection: $draft.uploadDate) {
                    ForEach(SearchFilter.UploadDate.allCases, id: \.self) { date in
                        Text(LocalizedStringKey(date.label)).tag(date)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }

            Section(String(localized: "search.filter.type", bundle: .module)) {
                Picker(String(localized: "search.filter.type", bundle: .module), selection: $draft.type) {
                    ForEach(SearchFilter.VideoType.allCases, id: \.self) { type in
                        Text(LocalizedStringKey(type.label)).tag(type)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }

            Section("Duration") {
                Picker("Duration", selection: $draft.duration) {
                    ForEach(SearchFilter.Duration.allCases, id: \.self) { dur in
                        Text(LocalizedStringKey(dur.label)).tag(dur)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
        }
        .navigationTitle("Search filters")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Apply") {
                    onApply(draft)
                    dismiss()
                }
            }
        }
    }
    #endif
}

/// The option enums of `SearchFilter`, for the chip groups.
protocol SearchFilterOption: Hashable, RawRepresentable where RawValue == Int {
    var label: String { get }
}

extension SearchFilter.SortOrder: SearchFilterOption {}
extension SearchFilter.UploadDate: SearchFilterOption {}
extension SearchFilter.VideoType: SearchFilterOption {}
extension SearchFilter.Duration: SearchFilterOption {}
