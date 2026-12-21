import CoreGraphics
import Foundation

/// Lent: the road to Jerusalem at dusk. `day` (1...40) lights one lamp per day and brings the
/// city closer; Laetare Sunday (days 22 and 23) eases the sky to rose.
nonisolated final class RoadScene: SceneRenderer {
    private static let hy: Float = 204
    private static let jx: Float = 204
    private static let roseKeep: Float = 0.94
    private static let sunHalo = rgb(0xFFAE72)
    private static let sunCore = rgb(0xFFF2CC)
    private static let lampPool = rgb(0xFFB86A)
    private static let lampGlow = rgb(0xFFC070)

    var day: Int

    private let stars: [Star]
    private let m1: [Float]
    private let m2: [Float]
    private let streak: CGImage?
    private let finish: SceneFinish
    private let pebbles: [Pebble]
    private let lamps: [Lamp]
    private let sand: [Sand]
    private let shrubs: [Shrub]
    private let shrubStems: [[Stem]]
    private let cityLights: [CityLight]
    private let roadLeft: [Float]
    private let roadRight: [Float]
    private let roadPath = CGMutablePath()
    private let ground1 = CGMutablePath()
    private let ground1Edge = CGMutablePath()
    private let ground2 = CGMutablePath()
    private let cornerL = CGMutablePath()
    private let cornerR = CGMutablePath()

    private let skyBase: SceneShader
    private let skyRose: SceneShader
    private let m1Fill: SceneShader
    private let m2Fill: SceneShader
    private let g1Fill: SceneShader
    private let g2Fill: SceneShader
    private let roadFill: SceneShader

    private var rose: Float
    private var lastT = Float.nan

    init(_ env: SceneEnv) {
        let hy = Self.hy
        day = min(max(env.lentDay, 1), 40)
        let n = SceneNoise(11)
        let r = SceneRng(23)
        stars = makeStars(r, 110, hy * 0.8)
        m1 = ridgePoints(n, hy + 2, 30, 0.008, 3)
        m2 = ridgePoints(n, hy + 16, 26, 0.013, 17)
        streak = cloudTexture(
            SceneNoise(5),
            CloudSpec(w: 600, h: 90, sx: 0.006, sy: 0.05, cover: 0.52, soft: 0.2,
                      light: rgb(0xFFD6AC), shadow: rgb(0x8A4A6C), lx: 2, ly: 4, alpha: 0.85),
            CLOUD_RES
        )
        finish = SceneFinish(grainTexture(), 0.55, 0.07, rgb(0x08040C))
        pebbles = (0..<220).map { _ in Pebble(r) }
        lamps = (0..<40).map { Lamp($0, r) }
        sand = (0..<46).map { _ in Sand(r) }
        shrubs = [Shrub(x: 22, y: SCENE_H + 2, s: 1.2), Shrub(x: 64, y: SCENE_H - 14, s: 0.8),
                  Shrub(x: 288, y: SCENE_H - 8, s: 1), Shrub(x: 258, y: SCENE_H - 30, s: 0.55)]
        shrubStems = shrubs.map { b in (0..<16).map { _ in Stem(r, b.s) } }
        cityLights = (0..<12).map { _ in
            let x = -40 + r.next() * 80
            let y = -4 - r.next() * 20
            return CityLight(x: x, y: y, ph: r.next() * 6)
        }

        skyBase = Self.skyShader(0)
        skyRose = Self.skyShader(1)
        m1Fill = vGradient(hy - 30, hy + 30, [mixColor(rgb(0xE3986E), rgb(0x6A3F5F), 0.55), mixColor(rgb(0xC07A68), rgb(0x4A2C48), 0.7)], [0, 1])
        m2Fill = vGradient(hy, hy + 40, [mixColor(rgb(0xB86E5C), rgb(0x3A2340), 0.7), rgb(0x2A1930)], [0, 1])
        g1Fill = vGradient(222, SCENE_H, [rgb(0x9C5C54), rgb(0x5A3040), rgb(0x1A1020)], [0, 0.25, 1])
        g2Fill = vGradient(262, SCENE_H, [rgb(0x7A4246), rgb(0x3C2232), rgb(0x140C16)], [0, 0.3, 1])
        roadFill = vGradient(hy, SCENE_H, [rgb(0xFFD29A), rgb(0xE2A679), rgb(0xA06A58), rgb(0x5A3A3C)], [0, 0.25, 0.7, 1])
        rose = Self.isLaetare(day) ? 1 : 0

        let count = 51
        var left = [Float](repeating: 0, count: count * 2)
        var right = [Float](repeating: 0, count: count * 2)
        for i in 0..<count {
            let s = Float(i) * 0.02
            let x = Self.roadX(s), y = Self.roadY(s), w = Self.roadW(s)
            left[i * 2] = x - w / 2; left[i * 2 + 1] = y
            right[i * 2] = x + w / 2; right[i * 2 + 1] = y
        }
        roadLeft = left
        roadRight = right
        roadPath.moveTo(left[0], left[1])
        for i in 1..<count { roadPath.lineTo(left[i * 2], left[i * 2 + 1]) }
        for i in stride(from: count - 1, through: 0, by: -1) { roadPath.lineTo(right[i * 2], right[i * 2 + 1]) }
        roadPath.close()
        ground1.moveTo(0, 240)
        ground1.cubicTo(80, 222, 150, 236, 212, 228); ground1.cubicTo(250, 223, 280, 230, 300, 226)
        Self.closeDown(ground1)
        ground1Edge.moveTo(0, 240)
        ground1Edge.cubicTo(80, 222, 150, 236, 212, 228); ground1Edge.cubicTo(250, 223, 280, 230, 300, 226)
        ground2.moveTo(0, 282)
        ground2.cubicTo(70, 262, 140, 276, 196, 268); ground2.cubicTo(250, 262, 280, 268, 300, 272)
        Self.closeDown(ground2)
        cornerL.moveTo(0, 318); cornerL.cubicTo(40, 306, 80, 320, 110, SCENE_H); cornerL.lineTo(0, SCENE_H); cornerL.close()
        cornerR.moveTo(300, 300); cornerR.cubicTo(270, 304, 250, 330, 244, SCENE_H); cornerR.lineTo(300, SCENE_H); cornerR.close()
    }

    func draw(_ p: ScenePainter, _ t: Float, _ progress: Float) {
        let d = day
        let dt: Float = lastT.isNaN ? 0 : clampTo(t - lastT, 0, 1)
        lastT = t
        let target: Float = Self.isLaetare(d) ? 1 : 0
        rose += (target - rose) * (1 - powf(Self.roseKeep, dt * 60))
        drawSky(p, t)
        drawCity(p, t, d)
        drawGround(p)
        drawLamps(p, t, d)
        drawForeground(p, t)
        finish.draw(p, t)
    }

    private func drawSky(_ p: ScenePainter, _ t: Float) {
        let hy = Self.hy, jx = Self.jx
        p.drawRect(0, 0, SCENE_W, hy + 30, p.fillShader(skyBase))
        if rose > 0.002 { p.drawRect(0, 0, SCENE_W, hy + 30, p.fillShader(skyRose, rose)) }
        p.drawStars(stars, t, 1, hy * 0.8)
        p.glow(jx, hy - 2, 170, Self.sunHalo, 0.42)
        p.glow(jx, hy - 2, 46, Self.sunCore, 0.75)
        p.circle(jx, hy + 1, 12, rgb(0xFFE6B8))
        if let streak { p.scrollTex(streak, 600, t * 3, hy - 132, 110, 0.8) }
        p.fillUnder(m1, SCENE_H, p.fillShader(m1Fill))
        p.rim(m1, rgb(0xFFC896), 0.4, 0.9)
    }

    private func drawCity(_ p: ScenePainter, _ t: Float, _ d: Int) {
        let hy = Self.hy, jx = Self.jx
        let k = 0.55 + 0.6 * Float(d) / 40
        p.save()
        p.translate(jx, hy + 13)
        p.scale(k, k)
        let wall = rgb(0x2C1B2E)
        p.rect(-48, -13, 96, 14, wall)
        var cx: Float = -48
        while cx < 48 { p.rect(cx, -16, 2.6, 3, wall); cx += 5 }
        p.rect(-46, -25, 10, 13, wall); p.rect(37, -27, 11, 15, wall); p.rect(-20, -33, 8, 21, wall)
        p.rect(-4, -36, 34, 24, wall); p.rect(5, -46, 16, 11, wall); p.rect(-8, -38, 42, 3, wall)
        p.additive = true
        let edge = withAlpha(0xFFBE82, 0.55)
        p.rect(-4, -36.6, 34, 0.8, edge); p.rect(5, -46.6, 16, 0.8, edge)
        p.rect(-48, -13.6, 96, 0.6, edge); p.rect(37, -27.6, 11, 0.7, edge)
        for l in cityLights {
            let f = 0.6 + 0.4 * sinf(t * 2.3 + l.ph)
            p.rect(l.x, l.y, 1.2, 1.2, withAlpha(0xFFC46E, 0.75 * f))
        }
        p.additive = false
        p.restore()
        p.glow(jx + 13 * k, hy + 13 - 40 * k, 24 * k, rgb(0xFFD890), 0.35)
    }

    private func drawGround(_ p: ScenePainter) {
        p.fillUnder(m2, SCENE_H, p.fillShader(m2Fill))
        p.rim(m2, rgb(0xFFA878), 0.3, 0.8)
        p.drawPath(ground1, p.fillShader(g1Fill))
        p.additive = true
        p.drawPath(ground1Edge, p.stroke(withAlpha(0xFFAA78, 0.35), 1))
        p.additive = false
        p.drawPath(ground2, p.fillShader(g2Fill))
        p.drawPath(roadPath, p.fillShader(roadFill))
        let edge = p.stroke(withAlpha(0x1E0E18, 0.45), 1.6)
        p.polyline(roadLeft, edge)
        p.polyline(roadRight, edge)
        for pb in pebbles { p.rect(pb.x, pb.y, pb.size, pb.size * 0.6, pb.color) }
    }

    private func drawLamps(_ p: ScenePainter, _ t: Float, _ d: Int) {
        for i in lamps.indices.reversed() {
            let lp = lamps[i]
            let sc = lp.sc
            let lit = i < d
            let fl = 0.86 + 0.1 * sinf(t * 9 + lp.ph) + 0.06 * sinf(t * 23 + lp.ph * 2)
            if lit {
                p.save(); p.translate(lp.x, lp.y); p.scale(1, 0.32)
                p.glow(0, 0, 34 * sc * fl, Self.lampPool, 0.42)
                p.restore()
                p.glow(lp.x, lp.y - 11 * sc, 30 * sc * fl, Self.lampGlow, 0.5)
            }
            let dark = rgb(0x1B1018)
            p.rect(lp.x - 1.3 * sc, lp.y - 10 * sc, 2.6 * sc, 10 * sc, dark)
            p.ellipse(lp.x, lp.y - 10 * sc, 3.4 * sc, 1.3 * sc, 0, p.fill(dark))
            if lit { p.flame(lp.x, lp.y - 10.6 * sc, 6.5 * sc * fl, 2.2 * sc, rgb(0xFFCF7A), rgb(0xFFF6D8)) }
        }
    }

    private func drawForeground(_ p: ScenePainter, _ t: Float) {
        p.additive = true
        for g in sand {
            let x = fmodF(g.x + t * g.v, SCENE_W + 20) - 10
            let a = 0.18 + 0.12 * sinf(t * 2 + g.ph)
            p.rect(x, g.y + sinf(t + g.ph) * 2, g.l, 0.7, withAlpha(0xFFC896, a))
        }
        p.additive = false
        p.drawPath(cornerL, p.fill(rgb(0x120A12)))
        p.drawPath(cornerR, p.fill(rgb(0x120A12)))
        for bi in shrubs.indices {
            let b = shrubs[bi]
            let paint = p.stroke(rgb(0x0D070D), 0.9 * b.s)
            for st in shrubStems[bi] {
                let a = st.ang + sinf(t * 1.4 + st.ph) * 0.06
                let path = CGMutablePath()
                path.moveTo(b.x, b.y)
                path.quadTo(b.x + cosf(a) * st.len * 0.5 + 2, b.y + sinf(a) * st.len * 0.5,
                            b.x + cosf(a) * st.len, b.y + sinf(a) * st.len)
                p.drawPath(path, paint)
            }
        }
    }

    private struct Pebble {
        let x, y, size: Float
        let color: UInt32
        init(_ r: SceneRng) {
            let s = powf(r.next(), 1.4) * 0.92
            let u = r.next() - 0.5
            let z = r.next()
            x = RoadScene.roadX(s) + u * RoadScene.roadW(s) * 0.9
            y = RoadScene.roadY(s)
            size = (1 - s) * 1.5 + 0.2
            color = z > 0.5 ? withAlpha(0x3C2028, 0.45) : withAlpha(0xFFDCAA, 0.25)
        }
    }

    private struct Lamp {
        let ph, x, y, sc: Float
        init(_ i: Int, _ r: SceneRng) {
            ph = r.next() * 6
            let s = 0.04 + 0.88 * powf(Float(i) / 39, 0.78)
            let side: Float = i % 2 == 1 ? 1 : -1
            x = RoadScene.roadX(s) + side * (RoadScene.roadW(s) / 2 + 3 + 10 * (1 - s))
            y = RoadScene.roadY(s)
            sc = 0.22 + 1.15 * powf(1 - s, 1.3)
        }
    }

    private struct Sand {
        let x, y, v, l, ph: Float
        init(_ r: SceneRng) {
            x = r.next() * SCENE_W
            y = RoadScene.hy + 30 + r.next() * (SCENE_H - RoadScene.hy - 30)
            v = 8 + r.next() * 20
            l = 2 + r.next() * 6
            ph = r.next() * 6
        }
    }

    private struct Shrub { let x, y, s: Float }

    private struct Stem {
        let ang, len, ph: Float
        init(_ r: SceneRng, _ s: Float) {
            ang = -PI_F / 2 + (r.next() - 0.5) * 1.8
            len = (10 + r.next() * 16) * s
            ph = r.next() * 6
        }
    }

    private struct CityLight { let x, y, ph: Float }

    private static func isLaetare(_ d: Int) -> Bool { d == 22 || d == 23 }

    static func roadX(_ s: Float) -> Float { 150 + 78 * sinf(s * 3.4 + 0.9) * powf(1 - s, 0.9) + (jx - 150) * s * s }
    static func roadY(_ s: Float) -> Float { hy + 6 + (SCENE_H - hy - 6) * powf(1 - s, 2.1) }
    static func roadW(_ s: Float) -> Float { 74 * powf(1 - s, 1.7) + 1.5 }

    private static func skyShader(_ rose: Float) -> SceneShader {
        vGradient(0, hy + 12, [
            mixColor(rgb(0x0E0A1D), rgb(0x251433), rose),
            mixColor(rgb(0x2A1C45), rgb(0x5C2E5C), rose),
            mixColor(rgb(0x7D4769), rgb(0xC66B8F), rose),
            mixColor(rgb(0xD8825E), rgb(0xEE8F8D), rose),
            mixColor(rgb(0xF7BA76), rgb(0xF9BB9E), rose),
        ], [0, 0.38, 0.66, 0.87, 1])
    }

    private static func closeDown(_ path: CGMutablePath) {
        path.lineTo(300, SCENE_H)
        path.lineTo(0, SCENE_H)
        path.close()
    }
}
