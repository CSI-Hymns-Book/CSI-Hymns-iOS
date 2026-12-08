import CoreGraphics
import Foundation

/// One painted season scene. Built off the main thread, drawn on it.
nonisolated protocol SceneRenderer: AnyObject {
    /// Draws one frame in the logical SCENE_W x SCENE_H space.
    /// `t` is ambient time in seconds; `progress` is intro progress in seconds
    /// (-1 = before/night state, SETTLED_PROGRESS = after/day state).
    func draw(_ p: ScenePainter, _ t: Float, _ progress: Float)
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

/// Draws `r` with object-fit: cover, anchored at the bottom centre of the area below the top `band`
/// of a `w` x `h` rect. The band (status bar) is filled with `bandColor`, the sky colour at the top
/// of the scene, which fades into the scene over `SceneFit.fade` points.
nonisolated func drawSceneCover(_ r: SceneRenderer, _ painter: ScenePainter, _ cg: CGContext,
                                _ w: CGFloat, _ h: CGFloat, _ t: Float, _ progress: Float,
                                band: CGFloat = 0, bandColor: UInt32 = 0) {
    let fit = SceneFit(w: w, h: h, band: band)
    cg.saveGState()
    cg.clip(to: CGRect(x: 0, y: fit.band, width: w, height: h - fit.band))
    cg.translateBy(x: fit.dx, y: fit.dy)
    cg.scaleBy(x: fit.scale, y: fit.scale)
    painter.cg = cg
    painter.alpha = 1
    painter.additive = false
    r.draw(painter, t, progress)
    cg.restoreGState()
    guard fit.band > 0 else { return }
    drawBandFill(cg, w, fit.band, bandColor)
}

/// Solid sky colour under the status bar, then a soft fade into the top of the scene.
nonisolated private func drawBandFill(_ cg: CGContext, _ w: CGFloat, _ band: CGFloat, _ color: UInt32) {
    let opaque = cgColor(withAlpha(color, 1))
    cg.saveGState()
    cg.setFillColor(opaque)
    cg.fill(CGRect(x: 0, y: 0, width: w, height: band))
    let colors = [opaque, cgColor(withAlpha(color, 0))] as CFArray
    if let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
        cg.clip(to: CGRect(x: 0, y: band, width: w, height: SceneFit.fade))
        cg.drawLinearGradient(fade, start: CGPoint(x: 0, y: band), end: CGPoint(x: 0, y: band + SceneFit.fade), options: [])
    }
    cg.restoreGState()
}

nonisolated private func cgColor(_ argb: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((argb >> 16) & 0xFF) / 255, green: CGFloat((argb >> 8) & 0xFF) / 255,
            blue: CGFloat(argb & 0xFF) / 255, alpha: CGFloat(argb >> 24) / 255)
}

/// Sky colour at the very top of each scene (the first stop of its sky gradient), for the status
/// bar band. The tomb follows its night-to-day blend, which runs over intro progress 1...3.
nonisolated func sceneTopSky(_ kind: SeasonSceneKind, _ progress: Float) -> UInt32 {
    switch kind {
    case .road: return rgb(0x0E0A1D)
    case .friday: return rgb(0x07050B)
    case .tomb: return mixColor(rgb(0x05040E), rgb(0x7EA8D6), sm(seg(progress, 1.0, 3.0)))
    case .garden: return rgb(0x7EA8D6)
    case .emmaus: return rgb(0x45498A)
    case .galilee: return rgb(0x7894C4)
    case .ascension: return rgb(0x3A74B8)
    }
}
