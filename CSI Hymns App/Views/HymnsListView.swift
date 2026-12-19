import SwiftUI
import Observation
import UIKit

/// View model driving the search queries, sorting preferences, and list rendering of Hymns.
@Observable
public final class HymnsListViewModel {
    public var searchQuery = ""
    public var selectedOrder: OrderMode = .number
    public var hymns: [Hymn] = [] {
        didSet { prepareSearchIndex() }
    }
    /// Prepared once per song list, in the background, so searching while someone speaks stays instant.
    @ObservationIgnored private var searchIndex: HymnSearchIndex?
    @ObservationIgnored private var searchIndexTask: Task<Void, Never>?
    @ObservationIgnored private var songListVersion = 0
    public var isLoading = false
    public enum AppSection {
        case hymns
        case keerthanes
        case mt
    }
    
    public var section: AppSection
    
    public enum OrderMode: String, CaseIterable, Identifiable {
        case number = "Number"
        case meter = "Meter"
        case alphabetical = "Order"
        public var id: String { self.rawValue }
    }
    
    public var availableOrderModes: [OrderMode] {
        if section == .keerthanes {
            return [.number, .alphabetical]
        } else {
            return [.number, .meter]
        }
    }
    
    public init(section: AppSection = .hymns) {
        self.section = section
        Task {
            await loadSongs()
        }
    }
    
