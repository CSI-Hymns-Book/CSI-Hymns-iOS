import CoreGraphics
import Foundation

/// Holy Saturday night and Easter dawn at the garden tomb. `draw`'s progress drives the
/// dawn intro (-1 = sealed night, 0...4.2 s = earthquake, stone rolls, light, lilies;
/// SETTLED_PROGRESS = risen day). GARDEN is this scene built with day textures only.
/// Door, stone, ground and bloom layers live in TombSceneLayers.swift.
nonisolated final class TombScene: SceneRenderer {
    static let HY: Float = 254
    static let SR: Float = TombGeo.SR
    static let SY: Float = 256
    static let DX0: Float = 176
    static let DX1: Float = 204
    static let DY0: Float = 230
    static let DY1: Float = 287
    static let DOOR_R: Float = 7
    static let RAY_R: Float = 440
    static let DUST = 70
    static let SKY_STOPS: [Float] = [0, 0.45, 0.82, 1]
    static let SEAL = rgb(0x7E2620)
    static let PUFF_NIGHT = rgb(0x8A8098)
    static let PUFF_DAY = rgb(0xE8D6B4)
    static let LILIES: [[Float]] = [[60, 334, 1.05], [84, 342, 0.8], [262, 330, 1.1], [240, 344, 0.85], [286, 346, 0.75]]

    static func dustX(_ di: Int) -> Float { 112 + Float((di * 37) % 186) }

    let stars: [Star]
    let nightCl: CGImage?
    let dawnCl: CGImage?
    let farR: [Float]
    let top: [Float]
    let rockN: CGImage?
    let rockD: CGImage?
    let stoneN: CGImage?
    let stoneD: CGImage?
    let treeN: CGImage?
    let treeD: CGImage?
    let finishN: SceneFinish
    let finishD: SceneFinish
    let petals: [Petal]
    let grassD: [[Float]]
    let motes: [[Float]]
    let dustTop: [Float]

    let skyN = vGradient(0, HY, [rgb(0x05040E), rgb(0x111128), rgb(0x211E3C), rgb(0x2F2A4A)], SKY_STOPS)
    let skyD = vGradient(0, HY, [rgb(0x7EA8D6), rgb(0xE6C2B6), rgb(0xFFCF8E), rgb(0xFFE2A8)], SKY_STOPS)
    let groundN = vGradient(286, SCENE_H, [rgb(0x1C1828), rgb(0x0A0810)], [0, 1])
    let groundD = vGradient(286, SCENE_H, [rgb(0x93AE6C), rgb(0x5E8044)], [0, 1])
    let doorFill = vGradient(DY0, DY1, [rgb(0x020104), rgb(0x0A0810)], [0, 1])
    let doorLight = radialShader(190, 265, 40, [rgb(0xFFFFFA), withAlpha(0xFFF0C4, 0.95), withAlpha(0xFFCD82, 0.8)], [0, 0.45, 1])
    let rayShader = radialShader(0, 0, 1, [rgb(0xFFECBE), withAlpha(0xFFECBE, 0)])
    let stoneShadeDay = TombScene.stoneShade(withAlpha(0xFFF0D2, 0.22))
    let stoneShadeNight = TombScene.stoneShade(withAlpha(0xC8D2FF, 0.14))
    let stoneDoorLight = linearShader(-SR, 0, -8, 0, [withAlpha(0xFFECB4, 0.55), withAlpha(0xFFECB4, 0)])
    let beamShader = vGradient(272, SCENE_H, [rgb(0xFFF6D6), withAlpha(0xFFF6D6, 0)], [0, 1])
    let doorPath = CGMutablePath()
    let groundPath = CGMutablePath()
    let stoneClip = CGMutablePath()
    let guards = TombGuards()

    init(_ env: SceneEnv) {
        let n = SceneNoise(31)
        let r = SceneRng(77)
        stars = makeStars(r, 90, 200)
        nightCl = env.needNight ? cloudTexture(SceneNoise(4), Self.cloudSpec(rgb(0xA4A6CC), rgb(0x2A2A46), -3, 0.5), CLOUD_RES) : nil
        dawnCl = env.needDay ? cloudTexture(SceneNoise(4), Self.cloudSpec(rgb(0xFFF2DC), rgb(0xE2868C), 5, 0.9), CLOUD_RES) : nil
        farR = ridgePoints(n, Self.HY, 18, 0.012, 50)
        let top = TombGeo.rockTop(n)
        self.top = top
        let grain = grainTexture()
        finishN = SceneFinish(grain, 0.6, 0.065, rgb(0x06040E))
        finishD = SceneFinish(grain, 0.28, 0.065, rgb(0x3C1E0A))
        petals = makePetals(r, 30)
        grassD = (0..<90).map { _ in
            let x = r.next() * SCENE_W, h = 4 + r.next() * 10, ph = r.next() * 6
            return [x, h, ph]
        }
        motes = (0..<30).map { _ in
            let x = 178 + r.next() * 24, v = 8 + r.next() * 14, ph = r.next() * 6, off = r.next() * 60
            return [x, v, ph, off]
        }
        dustTop = (0..<Self.DUST).map { yAt(top, clampTo(Self.dustX($0), TombGeo.TOP_X0, TombGeo.TOP_X1)) }

        let s = env.texScale
        var rockPalettes: [RockPalette] = []
        if env.needNight { rockPalettes.append(ROCK_NIGHT) }
        if env.needDay { rockPalettes.append(ROCK_DAY) }
        let rocks = rockTextures(n, top, s, rockPalettes)
        rockN = env.needNight ? rocks.first ?? nil : nil
        rockD = env.needDay ? rocks.last ?? nil : nil
        var stonePalettes: [(UInt32, UInt32)] = []
        if env.needNight { stonePalettes.append((rgb(0x1C1828), rgb(0x5E5672))) }
        if env.needDay { stonePalettes.append((rgb(0x7E6A50), rgb(0xF2E4C8))) }
        let stones = stoneTextures(n, s, stonePalettes)
        stoneN = env.needNight ? stones.first ?? nil : nil
        stoneD = env.needDay ? stones.last ?? nil : nil
        let tree = OliveTree(n)
        treeN = env.needNight ? tree.paint(TREE_NIGHT, s) : nil
        treeD = env.needDay ? tree.paint(TREE_DAY, s, under: TREE_NIGHT) : nil

        let (dx0, dx1, dy0, dy1, dr) = (Self.DX0, Self.DX1, Self.DY0, Self.DY1, Self.DOOR_R)
        doorPath.moveTo(dx0, dy1); doorPath.lineTo(dx0, dy0 + dr); doorPath.quadTo(dx0, dy0, dx0 + dr, dy0)
        doorPath.lineTo(dx1 - dr, dy0); doorPath.quadTo(dx1, dy0, dx1, dy0 + dr); doorPath.lineTo(dx1, dy1); doorPath.close()
        groundPath.moveTo(0, 291); groundPath.cubicTo(70, 286, 140, 291, 300, 289)
        groundPath.lineTo(300, SCENE_H); groundPath.lineTo(0, SCENE_H); groundPath.close()
        stoneClip.addCircle(0, 0, Self.SR)
    }

    /// The top of the night moon. The garden (day only) has no moon to protect.
    var keepClearTop: Float? { rockN == nil ? nil : 50 }

    func draw(_ p: ScenePainter, _ t: Float, _ progress: Float) {
        let pr = progress
        let k: Float = rockN == nil ? 1 : (rockD == nil ? 0 : sm(seg(pr, 1.0, 3.0)))
        let light: Float = pr < 1 ? 0 : min(1, seg(pr, 1.0, 1.35) * 1.15) * (0.85 + 0.15 * bell(pr, 1.3, 0.25))
        let torchI = 1 - seg(pr, 0.7, 1.25)
        let quake: Float = pr >= 0 && pr < 0.95 ? powf(1 - pr / 0.95, 1.3) : 0
        p.save()
        if quake > 0 { p.translate((sinf(pr * 92) * 3.2 + sinf(pr * 57) * 2) * quake, cosf(pr * 71) * 2.2 * quake) }
        drawSky(p, t, pr, k)
        drawTreeAndRock(p, t, k, torchI)
        drawDoor(p, pr, light, k)
        drawStone(p, pr, light, k)
        drawCord(p, pr, k)
        drawGround(p, t, light, k)
        let fall = ei(seg(pr, 0.45, 1.25)) * 1.5
        let ga = 1 - seg(pr, 1.1, 1.7)
        guards.draw(p, 118, 293, -fall, ga, false, 0, t)
        guards.draw(p, 144, 293, -fall * 0.92, ga, true, torchI, t)
        drawDustAndPuffs(p, pr, k)
        drawBloom(p, t, pr, light, k)
        let fA = 0.5 * bell(pr, 1.12, 0.1)
        if fA > 0.01 { p.rect(-10, -10, SCENE_W + 20, SCENE_H + 20, withAlpha(0xFFFAEC, fA)) }
        p.restore()
        if k < 1 { finishN.draw(p, t, 1 - k) }
        if k > 0 { finishD.draw(p, t, k) }
    }

    private func drawSky(_ p: ScenePainter, _ t: Float, _ pr: Float, _ k: Float) {
        if k < 1 { p.drawRect(-10, -10, SCENE_W + 10, SCENE_H + 10, p.fillShader(skyN)) }
        if k > 0 { p.drawRect(-10, -10, SCENE_W + 10, SCENE_H + 10, p.fillShader(skyD, k)) }
        if k < 1 { drawMoon(p, t, k) }
        let sunK = eo(seg(pr, 1.1, 3.6))
        let sx: Float = 58
        let sy = 300 - 128 * sunK
        if k > 0 {
            drawRays(p, t, sx, sy, k)
            p.glow(sx, sy, 210, rgb(0xFFC07A), 0.55 * k)
            p.glow(sx, sy, 60, rgb(0xFFF4D4), 0.9 * k)
            p.circle(sx, sy, 15, withAlpha(0xFFFAE8, k))
        }
        if let nightCl { p.scrollTex(nightCl, 600, t * 2.5, 30, 130, 1 - k) }
        if let dawnCl { p.scrollTex(dawnCl, 600, t * 2.5, 30, 130, k) }
        p.fillUnder(farR, SCENE_H, p.fill(mixColor(rgb(0x1C1A2E), rgb(0xC9A39C), k)))
        let town = mixColor(rgb(0x16142A), rgb(0xB89088), k)
        p.rect(236, Self.HY - 22, 44, 9, town)
        p.rect(246, Self.HY - 30, 12, 9, town)
    }

    private func drawMoon(_ p: ScenePainter, _ t: Float, _ k: Float) {
        p.drawStars(stars, t, 1 - k, 200)
        let my = 64 + k * 26
        let ma = 1 - k
        p.glow(66, my, 70, rgb(0xDFE4FF), 0.22 * ma)
        p.glow(66, my, 26, rgb(0xF4F0E2), 0.35 * ma)
        p.alpha = ma
        p.circle(66, my, 14, rgb(0xF2ECDA))
        let crater = withAlpha(0xB0A692, 0.55)
        p.circle(62, my - 3, 3.4, crater)
        p.circle(70, my + 4, 2.4, crater)
        p.circle(64, my + 6, 1.6, crater)
        p.alpha = 1
    }

    private func drawRays(_ p: ScenePainter, _ t: Float, _ sx: Float, _ sy: Float, _ k: Float) {
        p.additive = true
        let paint = p.fillShader(rayShader, 0.16 * k)
        p.save()
        p.translate(sx, sy)
        p.scale(Self.RAY_R, Self.RAY_R)
        for ri in 0..<10 {
            let an = Float(ri) * 0.63 + t * 0.035
            let wd = 0.07 + 0.03 * sinf(Float(ri) * 3.1)
            let path = CGMutablePath()
            path.moveTo(0, 0)
            path.arcDeg(-1, -1, 1, 1, (an - wd) * ScenePainter.radToDeg, 2 * wd * ScenePainter.radToDeg)
            path.close()
            p.drawPath(path, paint)
        }
        p.restore()
        p.additive = false
    }

    private func drawTreeAndRock(_ p: ScenePainter, _ t: Float, _ k: Float, _ torchI: Float) {
        if k > 0 {
            p.save(); p.translate(62, 297); p.scale(1, 0.14)
            p.glow(0, 0, 46, rgb(0x141E0A), 0.45 * k, additiveGlow: false)
            p.restore()
        }
        p.save()
        p.translate(36, 296); p.rotate(sinf(t * 0.6) * 0.006); p.translate(-36, -296)
        if k < 1, let treeN { p.bitmap(treeN, TreeBox.OX, TreeBox.OY, TreeBox.W, TreeBox.H) }
        if k > 0, let treeD { p.bitmap(treeD, TreeBox.OX, TreeBox.OY, TreeBox.W, TreeBox.H, k) }
        p.restore()
        let rw = TombGeo.ROCK_X1 - TombGeo.ROCK_X0
        let rh = TombGeo.ROCK_Y1 - TombGeo.ROCK_Y0
        if k < 1, let rockN { p.bitmap(rockN, TombGeo.ROCK_X0, TombGeo.ROCK_Y0, rw, rh) }
        if k > 0, let rockD { p.bitmap(rockD, TombGeo.ROCK_X0, TombGeo.ROCK_Y0, rw, rh, k) }
        if torchI > 0.01 {
            let fl = 0.85 + 0.15 * sinf(t * 14) + 0.07 * sinf(t * 29)
            p.glow(144, 254, 95 * fl, rgb(0xFF9440), 0.3 * torchI)
        }
    }

    private static func cloudSpec(_ light: UInt32, _ shadow: UInt32, _ ly: Float, _ alpha: Float) -> CloudSpec {
        CloudSpec(w: 600, h: 130, sx: 0.008, sy: 0.04, cover: 0.55, soft: 0.25, light: light, shadow: shadow,
                  lx: -3, ly: ly, alpha: alpha)
    }

    private static func stoneShade(_ first: UInt32) -> SceneShader {
        linearShader(-SR, -SR, SR, SR, [first, 0, withAlpha(0, 0.42)], [0, 0.55, 1])
    }
}
