import SwiftUI

private let heroMin: CGFloat = 220
private let chipScrim = Color(argb: 0x33000000)
private let menuScrim = Color(argb: 0x30000000)

/// Lent-to-Pentecost home (Android SeasonLandingScreen): painted scene on top, title block,
/// three cards and the M.T. row below. In portrait the hero shows the whole scene below the status
/// bar, and gets shorter only when the panel would not fit. Everything fits one screen.
/// Replaces the normal home while a season day is themed and Christmas mode is off.
struct SeasonLandingView: View {
    let day: SeasonDay
    @Binding var selectedTab: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flipped = false
    @State private var seenBefore = false
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var loadedKey: String?
    @State private var panelHeight: CGFloat = 0
    private let appConfig = AppConfigService.shared
    private let ambience = FestiveAmbience.shared
    private let season = SeasonService.shared

    private var baseKey: String? { SeasonTexts.present(day).introKey }

    /// Animate only when effects are on, Low Power Mode is off and Reduce Motion is off.
    private var animate: Bool { ambience.level != .off && !lowPower && !reduceMotion }

    var body: some View {
        let presentation = SeasonTexts.present(day, introDone: baseKey == nil || flipped || seenBefore)
        let colors = SeasonPanelColors(presentation.panel)
        NavigationStack {
            GeometryReader { geo in
                let insets = geo.safeAreaInsets
                let landscape = geo.size.width > geo.size.height
                ZStack(alignment: .top) {
                    colors.background.ignoresSafeArea()
                    if landscape {
                        HStack(spacing: 0) {
                            hero(presentation)
                                .frame(width: (geo.size.width + insets.leading) / 2.2)
                                .ignoresSafeArea(edges: [.top, .bottom, .leading])
                            panel(presentation, colors)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        }
                    } else {
                        VStack(spacing: 0) {
                            hero(presentation, topBand: insets.top)
                                .frame(height: seasonHeroHeight(
                                    width: geo.size.width,
                                    available: geo.size.height + insets.top,
                                    topInset: insets.top,
                                    panelHeight: panelHeight,
                                    minimum: heroMin
                                ))
                            panel(presentation, colors)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { panelHeight = $0 }
                            Spacer(minLength: 0)
                        }
                        .ignoresSafeArea(edges: .top)
                    }
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            // White status icons over a dark sky (Android LightStatusIconsOver).
            .toolbarColorScheme(presentation.scene.hasDarkSky(introFlipped: flipped || seenBefore) ? .dark : nil,
                                for: .navigationBar)
            .toolbar { heroToolbar(presentation) }
        }
        .onAppear(perform: loadIntroState)
        .onChange(of: baseKey) { _, _ in loadIntroState() }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }

    private func loadIntroState() {
        guard loadedKey != baseKey || baseKey == nil else { return }
        loadedKey = baseKey
        seenBefore = baseKey.map(season.hasSeenIntro) ?? false
        flipped = seenBefore
    }

    private func hero(_ p: SeasonPresentation, topBand: CGFloat = 0) -> some View {
        ZStack(alignment: .top) {
            SeasonHeroView(
                scene: p.scene,
                lentDay: min(max(day.lentDay, 1), 40),
                intro: baseKey != nil && !seenBefore,
                settled: (baseKey != nil && seenBefore) || p.showsAfterState,
                animate: animate,
                topBand: topBand,
                onIntroFlip: { done in
                    guard done, !flipped else { return }
                    flipped = true
                    if let key = baseKey { season.markIntroSeen(key) }
                }
            )
        }
    }

    /// Menu button (opens Settings, iOS's stand-in for the drawer) and the season chip over the hero.
    @ToolbarContentBuilder
    private func heroToolbar(_ p: SeasonPresentation) -> some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            NavigationLink(destination: SettingsView()) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 20))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(menuScrim))
            }
            .simultaneousGesture(TapGesture().onEnded { AppHaptics.tap() })
            .accessibilityLabel("Open menu")
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(placement: .topBarTrailing) {
            SeasonBadge(emblem: p.emblem, text: p.chip, tint: .white)
                .background(Capsule().fill(chipScrim))
        }
        .sharedBackgroundVisibility(.hidden)
    }

    private func panel(_ p: SeasonPresentation, _ colors: SeasonPanelColors) -> some View {
        SeasonPanel(
            presentation: p,
            colors: colors,
            onOpenHymns: { open(.csi, tab: 0) },
            onOpenKeerthanes: { open(.csi, tab: 1) },
            onOpenOrderOfService: { open(.csi, tab: 2) },
            onOpenMtHymns: appConfig.isMangaloreEnabled ? { open(.mt, tab: 0) } : nil
        )
    }

    /// Same as the other homes: pick the tab without animation, then slide the book in.
    private func open(_ section: BookSection, tab: Int) {
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) { selectedTab = tab }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            AppNavigationService.shared.activeSection = section
        }
    }
}