    /// Asynchronously fetches songs from remote GitHub JSON endpoints with local cache persistence.
    public func loadSongs() async {
        await MainActor.run {
            self.isLoading = true
        }
        
        let fileManager = FileManager.default
        let cacheDirectory = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let cacheFileName: String
        switch section {
        case .keerthanes: cacheFileName = "keerthane_data_cache.json"
        case .mt: cacheFileName = "mangalore_data_cache.json"
        case .hymns: cacheFileName = "hymn_data_cache.json"
        }
        let cacheFileUrl = cacheDirectory.appendingPathComponent(cacheFileName)
        
        // 1. Prioritize local cache for instant load
        if fileManager.fileExists(atPath: cacheFileUrl.path),
           let cachedData = try? Data(contentsOf: cacheFileUrl) {
            do {
                let decoded = try JSONDecoder().decode([Hymn].self, from: cachedData)
                let typeStr: String
                switch section {
                case .keerthanes: typeStr = "keerthane"
                case .mt: typeStr = "mt"
                case .hymns: typeStr = "hymn"
                }
                let mapped = decoded.map { hymn in
                    var u = hymn
                    u.type = typeStr
                    return u
                }
                await MainActor.run {
                    self.hymns = mapped
                    self.isLoading = false
                }
                print("HymnsListViewModel: Loaded songs from offline cache.")
                return
            } catch {
                print("HymnsListViewModel: Offline cache JSON decoding failed: \(error)")
            }
        }
        
        // 2. Fallback to bundled assets (no network delays)
        let assetName: String
        switch section {
        case .keerthanes: assetName = "keerthane_data"
        case .mt: assetName = "mangalore_hymns_data"
        case .hymns: assetName = "hymns_data"
        }
        
        if let asset = NSDataAsset(name: assetName) {
            do {
                let decoded = try JSONDecoder().decode([Hymn].self, from: asset.data)
                let typeStr: String
                switch section {
                case .keerthanes: typeStr = "keerthane"
                case .mt: typeStr = "mt"
                case .hymns: typeStr = "hymn"
                }
                let mapped = decoded.map { hymn in
                    var u = hymn
                    u.type = typeStr
                    return u
                }
                await MainActor.run {
                    self.hymns = mapped
                    self.isLoading = false
                }
                print("HymnsListViewModel: Loaded songs from bundled NSDataAsset '\(assetName)'.")
                return
            } catch {
                print("HymnsListViewModel: Bundled asset JSON decoding failed: \(error)")
            }
        }
        
        // 3. Remote fallback only if cache and bundles are unavailable
        let urlString: String
        switch section {
        case .keerthanes:
            urlString = "https://raw.githubusercontent.com/Reynold29/csi-hymns-vault/main/keerthane_data.json"
        case .mt:
            urlString = "https://raw.githubusercontent.com/Reynold29/csi-hymns-vault/main/mangalore_hymns_data.json"
        case .hymns:
            urlString = "https://raw.githubusercontent.com/Reynold29/csi-hymns-vault/main/hymns_data.json"
        }
        
        guard let url = URL(string: urlString) else {
            await MainActor.run {
                self.hymns = []
                self.isLoading = false
            }
            return
        }
        
        do {
            let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url))
            if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 {
                let decoded = try JSONDecoder().decode([Hymn].self, from: data)
                let typeStr: String
                switch section {
                case .keerthanes: typeStr = "keerthane"
                case .mt: typeStr = "mt"
                case .hymns: typeStr = "hymn"
                }
                let mapped = decoded.map { hymn in
                    var u = hymn
                    u.type = typeStr
                    return u
                }
                
                try? data.write(to: cacheFileUrl)
                
                await MainActor.run {
                    self.hymns = mapped
                    self.isLoading = false
                }
                print("HymnsListViewModel: Successfully fetched and cached remote songs from GitHub.")
                return
            }
        } catch {
            print("HymnsListViewModel: Remote fallback failed: \(error)")
        }
        
        await MainActor.run {
            self.hymns = []
            self.isLoading = false
        }
    }
    
    /// Auto-refreshes lyrics from GitHub if last update was more than 3 days ago (Flutter parity).
    public func checkAndUpdateOnOpenIfNeeded() async {
        let key: String
        switch section {
        case .keerthanes: key = "last_keerthane_update"
        case .mt: key = "last_mt_update"
        case .hymns: key = "last_lyrics_update"
        }
        let last = UserDefaults.standard.object(forKey: key) as? TimeInterval ?? 0
        let interval: TimeInterval = 3 * 24 * 60 * 60
        guard Date().timeIntervalSince1970 - last >= interval else { return }
        if await refreshSongs() {
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: key)
        }
    }
    
    /// Forces a remote refresh from the GitHub repository, updating the local cache.
    /// Returns true if successful.
    public func refreshSongs() async -> Bool {
        let urlString: String
        switch section {
        case .keerthanes:
            urlString = "https://raw.githubusercontent.com/Reynold29/csi-hymns-vault/main/keerthane_data.json"
        case .mt:
            urlString = "https://raw.githubusercontent.com/Reynold29/csi-hymns-vault/main/mangalore_hymns_data.json"
        case .hymns:
            urlString = "https://raw.githubusercontent.com/Reynold29/csi-hymns-vault/main/hymns_data.json"
        }
        
        guard let url = URL(string: urlString) else { return false }
        
        let fileManager = FileManager.default
        let cacheDirectory = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let cacheFileName: String
        switch section {
        case .keerthanes: cacheFileName = "keerthane_data_cache.json"
        case .mt: cacheFileName = "mangalore_data_cache.json"
        case .hymns: cacheFileName = "hymn_data_cache.json"
        }
        let cacheFileUrl = cacheDirectory.appendingPathComponent(cacheFileName)
        
        do {
            let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url))
            if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 {
                let decoded = try JSONDecoder().decode([Hymn].self, from: data)
                let typeStr: String
            switch section {
            case .keerthanes: typeStr = "keerthane"
            case .mt: typeStr = "mt"
            case .hymns: typeStr = "hymn"
            }
                let mapped = decoded.map { hymn in
                    var u = hymn
                    u.type = typeStr
                    return u
                }
                
                // Persist cache locally
                try? data.write(to: cacheFileUrl)
                
                await MainActor.run {
                    self.hymns = mapped
                }
                return true
            }
        } catch {
            print("HymnsListViewModel: Remote refresh failed: \(error)")
        }
        return false
    }
    
    /// Filters and sorts hymns based on user selections.
    public var filteredHymns: [Hymn] {
        // A search shows the best matches first, whatever the chosen order.
        if let ranked = currentSearchIndex().search(searchQuery) {
            return ranked
        }
        let results = hymns
        
        switch selectedOrder {
        case .number:
            return results.sorted { $0.number < $1.number }
        case .meter:
            return results.sorted { $0.signature < $1.signature }
        case .alphabetical:
            return results.sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
        }
    }
    
    private func prepareSearchIndex() {
        searchIndex = nil
        songListVersion += 1
        let version = songListVersion
        let songs = hymns
        searchIndexTask?.cancel()
        searchIndexTask = Task { [weak self] in
            let index = await Task.detached(priority: .userInitiated) { HymnSearchIndex(hymns: songs) }.value
            guard let self, !Task.isCancelled, self.songListVersion == version else { return }
            self.searchIndex = index
        }
    }
    
    /// The prepared index, or one built now if a search comes before the background one is done.
    private func currentSearchIndex() -> HymnSearchIndex {
        if let searchIndex { return searchIndex }
        let index = HymnSearchIndex(hymns: hymns)
        searchIndex = index
        return index
    }
    
    /// Groups hymns by their time signature meter keys, splitting multi-meter signatures.
    public var groupedHymns: [String: [Hymn]] {
        var groups = [String: [Hymn]]()
        
        for hymn in filteredHymns {
            let parts = hymn.signature
                .components(separatedBy: " / ")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            
            let realMeters = parts.filter { !isTuneReference($0) }
            let groupKeys = !realMeters.isEmpty ? realMeters : [hymn.signature.isEmpty ? "No Meter" : hymn.signature]
            
            for key in groupKeys {
                groups[key, default: []].append(hymn)
            }
        }
        
        return groups
    }
    
    private func isTuneReference(_ part: String) -> Bool {
        let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("(") && trimmed.hasSuffix(")") {
            return true
        }
        
        // Match standard tune indices like 'Mang.T.B.' or 'M.T.' followed by digits
        let pattern = "^(Mang\\.T\\.B\\.|M\\.T\\.)\\d"
        if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
            let range = NSRange(location: 0, length: trimmed.utf16.count)
            if regex.firstMatch(in: trimmed, options: [], range: range) != nil {
                return true
            }
        }
        
        return false
    }
    
    private func loadMockHymns() {
        self.hymns = []
    }
}

