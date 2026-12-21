import CoreGraphics
import Foundation

/// Ascension on the Mount of Olives. Progress -1 = Christ among the disciples ('before').
/// 0-0.9 s he lifts his hands in blessing, 0.9-4.2 s he rises into the gathering cloud, then rings
/// of light, the shafts, the two men in white coming down and doves going up.
/// SETTLED_PROGRESS = 'after', with doves circling and gold light falling.
nonisolated final class AscensionScene: SceneRenderer {
    private static let HY: Float = 246
    private static let figureBlur: Float = 1.2
    private static let figure = rgb(0xFFFDF4)
    private static let figureEdge = rgb(0xD99A34)
    private static let oliveShadow = withAlpha(0x3C4628, 0.35)
    private static let discShadow = withAlpha(0x323C1E, 0.3)
    private static let shafts: [Float] = [-70, -34, 0, 30, 68]
    private static let angelX: [Float] = [62, 240]
    private static let ringStarts: [Float] = [3.9, 4.35, 4.8]
    private static let ringDuration: Float = 1.5
    private static let doveCount = 6
    private static let moteCount = 28
    private static let discX: [Float] = [26, 48, 70, 92, 112, 128, 172, 190, 210, 232, 256]
    private static let robes: [UInt32] = [0x6B5A7A, 0x8A6A44, 0x5A6F8A, 0x7A4A3A, 0x6A7A4A, 0x8A5A6A, 0x4A5A6A, 0x9A7A4A, 0x5A4A3A, 0x6A6A8A, 0x7A5A4A]

    private let n = SceneNoise(61)
    private let hiCl: CGImage?
    private let blobsWhite: [CGImage?]
    private let blobsGold: [CGImage?]
    private let finish: SceneFinish
    private let ridge: [Float]
    private let farH: [Float]
    private let olives: [[Float]]
    private let disciples: [Disciple]
    private let sparks: [[Float]]
    private let angel = RobeStyle(robe: rgb(0xFDFBF4), mantle: rgb(0xEFE9DA), light: withAlpha(0xFFFFFF, 0.9),
                                  skin: rgb(0xE8D8C0), hood: rgb(0xFFFFFF))
    private let terraces: [CGPath]

    private let sky = vGradient(0, HY, [rgb(0x3A74B8), rgb(0x7EB2DF), rgb(0xCFE5F4), rgb(0xF6EFDC)], [0, 0.42, 0.78, 1])
    private let farFill = vGradient(HY - 20, HY + 20, [rgb(0xB8C4D4), rgb(0xC9C6B8)], [0, 1])
    private let ridgeFill = vGradient(236, SCENE_H, [rgb(0xB3BC84), rgb(0x8A9862), rgb(0x5F6E44)], [0, 0.5, 1])
    private let shaftShader = vGradient(96, 300, [rgb(0xFFF6D6), withAlpha(0xFFF6D6, 0)], [0, 1])
    private let trailShader = vGradient(0, 1, [rgb(0xFFFAE6), withAlpha(0xFFFAE6, 0)], [0, 1])

    init(_ env: SceneEnv) {
        let r = SceneRng(83)
        let noise = n
        let ridgeY: (Float) -> Float = { Self.ridgeY(noise, $0) }
        hiCl = cloudTexture(
            SceneNoise(14),
            CloudSpec(w: 600, h: 110, sx: 0.006, sy: 0.04, cover: 0.55, soft: 0.25, light: rgb(0xFFFFFF), shadow: rgb(0x9AB6D8),
                      lx: -3, ly: -4, alpha: 0.75),
            CLOUD_RES
        )
        finish = SceneFinish(grainTexture(), 0.22, 0.04, rgb(0x141E32))
        ridge = samplePoints(-4, SCENE_W + 4, 3, ridgeY)
        farH = ridgePoints(n, Self.HY, 16, 0.014, 20)
        olives = (0..<70).map { _ -> [Float] in
            let ox = r.next() * SCENE_W
            let oy = ridgeY(ox) + 8 + r.next() * 70
            return [ox, oy, 1.4 + 3.2 * clamp01((oy - 250) / 90) + r.next()]
        }.sorted { $0[1] < $1[1] }
        disciples = Self.discX.indices.map { di in
            let dx = Self.discX[di]
            let style = RobeStyle(robe: rgb(Self.robes[di]), mantle: rgb(Self.robes[(di + 4) % 11]),
                                  light: withAlpha(0xFFF0D2, 0.35), skin: rgb(0x8A5A40))
            return Disciple(x: dx, y: ridgeY(dx) + 6 + Float(di % 3) * 5, s: 1 + Float(di % 3) * 0.06, style: style)
        }
        sparks = (0..<40).map { _ in
            let dx = (r.next() - 0.5) * 30, h = 30 + r.next() * 50, ph = r.next() * 6, off = r.next() * 2
            return [dx, h, ph, off]
        }
        terraces = (0..<4).map { tl in
            let path = CGMutablePath()
            var xx: Float = 0
            while xx <= SCENE_W {
                let ty = ridgeY(xx) + 20 + Float(tl) * 18 + sinf(xx * 0.02 + Float(tl)) * 3
                if xx == 0 { path.moveTo(xx, ty) } else { path.lineTo(xx, ty) }
                xx += 6
            }
            return path
        }
        if env.needDay {
            let noises = (0..<3).map { SceneNoise(70 + $0) }
            blobsWhite = noises.map { cloudTexture($0, Self.blobSpec(rgb(0xFFFFFF), rgb(0xA4B8D4), -3, -5), CLOUD_RES) }
            blobsGold = noises.map { cloudTexture($0, Self.blobSpec(rgb(0xFFF8E4), rgb(0xF0B860), 3, 6), CLOUD_RES) }
        } else {
            blobsWhite = []
            blobsGold = []
        }
    }

    private static func ridgeY(_ n: SceneNoise, _ x: Float) -> Float {
        let d = (x - 150) / 110
        return 266 - 24 * expf(-(d * d)) - n.fbm(x * 0.02, 2, 4) * 8
    }

    /// The top of the cloud that receives him.
    var keepClearTop: Float? { 32 }

    func draw(_ p: ScenePainter, _ t: Float, _ progress: Float) {
        let pr = progress
        let rise = eio(seg(pr, 0.9, 4.2))
        let rays = sm(seg(pr, 4.0, 5.4))
        let cloudLift = seg(pr, 5.8, 14) * 18
        drawLandscape(p, t)
        let blessing = sm(seg(pr, 0, 0.9)) * (1 - rays)
        if blessing > 0 { p.glow(150, 244, 90, rgb(0xFFE9A8), 0.2 * blessing) }
        if rays > 0 { drawShafts(p, t, rays, cloudLift) }
        let fy = 226 - 150 * rise
        drawRisingFigure(p, t, pr, fy, rise)
        drawCloud(p, pr, cloudLift)
        drawRings(p, pr, cloudLift)
        drawPeople(p, pr)
        drawDoves(p, t, pr)
        drawFallingLight(p, t, pr)
        let fa = 0.42 * bell(pr, 4.1, 0.2)
        if fa > 0.01 { p.rect(0, 0, SCENE_W, SCENE_H, withAlpha(0xFFFCEE, fa)) }
        finish.draw(p, t)
    }

    private func drawLandscape(_ p: ScenePainter, _ t: Float) {
        let hy = Self.HY
        p.drawRect(0, 0, SCENE_W, SCENE_H, p.fillShader(sky))
        p.glow(250, 40, 140, rgb(0xFFFBE8), 0.35)
        if let hiCl { p.scrollTex(hiCl, 600, t * 3, 10, 120, 0.85) }
        p.fillUnder(farH, SCENE_H, p.fillShader(farFill))
        let town = withAlpha(0xB0A084, 0.6)
        p.rect(10, hy - 14, 60, 10, town); p.rect(26, hy - 24, 22, 11, town)
        p.rect(30, hy - 30, 12, 7, town); p.rect(54, hy - 20, 8, 7, town)
        p.rect(26, hy - 24, 22, 0.8, withAlpha(0xFFECC8, 0.4))
        p.fillUnder(ridge, SCENE_H, p.fillShader(ridgeFill))
        let terraceLine = p.stroke(withAlpha(0x505A32, 0.35), 0.8)
        for path in terraces { p.drawPath(path, terraceLine) }
        for o in olives {
            let s = o[2]
            p.ellipse(o[0] + s * 0.8, o[1] + s * 0.6, s * 1.3, s * 0.4, 0, p.fill(Self.oliveShadow))
            p.ellipse(o[0], o[1], s * 1.2, s * 0.9, 0, p.fill(rgb(0x6F8058)))
            p.ellipse(o[0] - s * 0.3, o[1] - s * 0.3, s * 0.6, s * 0.45, 0, p.fill(rgb(0xA7B48C)))
        }
    }

    private func drawShafts(_ p: ScenePainter, _ t: Float, _ rays: Float, _ cloudLift: Float) {
        p.additive = true
        for (si, sx) in Self.shafts.enumerated() {
            let a = rays * (0.2 + 0.06 * sinf(t * 1.2 + Float(si) * 1.7))
            let w0: Float = 10 + Float(si % 2) * 6
            let path = CGMutablePath()
            path.moveTo(150 + sx * 0.5 - w0 / 2, 96 - cloudLift)
            path.lineTo(150 + sx * 0.5 + w0 / 2, 96 - cloudLift)
            path.lineTo(150 + sx * 1.9 + w0 * 2.4, 300)
            path.lineTo(150 + sx * 1.9 - w0 * 2.4, 300)
            path.close()
            p.drawPath(path, p.fillShader(shaftShader, a))
        }
        p.additive = false
        p.glow(150, 262, 110, rgb(0xFFF2C8), 0.25 * rays)
    }

    private func drawRisingFigure(_ p: ScenePainter, _ t: Float, _ pr: Float, _ fy: Float, _ rise: Float) {
        if pr > 0.9 && pr < 6 {
            let ta = 0.3 * seg(pr, 0.9, 1.7) * (1 - seg(pr, 4.2, 6))
            if ta > 0 && fy < 250 {
                p.additive = true
                p.save(); p.translate(0, fy); p.scale(1, 250 - fy)
                p.drawRect(146, 0, 154, 1, p.fillShader(trailShader, ta))
                p.drawRect(137, 0, 163, 1, p.fillShader(trailShader, ta * 0.4))
                p.restore()
                p.additive = false
            }
        }
        // He grows smaller and sways a little as he goes up.
        let x = 150 + sinf(rise * .pi * 2) * 3
        let figA = 1 - seg(pr, 3.6, 4.3)
        if figA > 0 { drawFigure(p, t, pr, x, fy, 1 - 0.28 * rise, figA) }
        if pr > 0.3 && pr < 5.6 {
            let sfade = seg(pr, 0.3, 0.9) * (1 - seg(pr, 4.2, 5.6))
            p.additive = true
            for s in sparks {
                let ag = fmodF(t * 0.6 + s[3], 1.6) / 1.6
                let y = fy + 10 - ag * s[1] * 0.4 + ag * ag * s[1] * 0.9 * rise
                let sx = x + s[0] * (0.5 + ag * 1.3) + sinf(t * 3 + s[2]) * 3
                let size = 2.2 - ag * 1.2
                p.rect(sx, y, size, size, withAlpha(0xFFF4C8, (1 - ag) * 0.95 * sfade))
            }
            p.additive = false
        }
    }

    private func drawFigure(_ p: ScenePainter, _ t: Float, _ pr: Float, _ x: Float, _ fy: Float,
                            _ scale: Float, _ figA: Float) {
        let blessing = sm(seg(pr, 0, 0.9))
        let pulse = 0.9 + 0.1 * sinf(t * 2)
        p.glow(x, fy - 16, (62 + 16 * blessing) * pulse, rgb(0xFFE7A0), 0.34 * figA)
        p.glow(x, fy - 16, 22, rgb(0xFFFFFF), 0.35 * figA)
        p.save()
        p.translate(x, fy)
        p.scale(scale, scale)
        p.alpha = figA
        var fill = p.fill(Self.figure)
        fill.blur = Self.figureBlur
        var stroke = p.stroke(Self.figure, 3.2, round: true)
        stroke.blur = Self.figureBlur
        // A gold edge keeps him readable against the bright sky.
        let edge = p.stroke(Self.figureEdge, 2.4, round: true)
        let armEdge = p.stroke(Self.figureEdge, 5.2, round: true)
        let halo = p.stroke(Self.figureEdge, 1.3)
        p.alpha = 1
        p.drawCircle(0, -32, 8, halo)
        p.drawCircle(0, -31, 4.4, edge)
        p.drawCircle(0, -31, 4.4, fill)
        // The robe's hem moves in the air once he has left the ground.
        let flutter = sinf(t * 4) * 1.6 * seg(pr, 0.9, 1.6)
        let body = CGMutablePath()
        body.moveTo(-6, -26); body.lineTo(6, -26); body.lineTo(10 + flutter, 0)
        body.quadTo(0, 3 - flutter, -10 + flutter, 0); body.close()
        let arm = 0.4 + 0.6 * blessing
        p.drawLine(-5, -24, -14, -28 - arm * 9, armEdge)
        p.drawLine(5, -24, 14, -28 - arm * 9, armEdge)
        p.drawPath(body, edge)
        p.drawPath(body, fill)
        p.drawLine(-5, -24, -14, -28 - arm * 9, stroke)
        p.drawLine(5, -24, 14, -28 - arm * 9, stroke)
        p.restore()
    }

    private func drawCloud(_ p: ScenePainter, _ pr: Float, _ cloudLift: Float) {
        let gather = eo(seg(pr, 1.8, 3.8))
        if gather <= 0 || blobsWhite.isEmpty { return }
        let inner = clamp01(bell(pr, 4.1, 0.5) + 0.35 * seg(pr, 4.1, 5.4))
        let cy = 74 - cloudLift
        for pi in 0..<3 {
            let x: Float
            switch pi {
            case 0: x = 150 - 70 - 120 * (1 - gather)
            case 1: x = 150 + 70 + 120 * (1 - gather)
            default: x = 150
            }
            let y = pi == 2 ? cy : cy + 8
            let w: Float = pi == 2 ? 170 + 50 * gather : 200
            let h = w * 0.5
            let a = pi == 2 ? gather : min(1, gather * 1.4)
            if let white = blobsWhite[pi] { p.bitmap(white, x - w / 2, y - h / 2, w, h, a) }
            if inner > 0, let gold = blobsGold[pi] { p.bitmap(gold, x - w / 2, y - h / 2, w, h, a * inner) }
        }
        p.glow(150, cy + 10, 110, rgb(0xFFF0C0), 0.55 * inner)
    }

    /// Rings of light spreading from the cloud as it takes him.
    private func drawRings(_ p: ScenePainter, _ pr: Float, _ cloudLift: Float) {
        p.additive = true
        for start in Self.ringStarts {
            let k = seg(pr, start, start + Self.ringDuration)
            if k <= 0 || k >= 1 { continue }
            let color = withAlpha(0xFFF3CC, 0.75 * (1 - k))
            p.drawCircle(150, 78 - cloudLift, 16 + 150 * eo(k), p.stroke(color, 3.5 - 2.5 * k))
        }
        p.additive = false
    }

    private func drawPeople(_ p: ScenePainter, _ pr: Float) {
        for (di, d) in disciples.enumerated() {
            // Those nearest him look up first; the wonder spreads outward.
            let delay = Float(abs(di - 5)) * 0.13
            let heads = sm(seg(pr, 1.2 + delay, 2.1 + delay))
            p.ellipse(d.x + 4, d.y, 8, 1.6, 0, p.fill(Self.discShadow))
            let lookDir: Float = d.x < 150 ? 1 : -1
            p.robeFigure(d.x, d.y, d.s * 0.95, d.style, arm: di % 2 == 0 ? heads : 0, tilt: 0.35 * heads * lookDir)
        }
        let whites = sm(seg(pr, 4.7, 5.6))
        if whites <= 0 { return }
        let descent = (1 - eo(seg(pr, 4.7, 6.2))) * 46
        for wx in Self.angelX {
            let wy = Self.ridgeY(n, wx) + 2 - descent
            p.glow(wx, wy - 14, 26, rgb(0xFFFFFF), 0.55 * whites)
            p.alpha = whites
            p.robeFigure(wx, wy, 1.15, angel)
            p.alpha = 1
        }
    }

    /// Doves fly up from the hill, then keep circling.
    private func drawDoves(_ p: ScenePainter, _ t: Float, _ pr: Float) {
        for i in 0..<Self.doveCount {
            let fi = Float(i)
            let start = 4.8 + fi * 0.18
            let flight = eo(seg(pr, start, start + 2.2))
            if flight <= 0 { continue }
            let side: Float = i % 2 == 0 ? -1 : 1
            let homeX = 150 + side * (44 + Float(i / 2) * 34)
            let homeY = 112 + Float((i * 37) % 64)
            let x = lerpF(150 + side * 20, homeX, flight) + sinf(t * 0.45 + fi * 1.9) * 16 * flight
            let y = lerpF(244, homeY, flight) + cosf(t * 0.6 + fi) * 7 * flight
            let flap = sinf(t * 7 + fi * 2.3)
            let s = 1.15 - Float(i / 2) * 0.18
            let wings = CGMutablePath()
            wings.moveTo(x - 6 * s, y - flap * 3 * s)
            wings.quadTo(x - 2.5 * s, y - (2 + flap * 2) * s, x, y)
            wings.quadTo(x + 2.5 * s, y - (2 + flap * 2) * s, x + 6 * s, y - flap * 3 * s)
            p.drawPath(wings, p.stroke(withAlpha(0xFFFFFF, 0.95 * seg(flight, 0, 0.25)), 1.7 * s, round: true))
        }
    }

    /// Soft gold light drifting down over the hill.
    private func drawFallingLight(_ p: ScenePainter, _ t: Float, _ pr: Float) {
        let amount = seg(pr, 4.4, 5.8)
        if amount <= 0 { return }
        p.additive = true
        for i in 0..<Self.moteCount {
            let s = sparks[i]
            let ag = fmodF(t * 0.07 + s[3] * 0.5 + Float(i) * 0.037, 1)
            let x = 150 + s[0] * 8 + sinf(t * 0.8 + s[2]) * 7
            let y = 92 + ag * 190
            let a = sinf(ag * .pi) * 0.75 * amount
            p.rect(x, y, 1.7, 1.7, withAlpha(0xFFE9A0, a))
        }
        p.additive = false
    }

    private struct Disciple { let x, y, s: Float; let style: RobeStyle }

    private static func blobSpec(_ light: UInt32, _ shadow: UInt32, _ lx: Float, _ ly: Float) -> CloudSpec {
        CloudSpec(w: 220, h: 110, sx: 0.022, sy: 0.034, cover: 0.38, soft: 0.2, light: light, shadow: shadow,
                  lx: lx, ly: ly, contrast: 11, blob: true)
    }
}
