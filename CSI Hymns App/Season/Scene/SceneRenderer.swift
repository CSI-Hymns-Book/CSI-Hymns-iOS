import CoreGraphics
import Foundation

/// One painted season scene. Built off the main thread, drawn on it.
nonisolated protocol SceneRenderer: AnyObject {
    /// Draws one frame in the logical SCENE_W x SCENE_H space.
    /// `t` is ambient time in seconds; `progress` is intro progress in seconds
    /// (-1 = before/night state, SETTLED_PROGRESS = after/day state).
    func draw(_ p: ScenePainter, _ t: Float, _ progress: Float)
    /// Top of the content (scene units) that must not sit under the status bar, notch or punch
    /// hole, or nil when the scene may run under it freely.
    var keepClearTop: Float? { get }
}

extension SceneRenderer {
    var keepClearTop: Float? { nil }
}

nonisolated let SETTLED_PROGRESS: Float = 99
nonisolated let BEFORE_PROGRESS: Float = -1

/// What a scene build needs: texture resolution and which tomb/ascension states will be shown.
nonisolated struct SceneEnv: Hashable, Sendable {
    var texScale: Float
    var lentDay: Int = 12
    var needNight = true
    var needDay = true
}

/// Builds the renderer for `kind`. Heavy (texture generation); call off the main thread.
nonisolated func buildScene(_ kind: SeasonSceneKind, _ env: SceneEnv) -> SceneRenderer {
    switch kind {
    case .road: return RoadScene(env)
    case .friday: return FridayScene(env)
    case .tomb: return TombScene(env)
    case .garden:
        var day = env
        day.needNight = false
        day.needDay = true
        return TombScene(day)
    case .emmaus: return EmmausScene(env)
    case .galilee: return GalileeScene(env)
    case .ascension: return AscensionScene(env)
    }
}

/// Sky colours shown (top to bottom) while a scene's textures are being generated.
nonisolated func placeholderSky(_ kind: SeasonSceneKind, settled: Bool) -> [UInt32] {
    let dayTomb = [rgb(0x7EA8D6), rgb(0xFFCF8E), rgb(0x5E8044)]
    switch kind {
    case .road: return [rgb(0x0E0A1D), rgb(0x7D4769), rgb(0x1A1020)]
    case .friday: return [rgb(0x07050B), rgb(0x4A2A31), rgb(0x0B0609)]
    case .tomb: return settled ? dayTomb : [rgb(0x05040E), rgb(0x211E3C), rgb(0x0A0810)]
    case .garden: return dayTomb
    case .emmaus: return [rgb(0x45498A), rgb(0xE68E6C), rgb(0x3A2228)]
    case .galilee: return [rgb(0x7894C4), rgb(0xF6C8A4), rgb(0x9A7E60)]
    case .ascension: return [rgb(0x3A74B8), rgb(0xCFE5F4), rgb(0x5F6E44)]
    }
}

/// Texture resolution rule shared by hero and band: about half the display density, 1...2 px per unit.
nonisolated func textureScaleFor(_ pxPerUnit: Float) -> Float { clampTo(pxPerUnit / 2, 1, 2) }

/// Draws `r` with object-fit: cover over a `w` x `h` area, anchored at the bottom centre. `safeTop`
/// is the status bar / cutout height; a scene's `keepClearTop` content is kept below it.
nonisolated func drawSceneCover(_ r: SceneRenderer, _ painter: ScenePainter, _ cg: CGContext,
                                _ w: CGFloat, _ h: CGFloat, _ t: Float, _ progress: Float,
                                safeTop: CGFloat = 0) {
    let fit = SceneFit(w: w, h: h, safeTop: safeTop, keepTop: r.keepClearTop)
    cg.saveGState()
    cg.clip(to: CGRect(x: 0, y: 0, width: w, height: h))
    cg.translateBy(x: fit.dx, y: fit.dy)
    cg.scaleBy(x: fit.scale, y: fit.scale)
    painter.cg = cg
    painter.alpha = 1
    painter.additive = false
    r.draw(painter, t, progress)
    cg.restoreGState()
}