/// A premium, glassmorphic view rendering the list of hymns, search filters, and sorting.
public struct HymnsListView: View {
    /// Read once when the screen opens: while it animates away after "Home" the section is
    /// already cleared, and a live check would swap the toolbar mid-animation and jolt the list.
    @State private var showsHomeButton = AppNavigationService.shared.activeSection != nil
    @Binding var selectedTab: Int
    @State private var theme = ThemeManager.shared
    @State private var viewModel: HymnsListViewModel
    @State private var isShowingJumpSheet = false
    @Environment(\.colorScheme) private var colorScheme
    private var festive: Bool { ChristmasModeService.shared.isChristmasTime }
    private var palette: FestivePalette { .forScheme(colorScheme) }
    
    // Remote refresh alerts and HUD state
    @State private var isShowingRefreshConfirmAlert = false
    @State private var isRefreshingSongs = false
    @State private var isShowingSuccessAlert = false
    @State private var isShowingErrorAlert = false
    
    enum RefreshStatus {
        case idle
        case syncing
        case success
        case error
    }
    
    @State private var refreshStatus: RefreshStatus = .idle
    
    private let title: String
    
    private var maxTab: Int {
        ChristmasModeService.shared.isChristmasTime ? 3 : 4
    }
    
    public init(title: String = "CSI Hymns", section: HymnsListViewModel.AppSection = .hymns, selectedTab: Binding<Int>) {
        self.title = title
        self._selectedTab = selectedTab
        self._viewModel = State(initialValue: HymnsListViewModel(section: section))
    }
    
