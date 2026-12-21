import CoreGraphics
import Foundation

/// Eastertide: the road to Emmaus at sunset, three travellers walking toward the village.
nonisolated final class EmmausScene: SceneRenderer {
    private static let HY: Float = 226
    private static let walkerSkin = rgb(0x6A4030)
    private static let walkerLight = withAlpha(0xFFBE82, 0.55)

    private let cloud: CGImage?
    private let finish: SceneFinish
    private let h1: [Float]
    private let h2: [Float]
    private let houses: [House]
    private let groves: [[Float]]
    private let roadBase: Float
    private let flowers: [Flower]
    private let motes: [[Float]]
    private let cypress: [[Float]] = [[124, 40, 270], [136, 30, 268], [186, 26, 262], [290, 34, 262]]
    private let walkers: [RobeStyle] = [
        RobeStyle(robe: rgb(0x4A3446), mantle: rgb(0x6A4A3E), light: walkerLight, staff: true, skin: walkerSkin),
        RobeStyle(robe: rgb(0x5A3A30), mantle: rgb(0x3E3048), light: walkerLight, skin: walkerSkin),
        RobeStyle(robe: rgb(0xECE2D2), mantle: rgb(0xC9B89C), light: withAlpha(0xFFE6BE, 0.9), skin: walkerSkin),
    ]
    private let walkerOffsets: [Float] = [0, 0.022, 0.046]
    private let roadPath = CGMutablePath()
    private let fieldPath = CGMutablePath()

    private let sky = vGradient(0, HY, [rgb(0x45498A), rgb(0x9A6C92), rgb(0xE68E6C), rgb(0xF8B96C), rgb(0xFFDA94)], [0, 0.34, 0.62, 0.86, 1])
    private let h1Fill = vGradient(HY - 34, HY + 30, [mixColor(rgb(0xF6B07A), rgb(0x8C5A6A), 0.45), mixColor(rgb(0xE4A07A), rgb(0x7A4A5A), 0.6)], [0, 1])
    private let h2Fill = vGradient(HY, HY + 60, [rgb(0xC27A5C), rgb(0x6A3C3E)], [0, 1])
    private let fieldFill = vGradient(252, SCENE_H, [rgb(0xB67A54), rgb(0x7A4A3A), rgb(0x3A2228)], [0, 0.4, 1])
    private let roadFill = vGradient(230, SCENE_H, [rgb(0xFFDCA0), rgb(0xEAB680), rgb(0xA06A4C)], [0, 0.4, 1])

    init(_ env: SceneEnv) {
        let n = SceneNoise(41)
        let r = SceneRng(55)
        cloud = cloudTexture(
            SceneNoise(8),
            CloudSpec(w: 600, h: 110, sx: 0.006, sy: 0.045, cover: 0.5, soft: 0.22, light: rgb(0xFFE2B4), shadow: rgb(0xB4607C),
                      lx: -3, ly: 4, alpha: 0.85),
            CLOUD_RES
        )
        finish = SceneFinish(grainTexture(), 0.45, 0.06, rgb(0x1E0A14))
        h1 = ridgePoints(n, Self.HY + 2, 34, 0.01, 2)
        let h2 = ridgePoints(n, Self.HY + 22, 24, 0.016, 9)
        self.h2 = h2
        let specs: [(Float, Float, Float, Bool)] = [(228, 12, 8, true), (206, 14, 11, false), (220, 18, 16, false),
                                                    (238, 13, 10, false), (251, 17, 13, false), (266, 12, 9, false)]
        houses = specs.map { s in
            House(x: s.0, w: s.1, h: s.2, back: s.3, base: yAt(h2, s.0 + s.1 / 2) + 3 - (s.3 ? 8 : 0))
        }
        groves = (0..<70).map { _ in
            let gx = r.next() * SCENE_W
            let gy = yAt(h2, gx) + 4 + r.next() * 18
            return [gx, gy, 1 + r.next() * 2]
        }
        let base = yAt(h2, 232) + 10
        roadBase = base
        flowers = (0..<80).map { _ in Flower(r) }.sorted { $0.y < $1.y }
        motes = (0..<40).map { _ in
            let x = r.next() * SCENE_W, y = 120 + r.next() * 200, v = 2 + r.next() * 5, ph = r.next() * 6
            return [x, y, v, ph]
        }
        let count = 51
        var left = [Float](repeating: 0, count: count * 2)
        var right = [Float](repeating: 0, count: count * 2)
        for i in 0..<count {
            let s = Float(i) * 0.02
            let x = Self.roadX(s), y = Self.roadY(s, base), w = Self.roadW(s)
            left[i * 2] = x - w / 2; left[i * 2 + 1] = y
            right[i * 2] = x + w / 2; right[i * 2 + 1] = y
        }
        roadPath.moveTo(left[0], left[1])
        for i in 1..<count { roadPath.lineTo(left[i * 2], left[i * 2 + 1]) }
        for i in stride(from: count - 1, through: 0, by: -1) { roadPath.lineTo(right[i * 2], right[i * 2 + 1]) }
        roadPath.close()
        fieldPath.moveTo(0, 268); fieldPath.cubicTo(90, 252, 200, 266, 300, 254)
        fieldPath.lineTo(300, SCENE_H); fieldPath.lineTo(0, SCENE_H); fieldPath.close()
    }

    func draw(_ p: ScenePainter, _ t: Float, _ progress: Float) {
        let hy = Self.HY
        p.drawRect(0, 0, SCENE_W, SCENE_H, p.fillShader(sky))
        p.glow(74, hy - 12, 220, rgb(0xFFAC6C), 0.55)
        p.glow(74, hy - 12, 54, rgb(0xFFF2CC), 0.9)
        p.circle(74, hy - 12, 15, rgb(0xFFF4DC))
        if let cloud { p.scrollTex(cloud, 600, t * 2.2, 40, 120, 0.95) }
        p.fillUnder(h1, SCENE_H, p.fillShader(h1Fill))
        p.rim(h1, rgb(0xFFD2A0), 0.4, 0.9)
        p.fillUnder(h2, SCENE_H, p.fillShader(h2Fill))
        p.rim(h2, rgb(0xFFBE8A), 0.35, 0.9)
        drawVillage(p, t)
        p.drawPath(fieldPath, p.fillShader(fieldFill))
        p.drawPath(roadPath, p.fillShader(roadFill))
        drawCypress(p)
        drawWalkers(p, t)
        drawFlowers(p, t)
        p.additive = true
        for m in motes {
            let x = fmodF(m[0] + t * m[2], SCENE_W)
            let y = m[1] + sinf(t * 0.7 + m[3]) * 8
            p.rect(x, y, 1.4, 1.4, withAlpha(0xFFD6A0, 0.28 + 0.2 * sinf(t * 2 + m[3])))
        }
        p.additive = false
        finish.draw(p, t)
    }

    private func drawVillage(_ p: ScenePainter, _ t: Float) {
        let shade = withAlpha(0x462E28, 0.55)
        let lit = withAlpha(0xFFBE8C, 0.25)
        for g in groves {
            p.ellipse(g[0], g[1], g[2] * 1.4, g[2], 0, p.fill(shade))
            p.rect(g[0] - g[2], g[1] - g[2] * 0.8, g[2] * 0.7, 0.6, lit)
        }
        for (hi, hs) in houses.enumerated() {
            let bx = hs.x, by = hs.base
            p.rect(bx, by - hs.h, hs.w, hs.h, hs.back ? rgb(0x8A5446) : rgb(0x9E604A))
            p.rect(bx, by - hs.h, 2.4, hs.h, rgb(0xE8A476))
            p.rect(bx - 1, by - hs.h - 1.4, hs.w + 2, 1.6, rgb(0x6A3A34))
            if hi % 2 == 1 {
                let f = 0.75 + 0.25 * sinf(t * 2 + Float(hi))
                p.rect(bx + hs.w * 0.55, by - hs.h * 0.6, 2.2, 2.4, withAlpha(0xFFC86E, f))
                p.glow(bx + hs.w * 0.55 + 1, by - hs.h * 0.6 + 1, 7, rgb(0xFFC070), 0.4 * f)
            }
        }
        let ch = houses[2]
        for w in 0..<7 {
            let age = fmodF(t * 0.18 + Float(w) / 7, 1)
            let wy = ch.base - ch.h - age * 40
            let wx = ch.x + 12 + sinf(age * 5 + t * 0.3) * 4 + age * 10
            p.circle(wx, wy, 2 + age * 6, withAlpha(0xE6D2C8, 0.16 * (1 - age)))
        }
    }

    private func drawCypress(_ p: ScenePainter) {
        for cy in cypress {
            let x = cy[0], h = cy[1], by = cy[2]
            let body = CGMutablePath()
            body.moveTo(x, by - h); body.quadTo(x + 6, by - h * 0.5, x + 3.5, by)
            body.lineTo(x - 3.5, by); body.quadTo(x - 6, by - h * 0.5, x, by - h)
            p.drawPath(body, p.fill(rgb(0x2E1A20)))
            p.additive = true
            let edge = CGMutablePath()
            edge.moveTo(x, by - h); edge.quadTo(x - 6, by - h * 0.5, x - 3.5, by)
            p.drawPath(edge, p.stroke(withAlpha(0xFFAA6E, 0.4), 0.8))
            p.additive = false
        }
    }

    private func drawWalkers(_ p: ScenePainter, _ t: Float) {
        let cyc = fmodF(t * 0.012, 1)
        let fade = clamp01(sinf(cyc * PI_F) * 4)
        for fi in walkers.indices {
            let ff = Float(fi)
            let sPos = 0.22 + cyc * 0.2 + walkerOffsets[fi]
            let qx = Self.roadX(sPos)
            let qy = Self.roadY(sPos, roadBase)
            let sc = 1.25 * (1 - sPos) + 0.25
            let bob = abs(sinf(t * 3.2 + ff * 1.1)) * 0.7 * sc
            let fx = qx + (ff - 1) * 3 * sc
            p.alpha = fade
            p.ellipse(fx + 16 * sc, qy, 18 * sc, 1.8 * sc, -0.12, p.fill(withAlpha(0x281218, 0.35)))
            p.robeFigure(fx, qy - bob, sc, walkers[fi])
            p.alpha = 1
        }
    }

    private func drawFlowers(_ p: ScenePainter, _ t: Float) {
        for fl in flowers {
            let sw = sinf(t * 1.3 + fl.ph) * 1.4 * fl.s
            p.drawLine(fl.x, fl.y + 8 * fl.s, fl.x + sw, fl.y, p.stroke(rgb(0x4A5A2A), 0.8 * fl.s))
            let petal = p.fill(fl.color)
            for pp in 0..<5 {
                let a = Float(pp) * 1.256
                p.ellipse(fl.x + sw + cosf(a) * 1.8 * fl.s, fl.y + sinf(a) * 1.4 * fl.s, 1.7 * fl.s, 1.2 * fl.s, a, petal)
            }
            p.circle(fl.x + sw, fl.y, 0.9 * fl.s, rgb(0x1A1014))
        }
    }

    private struct House { let x, w, h: Float; let back: Bool; let base: Float }

    private struct Flower {
        let x, y, s, ph: Float
        let color: UInt32
        init(_ r: SceneRng) {
            x = r.next() * SCENE_W
            y = 300 + r.next() * 60
            s = 0.6 + r.next() * 0.8
            ph = r.next() * 6
            color = r.next() > 0.25 ? rgb(0xD43A3A) : rgb(0xF2ECE6)
        }
    }

    private static func roadX(_ s: Float) -> Float { 40 + 190 * s + 44 * sinf(s * 3.1) * (1 - s) }
    private static func roadY(_ s: Float, _ base: Float) -> Float { base + (SCENE_H - base) * powf(1 - s, 2) }
    private static func roadW(_ s: Float) -> Float { 50 * powf(1 - s, 1.6) + 1.5 }
}
