import CoreGraphics
import Foundation

/// Eastertide: breakfast by the Sea of Galilee, a fishing boat and a charcoal fire on the shore.
nonisolated final class GalileeScene: SceneRenderer {
    private static let HY: Float = 194
    private static let SEA: Float = 270
    private static let wisps = 10
    private static let pebbleDark = withAlpha(0x5A4638, 0.45)
    private static let pebbleLight = withAlpha(0xFFF0DC, 0.3)
    private static let bread: [[Float]] = [[224, 316], [231, 318], [227, 321]]

    private let n = SceneNoise(51)
    private let cloud: CGImage?
    private let finish: SceneFinish
    private let hills: [Float]
    private let ripples: [[Float]]
    private let glints: [[Float]]
    private let embers: [[Float]]
    private let pebbles: [[Float]]
    private let boat = GalileeBoat()

    private let sky = vGradient(0, HY, [rgb(0x7894C4), rgb(0xC7B2C4), rgb(0xF6C8A4), rgb(0xFFDCAA)], [0, 0.45, 0.8, 1])
    private let hillFill = vGradient(HY - 30, HY, [rgb(0x8A86AA), rgb(0xB9A2B2)], [0, 1])
    private let seaFill = vGradient(HY, SEA, [rgb(0xE2BCA8), rgb(0xA3AEC4), rgb(0x6584A6), rgb(0x3C5C80)], [0, 0.12, 0.55, 1])
    private let sunPath = linearShader(0, HY, 0, SEA, [withAlpha(0xFFDCAA, 0.55), withAlpha(0xFFDCAA, 0.05)])
    private let shoreFill = vGradient(SEA, SCENE_H, [rgb(0xB7A48A), rgb(0xD9C09A), rgb(0x9A7E60)], [0, 0.08, 1])

    init(_ env: SceneEnv) {
        let r = SceneRng(61)
        let hy = Self.HY, sea = Self.SEA
        cloud = cloudTexture(
            SceneNoise(12),
            CloudSpec(w: 600, h: 100, sx: 0.007, sy: 0.05, cover: 0.55, soft: 0.2, light: rgb(0xFFF3E2), shadow: rgb(0xD89A9E),
                      lx: -2, ly: 4, alpha: 0.75),
            CLOUD_RES
        )
        finish = SceneFinish(grainTexture(), 0.36, 0.05, rgb(0x141428))
        hills = ridgePoints(n, hy, 26, 0.012, 4)
        ripples = (0..<56).map { _ in
            let y = hy + 4 + powf(r.next(), 1.5) * (sea - hy - 6)
            let x = r.next() * SCENE_W, w = 6 + r.next() * 22, ph = r.next() * 6
            return [y, x, w, ph]
        }
        glints = (0..<70).map { _ in
            let y = hy + 2 + powf(r.next(), 1.3) * (sea - hy - 4)
            let u = r.next() - 0.5, ph = r.next() * 6
            return [y, u, ph]
        }
        embers = (0..<26).map { _ in
            let v = 14 + r.next() * 20, ph = r.next() * 6, off = r.next() * 40, dx = (r.next() - 0.5) * 10
            return [v, ph, off, dx]
        }
        pebbles = (0..<160).map { _ in
            let x = r.next() * SCENE_W, y = sea + 6 + r.next() * (SCENE_H - sea)
            let s = 0.6 + r.next() * 1.6, k = r.next()
            return [x, y, s, k]
        }
    }

    func draw(_ p: ScenePainter, _ t: Float, _ progress: Float) {
        let hy = Self.HY, sea = Self.SEA
        p.drawRect(0, 0, SCENE_W, hy + 2, p.fillShader(sky))
        p.glow(230, hy - 4, 180, rgb(0xFFCF8C), 0.5)
        p.glow(230, hy - 4, 44, rgb(0xFFF6DC), 0.85)
        p.drawArc(217, hy - 15, 243, hy + 11, 180, 180, p.fill(rgb(0xFFF6E0)))
        if let cloud { p.scrollTex(cloud, 600, t * 2, 30, 110, 0.9) }
        p.fillUnder(hills, hy + 2, p.fillShader(hillFill))
        p.rim(hills, rgb(0xFFD6B0), 0.35, 0.8)
        p.drawRect(0, hy, SCENE_W, sea + 4, p.fillShader(seaFill))
        drawWater(p, t)
        if let cloud { p.scrollTex(cloud, 600, -t * 4, hy - 4, 26, 0.22) }
        let rock = sinf(t * 1.1) * 0.03
        let by = 238 + sinf(t * 1.1 + 1) * 0.8
        p.save(); p.translate(92, by + 16); p.scale(1, -0.7); p.rotate(-rock)
        p.alpha = 0.28; boat.draw(p); p.alpha = 1
        p.restore()
        p.save(); p.translate(92, by); p.rotate(rock); boat.draw(p); p.restore()
        drawShore(p, t)
        drawFire(p, t)
        for gi in 0..<3 {
            let fg = Float(gi)
            let gx = SCENE_W + 20 - fmodF(t * 14 + fg * 120, 380)
            let gy = 70 + fg * 18 + sinf(t * 0.6 + fg) * 5
            p.bird(gx, gy, 0.8, t * 0.7, fg * 2, withAlpha(0x46465A, 0.65))
        }
        finish.draw(p, t)
    }

    private func drawWater(_ p: ScenePainter, _ t: Float) {
        let hy = Self.HY, sea = Self.SEA
        p.additive = true
        let path = CGMutablePath()
        path.moveTo(222, hy); path.lineTo(238, hy); path.lineTo(262, sea); path.lineTo(198, sea); path.close()
        p.drawPath(path, p.fillShader(sunPath))
        for g in glints {
            let a = 0.5 + 0.5 * sinf(t * 4 + g[2])
            let wd = 3 + (g[0] - hy) * 0.25
            p.rect(230 + g[1] * (10 + (g[0] - hy) * 0.6) - wd / 2, g[0], wd, 0.8, withAlpha(0xFFF0D2, a * 0.7))
        }
        for rp in ripples {
            let x = rp[1] + sinf(t * 0.5 + rp[3]) * 10
            let a = 0.12 + 0.1 * sinf(t * 1.6 + rp[3])
            p.rect(x, rp[0], rp[2] * (0.4 + (rp[0] - hy) / 80), 0.7, withAlpha(0xE1EEFF, a))
        }
        p.additive = false
    }

    private func drawShore(_ p: ScenePainter, _ t: Float) {
        let sea = Self.SEA
        let path = CGMutablePath()
        path.moveTo(0, sea + 2)
        var xx: Float = 0
        while xx <= SCENE_W { path.lineTo(xx, sea + sinf(xx * 0.05 + t * 0.9) * 1.4 - xx * 0.02); xx += 6 }
        path.lineTo(SCENE_W, SCENE_H); path.lineTo(0, SCENE_H); path.close()
        p.drawPath(path, p.fillShader(shoreFill))
        p.additive = true
        let foam = CGMutablePath()
        xx = 0
        let swell = sinf(t * 1.2) * 1.2
        while xx <= SCENE_W {
            let yy = sea + 1 + sinf(xx * 0.05 + t * 0.9) * 1.4 - xx * 0.02 + swell
            if xx == 0 { foam.moveTo(xx, yy) } else { foam.lineTo(xx, yy) }
            xx += 6
        }
        p.drawPath(foam, p.stroke(withAlpha(0xFFFFFF, 0.45), 1))
        p.additive = false
        for pb in pebbles {
            let col = pb[3] > 0.6 ? Self.pebbleDark : Self.pebbleLight
            p.ellipse(pb[0], pb[1], pb[2], pb[2] * 0.6, 0, p.fill(col))
        }
    }

    private func drawFire(_ p: ScenePainter, _ t: Float) {
        let fx: Float = 198, fy: Float = 312
        let fl = 0.85 + 0.15 * sinf(t * 11) + 0.08 * sinf(t * 27)
        p.save(); p.translate(fx, fy + 4); p.scale(1, 0.4)
        p.glow(0, 0, 80 * fl, rgb(0xFF8A3A), 0.42)
        p.restore()
        p.glow(fx, fy - 6, 46 * fl, rgb(0xFFA850), 0.45)
        for si in 0..<8 {
            let a = Float(si) / 8 * TWO_PI
            p.ellipse(fx + cosf(a) * 16, fy + sinf(a) * 5, 4.4, 3, 0, p.fill(si % 2 == 1 ? rgb(0x5A5048) : rgb(0x6C6056)))
        }
        for si in 0..<9 {
            let cf = 0.6 + 0.4 * sinf(t * 5 + Float(si) * 1.7)
            let red = UInt32(Int(200 + 55 * cf)) & 0xFF
            let green = UInt32(Int(60 + 60 * cf)) & 0xFF
            let coal: UInt32 = 0xFF00_0000 | (red << 16) | (green << 8) | 30
            p.ellipse(fx - 9 + Float(si % 5) * 4.5, fy - 1 + Float((si * 7) % 3), 2.6, 1.6, 0, p.fill(coal))
        }
        p.flame(fx - 4, fy - 1, 11 * fl, 3.4, withAlpha(0xFF963C, 0.9), withAlpha(0xFFE6A0, 0.95))
        p.flame(fx + 5, fy - 1, 8 * (1.8 - fl), 2.8, withAlpha(0xFF963C, 0.85), withAlpha(0xFFE6A0, 0.9))
        p.ellipse(fx - 3, fy - 5, 6, 1.6, 0.1, p.fill(rgb(0xB88A58)))
        p.quad(fx + 3, fy - 5, fx + 6, fy - 7, fx + 6, fy - 3, fx + 3, fy - 5, rgb(0xB88A58))
        for b in Self.bread {
            p.ellipse(b[0], b[1], 5, 3.2, 0, p.fill(rgb(0xD6A05A)))
            p.rect(b[0] - 3, b[1] - 2, 3, 0.8, withAlpha(0xFFDCAA, 0.5))
        }
        drawSmokeAndEmbers(p, t, fx, fy)
    }

    private func drawSmokeAndEmbers(_ p: ScenePainter, _ t: Float, _ fx: Float, _ fy: Float) {
        for w in 0..<Self.wisps {
            let ag = fmodF(t * 0.16 + Float(w) / 10, 1)
            let wy = fy - 10 - ag * 110
            let wx = fx + n.n(Float(w) * 3.1, t * 0.3) * 14 - 7 + ag * 26
            p.circle(wx, wy, 2.4 + ag * 9, withAlpha(0xDCD6D2, 0.16 * (1 - ag)))
        }
        p.additive = true
        for e in embers {
            let ag = fmodF(t * e[0] + e[2], 60) / 60
            let ey = fy - 6 - ag * 60
            let ex = fx + e[3] + sinf(t * 2 + e[1]) * 4 * ag
            p.rect(ex, ey, 1.2, 1.2, withAlpha(0xFFAA50, 0.9 * (1 - ag)))
        }
        p.additive = false
    }
}