    public var body: some View {
        NavigationStack {
            ScrollViewReader { scrollProxy in
                GeometryReader { geometry in
                    let isLandscape = geometry.size.width > geometry.size.height
                    
                    ZStack {
                        // Deep gradient background conforming to dynamic aesthetics
                        (festive ? Color.clear : theme.backgroundColor)
                            .ignoresSafeArea()
                        
                        if !festive, theme.activeTheme != .amoled {
                            theme.backgroundGradient
                                .ignoresSafeArea()
                        }
                        
                        Group {
                            if isLandscape {
                                HStack(alignment: .top, spacing: 20) {
                                    // Left Column: Search & Filters
                                    VStack(spacing: 16) {
                                        customSearchBar
                                        
                                        ScrollView(showsIndicators: false) {
                                            filterChipsRowLandscape
                                                .padding(.bottom, 16)
                                        }
                                    }
                                    .frame(width: 240)
                                    
                                    // Right Column: Scrollable List of Hymns
                                    VStack(spacing: 0) {
                                        if viewModel.isLoading {
                                            ProgressView()
                                                .tint(theme.textPrimary)
                                                .frame(maxHeight: .infinity)
                                        } else {
                                            hymnsScrollView(scrollProxy: scrollProxy)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                }
                                .padding(.horizontal)
                                .frame(maxWidth: 800)
                            } else {
                                VStack(spacing: 16) {
                                    // Custom Glass Search Container
                                    customSearchBar
                                    
                                    // Filters & Sorting Chips
                                    filterChipsRow
                                    
                                    if viewModel.isLoading {
                                        ProgressView()
                                            .tint(theme.textPrimary)
                                            .frame(maxHeight: .infinity)
                                    } else {
                                        hymnsScrollView(scrollProxy: scrollProxy)
                                    }
                                }
                                .padding(.horizontal)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                        
                        // Glassmorphic forced non-blocking top HUD status toast
                        toastHUDView
                    }
                    .festiveFrameIf(festive)
                }
                .ignoresSafeArea(.keyboard, edges: .bottom)
                .seasonTopStrip()
                .seasonToolbarBadge()
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .csiGlassNavigationBar(theme: theme)
                .toolbar {
                    if festive {
                        ToolbarItem(placement: .principal) {
                            HStack(spacing: 6) {
                                Image(systemName: "star.fill").font(.system(size: 13)).foregroundStyle(palette.gold)
                                Text(title).font(.festiveSerif(19, weight: .semibold)).foregroundStyle(palette.ink)
                            }
                        }
                    }
                    ToolbarItem(placement: .topBarLeading) {
                        HStack(spacing: 12) {
                            if showsHomeButton {
                                Button {
                                    BookNavigation.goHome()
                                } label: {
                                    HStack(spacing: 3) {
                                        Image(systemName: "chevron.left")
                                            .font(.system(size: 14, weight: .bold))
                                        Text("Home")
                                            .font(.system(size: 15, weight: .bold))
                                    }
                                    .foregroundColor(theme.textPrimary)
                                }
                            } else {
                                NavigationLink(destination: SettingsView()) {
                                    Image(systemName: "gearshape")
                                        .foregroundColor(theme.textPrimary)
                                }
                            }
                        }
                    }
                    
                    ToolbarItem(placement: .topBarTrailing) {
                        HStack(spacing: 14) {
                            NavigationLink(destination: RecentSongsView()) {
                                Image(systemName: "clock")
                                    .foregroundColor(theme.textPrimary)
                            }
                            
                            if viewModel.selectedOrder == .meter {
                                Button {
                                    isShowingJumpSheet = true
                                } label: {
                                    Image(systemName: "list.bullet.indent")
                                        .foregroundColor(theme.textPrimary)
                                }
                            }
                        }
                    }
                }
                .sheet(isPresented: $isShowingJumpSheet) {
                    jumpToMeterSheet(scrollProxy: scrollProxy)
                }
                .festiveAlert("Refresh lyrics?", isPresented: $isShowingRefreshConfirmAlert,
                              message: "We'll fetch any updated and corrected lyrics from the cloud.",
                              buttons: [.cancel(), .normal("Refresh") { Task { await performManualRefresh() } }])
            }
        }
        .task {
            await viewModel.checkAndUpdateOnOpenIfNeeded()
        }
    }
    
    private func performManualRefresh() async {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            isRefreshingSongs = true
            refreshStatus = .syncing
        }
        
        let success = await viewModel.refreshSongs()
        
        let generator = UINotificationFeedbackGenerator()
        if success {
            generator.notificationOccurred(.success)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                refreshStatus = .success
                isRefreshingSongs = false
            }
        } else {
            generator.notificationOccurred(.error)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                refreshStatus = .error
                isRefreshingSongs = false
            }
        }
        
        // Auto-dismiss HUD after 2.5 seconds
        try? await Task.sleep(for: .seconds(2.5))
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            refreshStatus = .idle
        }
    }
    
    // MARK: - Subviews
    
    private var customSearchBar: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundColor(theme.textSecondary)
            
            TextField("Number, title, meter or lyrics", text: $viewModel.searchQuery)
                .foregroundColor(theme.textPrimary)
                .accentColor(theme.textPrimary)
                .textInputAutocapitalization(.never)
            
            if !viewModel.searchQuery.isEmpty {
                Button {
                    viewModel.searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(theme.textSecondary)
                }
            }
            
