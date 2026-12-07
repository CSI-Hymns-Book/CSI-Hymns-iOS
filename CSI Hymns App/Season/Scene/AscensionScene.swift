import CoreGraphics
import Foundation

/// Ascension on the Mount of Olives. Progress -1 = Christ among the disciples ('before'),
/// 0...4.6 s = he rises and the cloud gathers, SETTLED_PROGRESS = 'after' with the two men in white.
nonisolated final class AscensionScene: SceneRenderer {
    private static let HY: Float = 246
    private static let figureBlur: Float = 1.2
    private static let figure = rgb(0xFFFDF4)
    private static let oliveShadow = withAlpha(0x3C4628, 0.35)
    private static let discShadow = withAlpha(0x323C1E, 0.3)
    private static let shafts: [Float] = [-70, -34, 0, 30, 68]
    private static let angelX: [Float] = [62, 240]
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

    func draw(_ p: ScenePainter, _ t: Float, _ progress: Float) {
        let pr = progress
        let rise = eio(seg(pr, 0.6, 3.0))
        let rays = sm(seg(pr, 2.9, 4.2))
        let cloudLift = seg(pr, 4.4, 14) * 18
        drawLandscape(p, t)
        if rays > 0 { drawShafts(p, t, rays, cloudLift) }
        let fy = 226 - 150 * rise
        drawRisingFigure(p, t, pr, fy)
        drawCloud(p, pr, cloudLift)
        drawPeople(p, pr)
        let fa = 0.35 * bell(pr, 3.0, 0.18)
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

    private func drawRisingFigure(_ p: ScenePainter, _ t: Float, _ pr: Float, _ fy: Float) {
        if pr > 0.6 && pr < 6 {
            let ta = 0.22 * seg(pr, 0.6, 1.2) * (1 - seg(pr, 3.2, 5))
            if ta > 0 && fy < 250 {
                p.additive = true
                p.save(); p.translate(0, fy); p.scale(1, 250 - fy)
                p.drawRect(147, 0, 153, 1, p.fillShader(trailShader, ta))
                p.restore()
                p.additive = false
            }
        }
        let figA = 1 - seg(pr, 2.6, 3.2)
        if figA > 0 {
            let pulse = 0.9 + 0.1 * sinf(t * 2)
            p.glow(150, fy - 16, 80 * pulse, rgb(0xFFF2C4), 0.5 * figA)
            p.glow(150, fy - 16, 26, rgb(0xFFFFFF), 0.85 * figA)
            p.alpha = figA
            var fill = p.fill(Self.figure)
            fill.blur = Self.figureBlur
            var stroke = p.stroke(Self.figure, 3.2, round: true)
            stroke.blur = Self.figureBlur
            p.alpha = 1
            p.drawCircle(150, fy - 31, 4.4, fill)
            let body = CGMutablePath()
            body.moveTo(144, fy - 26); body.lineTo(156, fy - 26); body.lineTo(160, fy); body.lineTo(140, fy); body.close()
            p.drawPath(body, fill)
            let arm: Float = pr > 0 ? 1 : 0.4
            p.drawLine(145, fy - 24, 136, fy - 28 - arm * 8, stroke)
            p.drawLine(155, fy - 24, 164, fy - 28 - arm * 8, stroke)
        }
        if pr > 0.2 && pr < 5 {
            let sfade = 1 - seg(pr, 3.2, 4.4)
            p.additive = true
            for s in sparks {
                let ag = fmodF(t * 0.6 + s[3], 1.6) / 1.6
                let y = fy + 10 - ag * s[1]
                let x = 150 + s[0] * (0.4 + ag) + sinf(t * 3 + s[2]) * 3
                p.rect(x, y, 1.6, 1.6, withAlpha(0xFFF4C8, (1 - ag) * 0.9 * sfade))
            }
            p.additive = false
        }
    }

    private func drawCloud(_ p: ScenePainter, _ pr: Float, _ cloudLift: Float) {
        let gather = eo(seg(pr, 1.0, 2.8))
        if gather <= 0 || blobsWhite.isEmpty { return }
        let inner = clamp01(bell(pr, 3.0, 0.4) + 0.35 * seg(pr, 3.0, 4.2))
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

    private func drawPeople(_ p: ScenePainter, _ pr: Float) {
        let heads = sm(seg(pr, 1.0, 2.0))
        for (di, d) in disciples.enumerated() {
            p.ellipse(d.x + 4, d.y, 8, 1.6, 0, p.fill(Self.discShadow))
            let lookDir: Float = d.x < 150 ? 1 : -1
            p.robeFigure(d.x, d.y, d.s * 0.95, d.style, arm: di % 3 == 0 ? heads : 0, tilt: 0.35 * heads * lookDir)
        }
        let whites = sm(seg(pr, 3.6, 4.6))
        if whites <= 0 { return }
        for wx in Self.angelX {
            let wy = Self.ridgeY(n, wx) + 2
            p.glow(wx, wy - 14, 26, rgb(0xFFFFFF), 0.55 * whites)
            p.alpha = whites
            p.robeFigure(wx, wy, 1.15, angel)
            p.alpha = 1
        }
    }

    private struct Disciple { let x, y, s: Float; let style: RobeStyle }

    private static func blobSpec(_ light: UInt32, _ shadow: UInt32, _ lx: Float, _ ly: Float) -> CloudSpec {
        CloudSpec(w: 220, h: 110, sx: 0.022, sy: 0.034, cover: 0.38, soft: 0.2, light: light, shadow: shadow,
                  lx: lx, ly: ly, contrast: 11, blob: true)
    }
}
