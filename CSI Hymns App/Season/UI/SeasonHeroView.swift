import SwiftUI

/// Carries a freshly built renderer from the background build task to the main actor.
nonisolated private final class RendererBox: @unchecked Sendable {
    let renderer: SceneRenderer?
    init(_ renderer: SceneRenderer?) { self.renderer = renderer }
}

/// Per-hero mutable state that drawing reads; not observed, so ticks redraw without re-layout.
@MainActor
private final class HeroModel {
    var clock: SceneClock
    let painter = ScenePainter()
    var lastTouch = Date()
    var lastFlip: Bool?

    init(_ clock: SceneClock) { self.clock = clock }
}

/// Animated, procedurally painted season hero (Android SeasonHeroScene).
///
/// Textures are generated once per scene off the main thread (a plain sky shows until ready) and
/// dropped when the view disappears. Ambient motion runs at about 30 fps while `animate` is true and
/// pauses after 45 s without a touch (a touch resumes it). TOMB and ASCENSION can play an intro
/// (`intro`): it plays each time the hero appears or the app comes back to the foreground, and from
/// the play button at the bottom left. A tap on the scene during the intro skips to its end.
/// `onIntroFlip` reports whether the text should show the after state (at start and on each change).
struct SeasonHeroView: View {
    let scene: SeasonSceneKind
    var lentDay = 1
    var intro = false
    var settled = false
    var animate = true
    /// Status bar / notch height at the top of the hero; a scene's keep-clear content stays below it.
    var safeTop: CGFloat = 0
    var onIntroFlip: (Bool) -> Void = { _ in }

    private static let ambientInterval: TimeInterval = 1.0 / 30
    private static let idleTimeout: TimeInterval = 45

    @Environment(\.displayScale) private var displayScale
    @Environment(\.scenePhase) private var scenePhase
    @State private var wasInBackground = false
    @State private var renderer: SceneRenderer?
    @State private var model: HeroModel?
    @State private var idle = false
    @State private var fullRate = false
    @State private var width: CGFloat = 0

    private struct BuildKey: Hashable {
        let scene: SeasonSceneKind
        let intro: Bool
        let settled: Bool
        let env: SceneEnv
    }

    var body: some View {
        let sky = placeholderSky(scene, settled: model?.clock.phase == .settled).map { Color(argb: $0) }
        ZStack {
            LinearGradient(colors: sky, startPoint: .top, endPoint: .bottom)
            if let renderer, let model {
                TimelineView(.animation(minimumInterval: fullRate ? nil : Self.ambientInterval, paused: !animate || idle)) { ctx in
                    Canvas(rendersAsynchronously: false) { gc, size in
                        if animate && !idle { tick(model, ctx.date) }
                        if let road = renderer as? RoadScene { road.day = min(max(lentDay, 1), 40) }
                        gc.withCGContext { cg in
                            drawSceneCover(renderer, model.painter, cg, size.width, size.height, model.clock.t, model.clock.progress,
                                           safeTop: safeTop)
                        }
                    }
                }
            }
        }
        .clipped()
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in touched() })
        .overlay(alignment: .bottomLeading) {
            if canReplay && renderer != nil {
                SeasonReplayButton {
                    AppHaptics.tap()
                    replay()
                }
                .padding(14)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { wasInBackground = true }
            if phase == .active && wasInBackground {
                wasInBackground = false
                replay()
            }
        }
        .task(id: buildKey) { await build(buildKey) }
        .onChange(of: animate) { _, _ in applyStillIfNeeded() }
        .onDisappear { renderer = nil }
    }

    private var canReplay: Bool { intro && animate && introTimingFor(scene) != nil }

    private func replay() {
        guard canReplay, let model else { return }
        model.clock.replay()
        model.lastTouch = Date()
        idle = false
        publish(model)
    }

    private var buildKey: BuildKey {
        let texScale = textureScaleFor(Float(max(width, 1) * displayScale) / SCENE_W)
        return BuildKey(scene: scene, intro: intro, settled: settled, env: heroEnv(texScale))
    }

    private func heroEnv(_ texScale: Float) -> SceneEnv {
        switch scene {
        case .tomb: return SceneEnv(texScale: texScale, needNight: !settled, needDay: settled || intro)
        case .ascension: return SceneEnv(texScale: texScale, needNight: false, needDay: settled || intro)
        default: return SceneEnv(texScale: texScale)
        }
    }

    private func build(_ key: BuildKey) async {
        guard width > 0 else { return }
        renderer = nil
        let clock = SceneClock(introTimingFor(key.scene),
                               startPhaseFor(key.scene, intro: key.intro, settled: key.settled, animate: animate))
        let next = HeroModel(clock)
        model = next
        publish(next)
        let kind = key.scene, env = key.env
        let box = await Task.detached(priority: .userInitiated) { RendererBox(buildScene(kind, env)) }.value
        guard !Task.isCancelled else { return }
        renderer = box.renderer
        next.lastTouch = Date()
        next.clock.resetGap()
        applyStillIfNeeded()
    }

    private func applyStillIfNeeded() {
        guard let model, !animate else { return }
        model.clock.still()
        publish(model)
    }

    private func tick(_ model: HeroModel, _ date: Date) {
        model.clock.frame(Int64(date.timeIntervalSinceReferenceDate * 1e9))
        let wantFull = model.clock.fullRate
        let goIdle = !model.clock.introRunning && date.timeIntervalSince(model.lastTouch) > Self.idleTimeout
        let flipped = model.clock.flipped
        let flipChanged = model.lastFlip != flipped
        if flipChanged { model.lastFlip = flipped }
        guard wantFull != fullRate || goIdle || flipChanged else { return }
        // Defer state changes out of the draw pass.
        DispatchQueue.main.async {
            if wantFull != fullRate { fullRate = wantFull }
            if goIdle { idle = true }
            if flipChanged { onIntroFlip(flipped) }
        }
    }

    private func publish(_ model: HeroModel) {
        let flipped = model.clock.flipped
        guard model.lastFlip != flipped else { return }
        model.lastFlip = flipped
        DispatchQueue.main.async { onIntroFlip(flipped) }
    }

    private func touched() {
        guard let model else { return }
        model.lastTouch = Date()
        model.clock.skip()
        publish(model)
        if idle {
            model.clock.resetGap()
            idle = false
        }
    }
}

/// Small round play button that runs the season intro again.
private struct SeasonReplayButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "play.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.black.opacity(0.35)))
                .overlay(Circle().stroke(Color.white.opacity(0.65), lineWidth: 1))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Replay animation")
    }
}