            VoiceSearchButton(text: $viewModel.searchQuery, tint: theme.textSecondary)
        }
        .padding(12)
        .modifier(SearchGlass(festive: festive))
    }
    
    private var filterChipsRow: some View {
        HStack(alignment: .center) {
            HStack(spacing: 10) {
                ForEach(viewModel.availableOrderModes) { mode in
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            viewModel.selectedOrder = mode
                        }
                    } label: {
                        Text(mode.rawValue)
                            .font(.system(size: 14, weight: .semibold))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(viewModel.selectedOrder == mode ? theme.textPrimary.opacity(0.12) : theme.surfaceColor)
                                    .overlay(
                                        Capsule()
                                            .stroke(viewModel.selectedOrder == mode ? theme.textPrimary.opacity(0.3) : theme.strokeColor, lineWidth: 1)
                                    )
                            )
                            .foregroundColor(theme.textPrimary)
                    }
                }
            }
            
            Spacer()
            
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                isShowingRefreshConfirmAlert = true
            } label: {
                HStack(spacing: 6) {
                    if isRefreshingSongs {
                        ProgressView()
                            .tint(theme.textPrimary)
                            .scaleEffect(0.8)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(theme.textPrimary)
                    }
                    Text(isRefreshingSongs ? "Syncing..." : "Refresh")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(theme.textPrimary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(theme.surfaceColor)
                        .overlay(
                            Capsule()
                                .stroke(theme.strokeColor, lineWidth: 1)
                        )
                )
            }
            .disabled(isRefreshingSongs)
        }
        .padding(.vertical, 4)
    }
    
    private var filterChipsRowLandscape: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sort Order")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(theme.textSecondary)
                .padding(.leading, 4)
            
            ForEach(viewModel.availableOrderModes) { mode in
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        viewModel.selectedOrder = mode
                    }
                } label: {
                    Text(mode.rawValue)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(theme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(viewModel.selectedOrder == mode ? theme.textPrimary.opacity(0.12) : theme.surfaceColor)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(viewModel.selectedOrder == mode ? theme.textPrimary.opacity(0.3) : theme.strokeColor, lineWidth: 1)
                                )
                        )
                }
            }
            
            Divider().background(theme.strokeColor).padding(.vertical, 8)
            
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                isShowingRefreshConfirmAlert = true
            } label: {
                HStack(spacing: 6) {
                    if isRefreshingSongs {
                        ProgressView()
                            .tint(theme.textPrimary)
                            .scaleEffect(0.8)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(theme.textPrimary)
                    }
                    Text(isRefreshingSongs ? "Syncing..." : "Sync Lyrics")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(theme.textPrimary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(theme.surfaceColor)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(theme.strokeColor, lineWidth: 1)
                        )
                )
            }
            .disabled(isRefreshingSongs)
        }
    }
    
    private func hymnsScrollView(scrollProxy: ScrollViewProxy) -> some View {
        ScrollView {
            LazyVStack(spacing: 12, pinnedViews: [.sectionHeaders]) {
                if viewModel.selectedOrder == .meter {
                    // Render Meter sections
                    ForEach(viewModel.groupedHymns.keys.sorted(), id: \.self) { meter in
                        Section(header: meterHeader(meter)) {
                            ForEach(viewModel.groupedHymns[meter] ?? []) { hymn in
                                hymnCell(hymn)
                            }
                        }
                        .id(meter)
                    }
                } else {
                    // Standard Number list
                    ForEach(viewModel.filteredHymns) { hymn in
                        hymnCell(hymn)
                    }
                }
            }
            .padding(.bottom, 24)
        }
        .swipeToNavigate(selectedTab: $selectedTab, maxTab: maxTab)
    }
    
    private func meterHeader(_ meter: String) -> some View {
        Text(meter)
            .font(.system(size: 16, weight: .bold))
            .foregroundColor(theme.textPrimary)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(theme.secondaryBackgroundColor.opacity(0.95))
                    .overlay(Capsule().stroke(theme.strokeColor, lineWidth: 1))
            )
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    private func formattedSignature(_ signature: String) -> String {
        signature
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
    
    @ViewBuilder
    private func hymnCell(_ hymn: Hymn) -> some View {
        if festive { festiveHymnCell(hymn) } else { classicHymnCell(hymn) }
    }
    
    /// Christmas row: frosted glass with a snow cap that follows the corners, a badge, a serif
    /// title and a gold signature label.
    private func festiveHymnCell(_ hymn: Hymn) -> some View {
        let symbol: String
        switch viewModel.section {
        case .hymns: symbol = "music.note"
        case .keerthanes: symbol = "star.fill"
        case .mt: symbol = "snowflake"
        }
        return NavigationLink(destination: HymnDetailView(hymn: hymn)) {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    Circle().fill(palette.gold.opacity(0.16)).frame(width: 44, height: 44)
                    Circle().strokeBorder(palette.gold.opacity(0.55), lineWidth: 1).frame(width: 44, height: 44)
                    Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(palette.gold)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(hymn.number). \(hymn.title)")
                        .font(.festiveSerif(17, weight: .medium))
                        .foregroundStyle(palette.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    if !hymn.signature.isEmpty {
                        Text((hymn.type == "mt" ? "M.T. " : "") + formattedSignature(hymn.signature).replacingOccurrences(of: "\n", with: " · "))
                            .font(.system(size: 11, weight: .bold))
                            .tracking(0.8)
                            .textCase(.uppercase)
                            .foregroundStyle(palette.gold)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(palette.inkMuted)
            }
            .padding(14)
            .festiveGlass(cornerRadius: 18)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(FestivePressStyle())
        .padding(.top, 5) // room for the snow cap above the card
    }
    
    private func classicHymnCell(_ hymn: Hymn) -> some View {
        NavigationLink(destination: HymnDetailView(hymn: hymn)) { // detail view
            HStack(alignment: .top, spacing: 16) {
                // Premium hierarchical song category notation icon
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(theme.accentColor.opacity(0.12))
                        .frame(width: 46, height: 46)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(theme.accentColor.opacity(0.25), lineWidth: 1))
                    
                    Image(viewModel.section == .keerthanes ? "keerthane" : "hymn")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 32, height: 32)
                }
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(hymn.number): \(hymn.title)")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(theme.textPrimary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    
                    if !hymn.signature.isEmpty {
                        let text = hymn.type == "mt" ? "M.T. \(hymn.signature)" : formattedSignature(hymn.signature)
                        Text(text)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(theme.textSecondary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(
                                Capsule().fill(theme.surfaceColor)
                            )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(theme.textSecondary.opacity(0.7))
                    .padding(.top, 3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .csiGlassCard(cornerRadius: 16)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
    
    private func jumpToMeterSheet(scrollProxy: ScrollViewProxy) -> some View {
        NavigationStack {
            List(viewModel.groupedHymns.keys.sorted(), id: \.self) { meter in
                Button {
                    isShowingJumpSheet = false
                    withAnimation(.easeInOut(duration: 0.45)) {
                        scrollProxy.scrollTo(meter, anchor: .top)
                    }
                } label: {
                    HStack {
                        Text(meter)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(theme.textPrimary)
                        Spacer()
                        Text("\(viewModel.groupedHymns[meter]?.count ?? 0) songs")
                            .font(.system(size: 13))
                            .foregroundColor(theme.textSecondary)
                    }
                }
                .listRowBackground(theme.cardBackground)
            }
            .navigationTitle("Jump to Meter")
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .background(theme.backgroundColor)
            .toolbarColorScheme(theme.colorScheme, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        isShowingJumpSheet = false
                    }
                    .foregroundColor(theme.textPrimary)
                }
            }
        }
    }
    
    private var toastHUDView: some View {
        Group {
            if refreshStatus != .idle {
                VStack {
                    HStack(spacing: 12) {
                        switch refreshStatus {
                        case .syncing:
                            ProgressView()
                                .tint(theme.accentColor)
                                .scaleEffect(0.9)
                            Text("Syncing latest lyrics...")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(theme.textPrimary)
                        case .success:
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 16))
                                .foregroundColor(.green)
                            Text("Lyrics updated! ✨")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(theme.textPrimary)
                        case .error:
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 16))
                                .foregroundColor(.red)
                            Text("Sync failed. Using cache.")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(theme.textPrimary)
                        case .idle:
                            EmptyView()
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .csiGlassCard(cornerRadius: 999)
                    .shadow(color: Color.black.opacity(0.15), radius: 8, y: 4)
                    .padding(.top, 16)
                    
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .ignoresSafeArea(edges: .bottom)
            }
        }
    }
}


/// Glass search field: festive (with a snow cap) at Christmas, the regular card otherwise.
private struct SearchGlass: ViewModifier {
    let festive: Bool
    func body(content: Content) -> some View {
        if festive { content.festiveGlass(cornerRadius: 16, high: true).padding(.top, 5) }
        else { content.csiGlassCard(cornerRadius: 16) }
    }
}

extension View {
    /// Applies the Christmas night frame (side string-lights, bottom drift) when `on`.
    @ViewBuilder func festiveFrameIf(_ on: Bool) -> some View {
        if on { festiveReaderFrame() } else { self }
    }
}
