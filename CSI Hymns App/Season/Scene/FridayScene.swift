import CoreGraphics
import Foundation

/// Good Friday: three crosses on the hill under a darkened sun and a slow storm with lightning.
nonisolated final class FridayScene: SceneRenderer {
    private let n = SceneNoise(21)
    private let storm: CGImage?
    private let flash: CGImage?
    private let finish: SceneFinish
    private let hill: [Float]
    private let far: [Float]
    private let specks: [Speck]
    private let grass: [Blade]
    private let motes: [Mote]
    private let crossLeftBase: Float
    private let crossRightBase: Float
    private let crossCenterBase: Float
    private let sky = vGradient(0, 272, [rgb(0x07050B), rgb(0x1D1320), rgb(0x4A2A31), rgb(0x77453A)], [0, 0.4, 0.76, 1])
    private let hillFill = vGradient(210, SCENE_H, [rgb(0x251519), rgb(0x0B0609)], [0, 1])

    init(_ env: SceneEnv) {
        let r = SceneRng(41)
        let stormNoise = SceneNoise(9)
        storm = cloudTexture(stormNoise, Self.stormSpec(rgb(0x6C4A5A), rgb(0x140C14)), CLOUD_RES)
        flash = cloudTexture(stormNoise, Self.stormSpec(rgb(0xE6D8FF), rgb(0x5A4A7A)), CLOUD_RES)
        finish = SceneFinish(grainTexture(), 0.72, 0.08, rgb(0x08040C))
        let noise = n
        let hillY: (Float) -> Float = { Self.hillY(noise, $0) }
        hill = samplePoints(-4, SCENE_W + 4, 3, hillY)
        far = ridgePoints(n, 252, 14, 0.02, 30)
        specks = (0..<260).map { _ in
            let sx = r.next() * SCENE_W
            let sy = hillY(sx) + 4 + r.next() * (SCENE_H - hillY(sx))
            return Speck(x: sx, y: sy, light: r.next() > 0.6)
        }
        grass = (0..<110).map { _ in
            let x = r.next() * SCENE_W, h = 8 + r.next() * 26
            let lean = (r.next() - 0.5) * 8, ph = r.next() * 6
            return Blade(x: x, h: h, lean: lean, ph: ph)
        }
        motes = (0..<34).map { _ in
            let x = r.next() * SCENE_W, y = 150 + r.next() * 200
            let v = 3 + r.next() * 6, ph = r.next() * 6
            return Mote(x: x, y: y, v: v, ph: ph)
        }
        crossLeftBase = hillY(103) + 4
        crossRightBase = hillY(197) + 4
        crossCenterBase = hillY(150) + 5
    }

    /// The sun's bright core and the top of the centre cross (with its title board).
    var keepClearTop: Float? { min(Self.sunY - Self.sunCore, crossCenterBase - Self.centerCrossH - 2) }

    private static let sunY: Float = 116
    private static let sunCore: Float = 36
    private static let centerCrossH: Float = 124

    private static func hillY(_ n: SceneNoise, _ x: Float) -> Float {
        let d = (x - 150) / 72
        return 274 - 56 * expf(-(d * d)) - n.fbm(x * 0.03, 1, 4) * 12
    }

    func draw(_ p: ScenePainter, _ t: Float, _ progress: Float) {
        p.drawRect(0, 0, SCENE_W, SCENE_H, p.fillShader(sky))
        let br = 0.9 + 0.1 * sinf(t * 0.8)
        p.glow(212, Self.sunY, 110, rgb(0xE29A72), 0.26 * br)
        p.glow(212, Self.sunY, Self.sunCore, rgb(0xFFD8AA), 0.6 * br)
        p.circle(212, Self.sunY, 22, rgb(0x130B10))
        p.drawCircle(212, Self.sunY, 22, p.stroke(withAlpha(0xFFCD96, 0.6), 1.1))
        if let storm { p.scrollTex(storm, 600, t * 4, 4, 210, 0.96) }
        let lt = fmodF(t, 11)
        let f: Float = lt < 0.07 ? 1 : (lt > 0.15 && lt < 0.27 ? 0.65 : 0)
        if f > 0, let flash {
            p.additive = true
            p.scrollTex(flash, 600, t * 4, 4, 210, 0.45 * f)
            p.additive = false
        }
        p.fillUnder(far, SCENE_H, p.fill(rgb(0x3A2228)))
        let town = rgb(0x2C1A20)
        p.rect(238, 236, 50, 10, town); p.rect(244, 230, 8, 8, town); p.rect(268, 228, 9, 10, town)
        p.rect(0, 0, SCENE_W, SCENE_H, withAlpha(0, 0.3 * (0.5 - 0.5 * cosf(t / 16 * TWO_PI))))
        p.fillUnder(hill, SCENE_H, p.fillShader(hillFill))
        p.rim(hill, rgb(0xD88A66), 0.32, 1)
        let light = withAlpha(0xA0645A, 0.18)
        let dark = withAlpha(0, 0.35)
        for s in specks { p.rect(s.x, s.y, 1.2, 0.8, s.light ? light : dark) }
        cross(p, 103, crossLeftBase, 86, -0.035, false)
        cross(p, 197, crossRightBase, 86, 0.04, false)
        cross(p, 150, crossCenterBase, Self.centerCrossH, 0, true)
        drawGrassAndMotes(p, t)
        finish.draw(p, t)
    }

    private func drawGrassAndMotes(_ p: ScenePainter, _ t: Float) {
        let paint = p.stroke(rgb(0x090508), 1.2)
        let gust = sinf(t * 0.5) * 1.5
        let path = CGMutablePath()
        for g in grass {
            let sw = sinf(t * 1.3 + g.ph) * 2.2 + gust
            path.moveTo(g.x, SCENE_H + 2)
            path.quadTo(g.x + g.lean * 0.4, SCENE_H - g.h * 0.5, g.x + g.lean + sw, SCENE_H - g.h)
        }
        p.drawPath(path, paint)
        p.additive = true
        for m in motes {
            var y = m.y - fmodF(t * m.v, 200)
            if y < 120 { y += 200 }
            let a = 0.25 + 0.2 * sinf(t * 1.5 + m.ph)
            p.rect(m.x + sinf(t * 0.6 + m.ph) * 8, y, 1.3, 1.3, withAlpha(0xF0BEA0, a))
        }
        p.additive = false
    }

    private func cross(_ p: ScenePainter, _ x: Float, _ base: Float, _ h: Float, _ ang: Float, _ center: Bool) {
        p.save()
        p.translate(x, base)
        p.rotate(ang)
        let wood = rgb(0x0E080B)
        p.rect(-3.3, -h, 6.6, h + 6, wood)
        p.rect(-h * 0.32, -h * 0.78, h * 0.64, 6, wood)
        if center { p.rect(-6, -h - 2, 12, 7, rgb(0x261712)) }
        p.additive = true
        let rimC = withAlpha(0xFFA573, 0.42)
        p.rect(2.6, -h, 0.8, h, rimC)
        p.rect(-h * 0.32, -h * 0.78, h * 0.64, 0.7, rimC)
        p.rect(h * 0.32 - 0.8, -h * 0.78, 0.8, 6, rimC)
        p.additive = false
        p.restore()
    }

    private struct Speck { let x, y: Float; let light: Bool }
    private struct Blade { let x, h, lean, ph: Float }
    private struct Mote { let x, y, v, ph: Float }

    private static func stormSpec(_ light: UInt32, _ shadow: UInt32) -> CloudSpec {
        CloudSpec(w: 600, h: 210, sx: 0.007, sy: 0.016, cover: 0.36, soft: 0.32, light: light, shadow: shadow, lx: -4, ly: 3)
    }
}
