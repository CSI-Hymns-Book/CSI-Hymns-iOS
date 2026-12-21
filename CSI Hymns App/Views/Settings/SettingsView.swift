import SwiftUI

/// A premium, glassmorphic settings panel with native configurations.
public struct SettingsView: View {
    @State private var theme = ThemeManager.shared
    @State private var supabase = SupabaseService.instance
    @State private var christmas = ChristmasModeService.shared
    @State private var festive = FestiveAmbience.shared
    @State private var pageFlipVisibility = PageFlipVisibilityService.shared
    @State private var appConfig = AppConfigService.shared
    @State private var isShowingDeleteAlert = false
    @State private var isDeletingAccount = false
    @State private var isShowingClearCacheAlert = false
    @State private var isShowingClearHistoryAlert = false
    @State private var isClearing = false
    @State private var updateInfo: AppStoreUpdateService.UpdateInfo?
    @State private var showUpToDateAlert = false
    
    // Core Preferences saved reactively via AppStorage
    @AppStorage("use_page_swipe_physics") private var usePageSwipe = true
    @AppStorage("enable_haptic_feedback") private var enableHaptics = true
    @AppStorage("midiInstrumentId") private var midiInstrumentId = MidiInstruments.defaultProgramId
    
    @State private var showAdminControls = false
    @State private var showAdminEntry = false
    @State private var season = SeasonService.shared
    @Environment(\.seasonDay) private var seasonDay
    
    public init() {}
    