/// The disciples' fishing boat with sail, two figures and a net full of fish (mockup boat()).
nonisolated final class GalileeBoat {
    private let fisherA = RobeStyle(robe: rgb(0x3A3A4A), mantle: rgb(0x5A4A3A))
    private let fisherB = RobeStyle(robe: rgb(0x5A3A32), mantle: rgb(0x3A3040))

    /// Draws the boat around the current origin (waterline at y = 0).
    func draw(_ p: ScenePainter) {
        let hull = CGMutablePath()
        hull.moveTo(-34, -6); hull.lineTo(34, -6); hull.quadTo(30, 6, 22, 8)
        hull.lineTo(-24, 8); hull.quadTo(-32, 4, -34, -6)
        p.drawPath(hull, p.fill(rgb(0x5A3A26)))
        p.rect(-32, -6, 64, 2, rgb(0x7A5236))
        p.rect(-26, 1, 50, 0.8, withAlpha(0, 0.25))
        sail(p)
        p.robeFigure(-18, -6, 0.75, fisherA, arm: 1)
        p.robeFigure(12, -6, 0.75, fisherB)
        net(p)
    }

    private func sail(_ p: ScenePainter) {
        let mast = rgb(0x4A3020)
        p.drawLine(-2, -6, -2, -48, p.stroke(mast, 1.6))
        p.drawLine(-2, -46, 24, -14, p.stroke(mast, 1))
        let cloth = CGMutablePath()
        cloth.moveTo(-1, -44); cloth.quadTo(10, -30, 22, -15); cloth.lineTo(-1, -15); cloth.close()
        p.drawPath(cloth, p.fill(rgb(0xEFE4D0)))
        let lit = CGMutablePath()
        lit.moveTo(-1, -44); lit.quadTo(10, -30, 22, -15); lit.lineTo(16, -15)
        lit.quadTo(8, -28, -1, -40); lit.close()
        p.drawPath(lit, p.fill(withAlpha(0xFFDCB4, 0.5)))
    }

    private func net(_ p: ScenePainter) {
        let line = p.stroke(withAlpha(0xE6DCC8, 0.75), 0.6)
        let rope = CGMutablePath()
        rope.moveTo(30, -4); rope.quadTo(44, 6, 56, 10)
        p.drawPath(rope, line)
        for k in 0..<6 {
            let fk = Float(k)
            p.drawLine(32 + fk * 4, -2 + fk * 2, 30 + fk * 4, 10, line)
        }
        for k in 0..<4 { p.circle(36 + Float(k) * 6, 3 + Float(k) * 2, 1.1, rgb(0xD8B060)) }
    }
}
