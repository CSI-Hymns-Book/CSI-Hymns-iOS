import SwiftUI
import Observation

@main
struct CSIHymnsApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var christmasMode = ChristmasModeService.shared
    @State private var themeManager = ThemeManager.shared
    @State private var isShowingWelcome = false
    @State private var forceUpdate: ForceUpdateDecision? = nil
    @State private var hasRequestedPushPermission = false
    @Bindable private var consent = ConsentManager.shared
    
    // Core release info parsed dynamically from changelog.json
    private var activeRelease: ChangelogRelease {
        guard let url = Bundle.main.url(forResource: "changelog", withExtension: "json") else {
            print("CSIHymnsApp: Error finding changelog.json in bundle")
            return fallbackRelease()
        }
        
        do {
            let data = try Data(contentsOf: url)
            let releases = try JSONDecoder().decode([ChangelogRelease].self, from: data)
            
            // Find the release matching the current app version
            let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "5.3.0"
            if let matched = releases.first(where: { $0.version == currentVersion }) {
                return matched
            }
            return releases.first ?? fallbackRelease()
        } catch let error as DecodingError {
            print("CSIHymnsApp: DecodingError parsing changelog.json: \(error)")
            return fallbackRelease()
        } catch {
            print("CSIHymnsApp: Error parsing changelog.json: \(error)")
            return fallbackRelease()
        }
    }
    
    private func fallbackRelease() -> ChangelogRelease {
        return ChangelogRelease(
            title: "Apple Watch, FCM Notifications, Privacy Controls, Presenter Tools & Correct Issue Reports ⌚🔔",
            version: "5.2.0",
            date: "20-11-2026",
            changes: [
                "New Apple Watch companion app with offline lyrics & Sunday setlists",
                "Push notifications now use Firebase Cloud Messaging (FCM)",
                "Interactive Order of Service Table of Contents with page chips",
                "DPDP privacy and data governance with account data export",
                "Presenter tools for admins to project songs to FreeShow over Wi-Fi",
                "Issue reports now say which book the song is from, with your real app version"
            ]
        )
    }
    
    init() {
        setupGlobalAppearances()
    }
    
    var body: some Scene {
        WindowGroup {
            Group {
                if let decision = forceUpdate, decision.requiresUpdate {
                    ForceUpdateView(message: decision.message, storeURL: decision.iosStoreURL)
                        .preferredColorScheme(themeManager.preferredColorScheme)
                } else {
                    RootTabView()
                        .preferredColorScheme(themeManager.preferredColorScheme)
                        .onOpenURL { url in
                            // A shared carol (QR code or the web page's "Open app" button).
                            if CarolShareHandoff.shared.handle(url: url) { return }
                            // csihymns://carols?from=<bundleId> from an allowlisted partner app (YKC One)
                            CarolHandoff.shared.handle(url: url)
                        }
                        .sheet(isPresented: $isShowingWelcome) {
                            WelcomeChangelogView(release: activeRelease) {
                                isShowingWelcome = false
                                UserDefaults.standard.set(activeRelease.version, forKey: "last_seen_changelog_version")
                            }
                        }
                        .fullScreenCover(isPresented: Binding(
                            get: { !consent.hasValidRequiredConsent || !consent.hasCompletedTour },
                            set: { _ in }
                        )) {
                            OnboardingView()
                        }
                        .onAppear {
                            if consent.hasValidRequiredConsent && consent.hasCompletedTour {
                                checkChangelogLaunch()
                                requestPushPermissionIfNeeded()
                            }
                        }
                        .onChange(of: consent.hasValidRequiredConsent) { _, accepted in
                            if accepted && consent.hasCompletedTour {
                                checkChangelogLaunch()
                                requestPushPermissionIfNeeded()
                            }
                        }
                        .onChange(of: consent.hasCompletedTour) { _, done in
                            if done && consent.hasValidRequiredConsent {
                                checkChangelogLaunch()
                                requestPushPermissionIfNeeded()
                            }
                        }
                }
            }
            .task {
                await waitForSupabaseInitialization()
                await AppConfigService.shared.refresh()
                await MidiFileCatalog.shared.refresh()
                forceUpdate = await ForceUpdateService.shared.getDecision()
                await CastService.shared.initializeIfEnabled()
                await PageFlipVisibilityService.shared.refresh()
                try? await ChristmasCarolsService.shared.fetchParishCarols(forceGitHub: true)
            }
            .onChange(of: scenePhase) { newPhase in
                if newPhase == .background {
                    BackgroundSyncService.shared.performBackgroundSync()
                }
            }
        }
    }
    
    private func checkChangelogLaunch() {
        // Launch changelog prompt only if this exact version's logs have not been acknowledged
        let lastSeen = UserDefaults.standard.string(forKey: "last_seen_changelog_version")
        if lastSeen != activeRelease.version {
            isShowingWelcome = true
        }
    }
    
    private func setupGlobalAppearances() {
        // Enforce smooth translucent navigation bars across standard ScrollViews
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        appearance.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
    }
    
    /// Waits for Supabase session hydration before other remote-config tasks run.
    private func waitForSupabaseInitialization() async {
        while SupabaseService.instance.isInitializing {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
    
    /// First-run only: show the system prompt after the first frame so iOS 27 beta
    /// lifecycle is stable. Must not call `requestOsPushPermission` again after the
    /// OS has already decided — that treats a leftover APNs grant as a new consent
    /// and re-enables FCM after an in-app opt-out.
    private func requestPushPermissionIfNeeded() {
        guard !hasRequestedPushPermission else { return }
        hasRequestedPushPermission = true

        Task {
            await consent.requestOsPushPermissionIfUndetermined()
        }
    }
}