    public var body: some View {
        ZStack {
            // Adaptive theme background
            theme.backgroundColor
                .ignoresSafeArea()
            
            if theme.activeTheme != .amoled {
                theme.backgroundGradient
                    .ignoresSafeArea()
            }
            
            List {
                // Season header (iOS stand-in for the Android drawer header); only while a season is themed.
                if seasonDay != nil {
                    Section { SeasonDrawerHeader() }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                
                // Profile Header card
                Section {
                    profileCard
                    if supabase.isAuthenticated {
                        NavigationLink(destination: ProfileEditView()) {
                            settingsRowLabel(title: "Profile", subtitle: "Name, download your information, deactivate account", iconName: "person.crop.circle")
                        }
                    }
                }
                .listRowBackground(theme.cardBackground)
                
                // Redesigned Theme Cards selector
                Section(header: Text("App Theme").foregroundColor(theme.textSecondary)) {
                    themeRedesignedPicker
                }
                .listRowBackground(Color.clear)
                
                // Redesigned Global Accent Swatches selector
                Section(header: Text("App Accent Color").foregroundColor(theme.textSecondary)) {
                    accentColorPicker
                }
                .listRowBackground(Color.clear)
                
                // App Preferences Toggles
                Section(header: Text("Appearance & Interaction").foregroundColor(theme.textSecondary)) {
                    if pageFlipVisibility.isVisible {
                        Toggle(isOn: $usePageSwipe) {
                            settingsRowLabel(title: "Page Swipe Transitions", subtitle: "Use swipable lyric sheets", iconName: "book.pages")
                        }
                        .tint(theme.accentColor)
                    }
                    
                    Toggle(isOn: $enableHaptics) {
                        settingsRowLabel(title: "Tactile Haptics", subtitle: "Dynamic vibration feedback", iconName: "waveform")
                    }
                    .tint(theme.accentColor)
                    
                    Toggle(isOn: christmasBinding) {
                        settingsRowLabel(title: "Christmas Mode", subtitle: "Enable festive theme and Christmas carols", iconName: "snowflake")
                    }
                    .tint(theme.accentColor)
                    
                    if christmas.isChristmasTime {
                        Picker(selection: effectsBinding) {
                            Text("Off").tag(FestiveEffectsLevel.off)
                            Text("Gentle").tag(FestiveEffectsLevel.gentle)
                        } label: {
                            settingsRowLabel(title: "Snow & effects", subtitle: "Falling snow, tilt and shake", iconName: "cloud.snow")
                        }
                        Toggle(isOn: eggsBinding) {
                            settingsRowLabel(title: "Easter eggs", subtitle: "\(festive.foundSecrets.count) of \(FestiveSecret.allCases.count) found", iconName: "gift")
                        }
                        .tint(theme.accentColor)
                    }
                    
                    seasonRows
                    
                    Picker(
                        selection: $midiInstrumentId,
                        label: settingsRowLabel(
                            title: "MIDI Instrument",
                            subtitle: MidiInstruments.name(for: midiInstrumentId),
                            iconName: "pianokeys"
                        )
                    ) {
                        ForEach(MidiInstruments.all, id: \.program) { item in
                            Text(item.name).tag(item.program)
                        }
                    }
                    .pickerStyle(.navigationLink)
                    .onChange(of: midiInstrumentId) { _, newValue in
                        MidiPlaybackEngine.shared.updateGlobalInstrument(to: newValue)
                    }
                }
                .listRowBackground(theme.cardBackground)
                
                if appConfig.paymentsEnabled {
                    Section(header: Text("Support").foregroundColor(theme.textSecondary)) {
                        NavigationLink(destination: DonationView()) {
                            settingsRowLabel(
                                title: "Support the Project",
                                subtitle: "Help cover server costs & keep CSI Hymns ad-free",
                                iconName: "heart.fill"
                            )
                        }
                    }
                    .listRowBackground(theme.cardBackground)
                }
                
                Section(header: Text("Privacy").foregroundColor(theme.textSecondary)) {
                    NavigationLink(destination: PrivacyCentreView()) {
                        settingsRowLabel(title: "Privacy Centre", subtitle: "Policy, terms, consent, and your rights", iconName: "hand.raised")
                    }
                    NavigationLink(destination: LegalDocumentView(kind: .privacy)) {
                        settingsRowLabel(title: "Privacy Policy", subtitle: "How we process personal data", iconName: "lock.shield")
                    }
                    NavigationLink(destination: LegalDocumentView(kind: .terms)) {
                        settingsRowLabel(title: "Terms of Use", subtitle: "Licence and acceptable use", iconName: "doc.text")
                    }
                }
                .listRowBackground(theme.cardBackground)
                
                // Support & Issue Logs
                Section(header: Text("Support & Data").foregroundColor(theme.textSecondary)) {
                    NavigationLink(destination: TicketsListView()) {
                        settingsRowLabel(title: "Reported Issues Log", subtitle: "Track lyric corrections status", iconName: "exclamationmark.bubble")
                    }
                    
                    if showAdminEntry {
                        NavigationLink(destination: AdminControlsView()) {
                            settingsRowLabel(title: "Admin Controls Panel", subtitle: "Lyrics, announcements, and configuration", iconName: "lock.shield")
                        }
                    }
                    
                    Button {
                        isShowingClearCacheAlert = true
                        let generator = UIImpactFeedbackGenerator(style: .medium)
                        generator.impactOccurred()
                    } label: {
                        settingsRowLabel(title: "Clear App Caches", subtitle: "Flush cached JSONs, liturgies & media", iconName: "lineweight")
                            .foregroundColor(theme.textPrimary)
                    }
                    .disabled(isClearing)
                    
                    Button {
                        isShowingClearHistoryAlert = true
                        let generator = UIImpactFeedbackGenerator(style: .medium)
                        generator.impactOccurred()
                    } label: {
                        settingsRowLabel(title: "Clear Playback History", subtitle: "Flush recent songs & searches", iconName: "clock.arrow.circlepath")
                            .foregroundColor(theme.textPrimary)
                    }
                    .disabled(isClearing)
                }
                .listRowBackground(theme.cardBackground)
                
                // Information (Android order: Privacy, Updates, About App, Changelog)
                Section(header: Text("Information").foregroundColor(theme.textSecondary)) {
                    Button {
                        Task {
                            updateInfo = await AppStoreUpdateService.checkForUpdate()
                            if updateInfo == nil {
                                showUpToDateAlert = true
                            }
                        }
                    } label: {
                        settingsRowLabel(title: "Check for Updates", subtitle: "Compare with App Store version", iconName: "arrow.down.circle")
                            .foregroundColor(theme.textPrimary)
                    }
                    
                    NavigationLink(destination: AboutAppView()) {
                        settingsRowLabel(title: "About App", subtitle: "App info, links, and credits", iconName: "info.circle")
                    }
                    
                    NavigationLink(destination: ChangelogListView()) {
                        settingsRowLabel(title: "Changelog", subtitle: "Browse full release history", iconName: "clock.arrow.circlepath")
                    }
                    
                    NavigationLink(destination: AboutDeveloperView()) {
                        settingsRowLabel(title: "About Developer", subtitle: "Credits, mission, and privacy links", iconName: "person.crop.circle")
                    }
                    
                    NavigationLink(destination: PraiseAppPromoView()) {
                        settingsRowLabel(title: "Worship Companion +", subtitle: "Download our praise & worship lyrics app", iconName: "sparkles")
                    }
                }
                .listRowBackground(theme.cardBackground)
                
                // Account deletion option
                if supabase.isAuthenticated {
                    Section {
                        Button(role: .destructive) {
                            isShowingDeleteAlert = true
                        } label: {
                            HStack {
                                Spacer()
                                if isDeletingAccount {
                                    ProgressView()
                                        .tint(.red)
                                } else {
                                    Text("Deactivate Account")
                                        .font(.system(size: 15, weight: .bold))
                                }
                                Spacer()
                            }
                        }
                    }
                    .listRowBackground(Color.red.opacity(0.12))
                }
                
                // Footer
                Section {
                    HStack {
                        Spacer()
                        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "5.3.0"
                        Text("CSI Hymns v\(appVersion)")
                            .font(.caption)
                            .foregroundColor(theme.textSecondary)
                            .onLongPressGesture(minimumDuration: 3.0) {
                                let generator = UIImpactFeedbackGenerator(style: .heavy)
                                generator.impactOccurred()
                                showAdminControls = true
                            }
                        Spacer()
                    }
                }
                .listRowBackground(Color.clear)
            }
            .scrollContentBackground(.hidden)
            .foregroundColor(theme.textPrimary)
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showAdminControls) {
            AdminControlsView()
        }
        .csiGlassNavigationBar(theme: theme)
        .toolbar(.hidden, for: .tabBar) // Hide Bottom Tabbar
        .festiveAlert("Deactivate Account?", isPresented: $isShowingDeleteAlert,
                      message: "You will be signed out and the account will be marked as deactivated. Your record is kept internally and is not permanently erased.",
                      buttons: [.cancel(), .destructive("Deactivate") { Task { await deleteAccountCascade() } }])
        .festiveAlert("Clear Caches?", isPresented: $isShowingClearCacheAlert,
                      message: "This will delete all downloaded Sunday liturgies, cache indexes, and local song data. Offline songs will be auto-redownloaded when you go online. Your favorites and account settings are safe.",
                      buttons: [.cancel(), .destructive("Clear Everything") { Task { await clearCachesAsync() } }])
        .festiveAlert("Clear History?", isPresented: $isShowingClearHistoryAlert,
                      message: "This will wipe out all your recent song logs, viewed tracks, and search query history. Saved favorites will remain unchanged.",
                      buttons: [.cancel(), .destructive("Clear History") { Task { await clearHistoryAsync() } }])
        .festiveAlert("Update Available", isPresented: Binding(
            get: { updateInfo != nil },
            set: { if !$0 { updateInfo = nil } }
        ), message: updateInfo.map { "Version \($0.storeVersion) is available on the App Store." }, buttons: [
            .cancel("Later") { updateInfo = nil },
            .normal("Update") {
                if let url = updateInfo.flatMap({ URL(string: $0.trackViewUrl) }) { UIApplication.shared.open(url) }
                updateInfo = nil
            }
        ])
        .festiveAlert("Up to Date", isPresented: $showUpToDateAlert,
                      message: "You're on the latest App Store version.", buttons: [.cancel("OK")])
        .onAppear {
            midiInstrumentId = MidiInstruments.currentProgramId
            refreshAdminEntry()
        }
        .task {
            await supabase.refreshDisplayName()
            await appConfig.refresh()
            refreshAdminEntry()
        }
    }
    
    private func refreshAdminEntry() {
        let email = supabase.currentUserEmail
        let remoteEmails = appConfig.config.adminEmails
            ?? UserDefaults.standard.string(forKey: "admin_emails_cached")
        showAdminEntry = AdminPrefs.hasAnyAdminRole(currentUserEmail: email, adminEmailsConfig: remoteEmails)
            || (email.map { AdminPrefs.localFallbackEmails.contains($0.lowercased()) } ?? false)
            || AdminPrefs.isSudoAdminEnabled
    }
    
    // MARK: - Bindings
    
    /// "Season theme" switch, plus "Scene animation" (shares the effects level) while Christmas is off.
    @ViewBuilder private var seasonRows: some View {
        Toggle(isOn: Binding(get: { season.userEnabled }, set: { season.setUserEnabled($0) })) {
            settingsRowLabel(title: "Season theme",
                             subtitle: season.userEnabled ? "Automatic · Lent to Pentecost" : "Off",
                             iconName: "leaf")
        }
        .tint(theme.accentColor)
        if season.userEnabled && !christmas.isChristmasTime {
            Picker(selection: effectsBinding) {
                Text("Off").tag(FestiveEffectsLevel.off)
                Text("Gentle").tag(FestiveEffectsLevel.gentle)
            } label: {
                settingsRowLabel(title: "Scene animation",
                                 subtitle: "\(festive.level.label) · Off keeps a still picture and saves battery",
                                 iconName: "sparkles")
            }
        }
    }
    
    private var effectsBinding: Binding<FestiveEffectsLevel> {
        Binding(get: { festive.level }, set: { festive.level = $0 })
    }
    
    private var eggsBinding: Binding<Bool> {
        Binding(get: { festive.easterEggsEnabled }, set: { festive.easterEggsEnabled = $0 })
    }
    
    private var christmasBinding: Binding<Bool> {
        Binding(
            get: { christmas.isChristmasTime },
            set: { newValue in
                christmas.setChristmasMode(newValue)
                let generator = UIImpactFeedbackGenerator(style: .medium)
                generator.impactOccurred()
                PostHogService.shared.track(event: "christmas_mode_toggled", properties: ["enabled": newValue])
            }
        )
    }
    
    // MARK: - Subviews
    
    private var themeRedesignedPicker: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            ForEach(AppTheme.allCases) { appTheme in
                let isSelected = theme.activeTheme == appTheme
                Button {
                    let impact = UIImpactFeedbackGenerator(style: .medium)
                    impact.impactOccurred()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        theme.activeTheme = appTheme
                    }
                } label: {
                    VStack(spacing: 8) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(previewBgColor(for: appTheme))
                                .frame(height: 54)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(isSelected ? theme.accentColor : theme.cardStroke, lineWidth: isSelected ? 2.5 : 1)
                                )
                            
                            VStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(previewTextColor(for: appTheme))
                                    .frame(width: 24, height: 4)
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(previewTextColor(for: appTheme).opacity(0.6))
                                    .frame(width: 16, height: 3)
                            }
                        }
                        
                        Text(appTheme.rawValue)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(theme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(.vertical, 8)
    }
    
    private func previewBgColor(for theme: AppTheme) -> Color {
        switch theme {
        case .system: return Color(hex: "9CA3AF")
        case .light: return Color(hex: "FFFFFF")
        case .dark: return Color(hex: "1B263B")
        case .amoled: return Color.black
        }
    }
    
    private func previewTextColor(for theme: AppTheme) -> Color {
        switch theme {
        case .light: return Color(hex: "1F2937")
        case .system, .dark, .amoled: return Color.white
        }
    }
    
    private var accentColorPicker: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44, maximum: 54))], spacing: 12) {
                ForEach(AppAccentColor.allCases) { accent in
                    let isSelected = theme.selectedAccent == accent
                    Button {
                        let impact = UIImpactFeedbackGenerator(style: .medium)
                        impact.impactOccurred()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                            theme.selectedAccent = accent
                        }
                    } label: {
                        ZStack {
                            Circle()
                                .fill(accent.color)
                                .frame(width: 38, height: 38)
                                .shadow(color: accent.color.opacity(0.35), radius: 6, x: 0, y: 3)
                            
                            if isSelected {
                                Circle()
                                    .stroke(theme.textPrimary, lineWidth: 3)
                                    .frame(width: 46, height: 46)
                                
                                Image(systemName: "checkmark")
                                    .font(.system(size: 13, weight: .black))
                                    .foregroundColor(.white)
                            }
                        }
                        .frame(width: 48, height: 48)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
        .padding(.vertical, 8)
    }
    
    private var profileCard: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(theme.surfaceColor)
                    .frame(width: 58, height: 58)
                    .overlay(Circle().stroke(theme.strokeColor, lineWidth: 1))
                
                Text(supabase.isAuthenticated ? "👤" : "🔒")
                    .font(.system(size: 26))
            }
            
            VStack(alignment: .leading, spacing: 4) {
                if supabase.isAuthenticated {
                    Text(supabase.displayName)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(theme.textPrimary)
                    Text(supabase.currentUserEmail ?? "")
                        .font(.system(size: 13))
                        .foregroundColor(theme.textSecondary)
                } else {
                    Text("Guest Account")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(theme.textPrimary)
                    Text("Sign in to merge custom categories")
                        .font(.system(size: 12))
                        .foregroundColor(theme.textSecondary)
                }
            }
            Spacer()
            
            if supabase.isAuthenticated {
                Button {
                    let impact = UIImpactFeedbackGenerator(style: .medium)
                    impact.impactOccurred()
                    Task {
                        try? await supabase.signOut()
                    }
                } label: {
                    Text("Sign Out")
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(theme.surfaceColor)
                        .cornerRadius(8)
                        .foregroundColor(theme.textPrimary)
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                NavigationLink(destination: AuthView()) {
                    Text("Sign In")
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(theme.accentColor) // Uses app accent color!
                        .cornerRadius(8)
                        .foregroundColor(.white)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(.vertical, 8)
    }
    
    private func settingsRowLabel(title: String, subtitle: String, iconName: String) -> some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(theme.accentColor.opacity(0.12))
                    .frame(width: 34, height: 34)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.accentColor.opacity(0.25), lineWidth: 1))
                
                Image(systemName: iconName)
                    .font(.system(size: 15, weight: .bold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundColor(theme.accentColor)
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(theme.textPrimary)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(theme.textSecondary)
            }
        }
    }
    
    private func deleteAccountCascade() async {
        isDeletingAccount = true
        do {
            try await supabase.deleteUserAccount()
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
        } catch {
            print("SettingsView: Deletion failed: \(error)")
        }
        isDeletingAccount = false
    }
    
    private func clearCachesAsync() async {
        isClearing = true
        try? await Task.sleep(for: .seconds(0.8))
        // Downloaded MIDI tunes, the tune list and temp files.
        await CacheCleaner.clearAll()
        
        let fileManager = FileManager.default
        if let cacheDir = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first {
            if let urls = try? fileManager.contentsOfDirectory(at: cacheDir, includingPropertiesForKeys: nil) {
                for url in urls {
                    try? fileManager.removeItem(at: url)
                }
            }
        }
        
        // Remove download cache entries but preserve preferences and auth keys
        UserDefaults.standard.removeObject(forKey: "orderOfServiceData")
        UserDefaults.standard.removeObject(forKey: "lastOrderOfServiceUpdate")
        UserDefaults.standard.removeObject(forKey: "csi_cached_liturgies_json")
        MidiFileCache.shared.invalidateAll()
        UserDefaults.standard.removeObject(forKey: "cached_midi_files_json")
        UserDefaults.standard.removeObject(forKey: "cached_midi_files_fingerprint")
        
        // Dynamic notification broadcast to update liturgy reader lists
        NotificationCenter.default.post(name: Notification.Name("csi_liturgies_refreshed"), object: nil)
        
        await MainActor.run {
            isClearing = false
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
        }
    }
    
    private func clearHistoryAsync() async {
        isClearing = true
        try? await Task.sleep(for: .seconds(0.6))
        
        // Clear recent songs list
        RecentSongsService.shared.clearAllRecents()
        
        // Clear search history keys if any
        UserDefaults.standard.removeObject(forKey: "recent_searches")
        
        await MainActor.run {
            isClearing = false
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
        }
    }
}
