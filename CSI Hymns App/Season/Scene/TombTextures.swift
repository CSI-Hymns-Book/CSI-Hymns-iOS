import CoreGraphics
import Foundation

/*
 * Pre-painted tomb textures: the rock face (height field lit from the upper left, strata,
 * cracks, moss, dressed facade, ivy, grass and shrubs) and the chiselled rolling stone.
 * The per-pixel lighting is computed once and then coloured for each palette needed.
 */

nonisolated struct RockPalette {
    let dark: UInt32, light: UInt32, warm: UInt32?, moss: UInt32, groove: UInt32
    let lip: UInt32, ivy: UInt32, ivyLight: UInt32, grass: UInt32
}

nonisolated let ROCK_NIGHT = RockPalette(
    dark: rgb(0x0E0C17), light: rgb(0x5C5674), warm: nil, moss: rgb(0x1B2130), groove: rgb(0x0B0A12),
    lip: rgb(0x3A3450), ivy: rgb(0x10141E), ivyLight: rgb(0x262C3C), grass: rgb(0x181D2A)
)
nonisolated let ROCK_DAY = RockPalette(
    dark: rgb(0x5A4836), light: rgb(0xF6E8CC), warm: rgb(0xD8A676), moss: rgb(0x7F8C4C), groove: rgb(0x6A5844),
    lip: rgb(0xEFE0C2), ivy: rgb(0x3F5A2C), ivyLight: rgb(0x94AC6A), grass: rgb(0x6F8A48)
)

/// Tomb geometry constants shared by textures and the scene (logical units).
nonisolated enum TombGeo {
    static let FX0: Float = 157
    static let FX1: Float = 223
    static let FY0: Float = 204
    static let FY1: Float = 290
    static let SR: Float = 32
    static let ROCK_X0: Float = 80
    static let ROCK_X1: Float = 310
    static let ROCK_Y0: Float = 140
    static let ROCK_Y1: Float = 300
    static let TOP_X0: Float = 86
    static let TOP_X1: Float = 308
    private static let bumps: [[Float]] = [[118, 12, 16], [150, 13, 22], [204, 18, 30], [258, 14, 24], [298, 10, 18]]

    /// Rock silhouette top line: rounded boulders sloping down to the left.
    static func rockTop(_ n: SceneNoise) -> [Float] {
        samplePoints(TOP_X0, TOP_X1, 2) { x in
            var b: Float = 0
            for q in bumps {
                let d = (x - q[0]) / q[2]
                b += q[1] * expf(-(d * d))
            }
            return min(298, 182 - b + (n.fbm(x * 0.06, 7.1, 4) - 0.5) * 9 + powf(max(0, 132 - x), 1.55) * 0.42)
        }
    }

    static func inFacade(_ px: Float, _ py: Float) -> Bool { px > FX0 && px < FX1 && py > FY0 && py < FY1 }
}

nonisolated private let LX: Float = -0.55
nonisolated private let LY: Float = -0.5
nonisolated private let LZ: Float = 0.67

/// Palette-independent lighting terms per rock pixel.
nonisolated private struct RockField {
    let bw: Int, bh: Int
    var shade: [Float], warm: [Float], moss: [Float], alpha: [Float]
    init(_ bw: Int, _ bh: Int) {
        self.bw = bw; self.bh = bh
        let z = [Float](repeating: 0, count: bw * bh)
        shade = z; warm = z; moss = z; alpha = z
    }
}

/// Builds rock images for each requested palette, at `s` pixels per logical unit.
nonisolated func rockTextures(_ n: SceneNoise, _ top: [Float], _ s: Float, _ palettes: [RockPalette]) -> [CGImage?] {
    let field = rockField(n, top, s)
    return palettes.map { paintRock(field, $0, top, s) }
}

nonisolated private func rockField(_ n: SceneNoise, _ top: [Float], _ s: Float) -> RockField {
    let bw = Int((TombGeo.ROCK_X1 - TombGeo.ROCK_X0) * s)
    let bh = Int((TombGeo.ROCK_Y1 - TombGeo.ROCK_Y0) * s)
    var hgt = [Float](repeating: 0, count: bw * bh)
    for j in 0..<bh {
        for i in 0..<bw {
            let px = TombGeo.ROCK_X0 + Float(i) / s
            let py = TombGeo.ROCK_Y0 + Float(j) / s
            hgt[j * bw + i] = TombGeo.inFacade(px, py) ? 0.55 + 0.06 * n.fbm(px * 0.22, py * 0.22, 3)
                : n.fbm(px * 0.045, py * 0.045, 5) + 0.1 * n.fbm(px * 0.1 + 3, py * 0.1, 3)
        }
    }
    var f = RockField(bw, bh)
    let slope = 96 / s
    guard bh > 2, bw > 2 else { return f }
    for j in 1..<(bh - 1) {
        for i in 1..<(bw - 1) {
            let idx = j * bw + i
            let px = TombGeo.ROCK_X0 + Float(i) / s
            let py = TombGeo.ROCK_Y0 + Float(j) / s
            let topY = yAt(top, clampTo(px, TombGeo.TOP_X0, TombGeo.TOP_X1))
            let inside = px >= TombGeo.TOP_X0 && px <= TombGeo.TOP_X1
            f.alpha[idx] = inside ? clamp01(py - topY + 0.5) : 0
            if f.alpha[idx] <= 0 { continue }
            var nx = (hgt[idx - 1] - hgt[idx + 1]) * slope
            var ny = (hgt[idx - bw] - hgt[idx + bw]) * slope
            let inv = 1 / sqrtf(nx * nx + ny * ny + 1)
            nx *= inv
            ny *= inv
            let lam = max(0, nx * LX + ny * LY + inv * LZ)
            f.shade[idx] = rockShade(n, px, py, lam, topY)
            f.warm[idx] = clamp01(n.fbm(px * 0.015, py * 0.015 + 4, 3) - 0.4) * 0.6
            let mossK = clamp01((-ny - 0.3) * 2.5) * clamp01((n.fbm(px * 0.09, py * 0.09 + 11, 3) - 0.56) * 4)
            f.moss[idx] = !TombGeo.inFacade(px, py) && mossK > 0 ? mossK * 0.5 : 0
        }
    }
    return f
}

nonisolated private func rockShade(_ n: SceneNoise, _ px: Float, _ py: Float, _ lam: Float, _ topY: Float) -> Float {
    let inF = TombGeo.inFacade(px, py)
    var shade = 0.2 + 0.85 * lam
    shade += 0.06 * sinf(py * 0.45 + n.n(px * 0.03, py * 0.03) * 5)
    if !inF {
        let cr = clamp01(1 - abs(n.fbm(px * 0.028 + 9, py * 0.024, 4) - 0.5) * 24)
        shade *= 1 - 0.5 * cr
    } else {
        if px - TombGeo.FX0 < 3 { shade *= 0.5 } else if TombGeo.FX1 - px < 3 { shade *= 1.2 }
        if py - TombGeo.FY0 < 3.5 { shade *= 0.45 }
    }
    if !inF && px > TombGeo.FX0 - 4 && px < TombGeo.FX1 + 4 && py > TombGeo.FY0 - 5 && py <= TombGeo.FY0 {
        shade = shade * 0.55 + 0.42
    }
    let dTop = py - topY
    if dTop < 2.5 { shade += 0.25 * (1 - dTop / 2.5) }
    shade *= 0.55 + 0.45 * clamp01((299 - py) / 16)
    return shade
}

nonisolated private func paintRock(_ f: RockField, _ pal: RockPalette, _ top: [Float], _ s: Float) -> CGImage? {
    var pixels = [UInt32](repeating: 0, count: f.bw * f.bh)
    for idx in pixels.indices {
        let a = f.alpha[idx]
        if a <= 0 { continue }
        var col = mixColor(pal.dark, pal.light, clamp01(f.shade[idx]))
        if let warm = pal.warm { col = mixColor(col, warm, f.warm[idx]) }
        if f.moss[idx] > 0 { col = mixColor(col, pal.moss, f.moss[idx]) }
        pixels[idx] = withAlpha(col, a)
    }
    guard let bmp = SceneBitmap(width: f.bw, height: f.bh) else { return nil }
    bmp.setPixels(pixels)
    let c = bmp.context
    c.saveGState()
    c.scaleBy(x: CGFloat(s), y: CGFloat(s))
    c.translateBy(x: CGFloat(-TombGeo.ROCK_X0), y: CGFloat(-TombGeo.ROCK_Y0))
    let p = ScenePainter()
    p.cg = c
    rockDressing(p, pal, top)
    c.restoreGState()
    return bmp.image()
}

/// Groove for the stone, ivy strands, grass tufts on the rim and shrubs at the foot.
nonisolated private func rockDressing(_ p: ScenePainter, _ pal: RockPalette, _ top: [Float]) {
    p.rect(112, 284, 196, 9, pal.groove)
    p.rect(112, 285, 196, 2.5, withAlpha(0, 0.35))
    p.rect(112, 283.4, 196, 0.9, withAlpha(pal.lip, 0.75))
    let ir = SceneRng(19)
    let vines: [(Float, Int)] = [(128, 26), (166, 30), (214, 18), (236, 40), (254, 22), (288, 30)]
    for v in vines { ivyStrand(p, pal, ir, v.0, v.1, yAt(top, v.0) + 1) }
    var gx: Float = 90
    while gx < 306 {
        if ir.next() < 0.4 { gx += 1.4; continue }
        let gy = yAt(top, gx) + 1
        let color = mixColor(pal.grass, pal.ivyLight, ir.next())
        let dx = (ir.next() - 0.5) * 3
        let dy = 2 + ir.next() * 5
        p.drawLine(gx, gy, gx + dx, gy - dy, p.stroke(color, 0.7))
        gx += 1.4
    }
    let shrubs: [[Float]] = [[100, 297, 12], [296, 295, 15], [136, 296, 7]]
    for bb in shrubs {
        for _ in 0..<70 {
            let a = ir.next() * PI_F
            let rr = sqrtf(ir.next()) * bb[2]
            let lx = bb[0] + cosf(a) * rr * 1.3
            let ly = bb[1] - sinf(a) * rr
            let col = mixColor(pal.ivy, pal.ivyLight, clamp01((bb[1] - ly) / bb[2] * 0.8 + ir.next() * 0.3))
            let rot = ir.next() * 3
            p.ellipse(lx, ly, 2.4, 1.3, rot, p.fill(col))
        }
    }
}

nonisolated private func ivyStrand(_ p: ScenePainter, _ pal: RockPalette, _ ir: SceneRng, _ x0: Float, _ len: Int, _ y0: Float) {
    var pts: [Float] = []
    let path = CGMutablePath()
    path.moveTo(x0, y0)
    var s = 0
    while s <= len {
        let xx = x0 + sinf(Float(s) * 0.18 + x0) * 2.5
        let yy = y0 + Float(s)
        pts.append(xx)
        pts.append(yy)
        path.lineTo(xx, yy)
        s += 2
    }
    p.drawPath(path, p.stroke(withAlpha(pal.ivy, 0.9), 0.7))
    let count = pts.count / 2
    for q in 0..<count where q % 2 == 0 {
        let sd: Float = ir.next() < 0.5 ? -1 : 1
        let col = mixColor(pal.ivy, pal.ivyLight, ir.next())
        p.ellipse(pts[q * 2] + sd * 2, pts[q * 2 + 1], 2.2, 1.4, sd * 0.6, p.fill(col))
    }
}

/// Rolling stone faces (one per dark/light pair) with chipped rim; lighting is added live.
nonisolated func stoneTextures(_ n: SceneNoise, _ s: Float, _ palettes: [(UInt32, UInt32)]) -> [CGImage?] {
    let r = TombGeo.SR
    let size = Int((r * 2 + 2) * s)
    let cx = Float(size) / 2
    var value = [Float](repeating: 0, count: size * size)
    var alpha = [Float](repeating: 0, count: size * size)
    for j in 0..<size {
        for i in 0..<size {
            let dx = (Float(i) - cx) / s
            let dy = (Float(j) - cx) / s
            let rr = sqrtf(dx * dx + dy * dy)
            let an = atan2f(dy, dx)
            let edge = r - n.fbm(cosf(an) * 2 + 20, sinf(an) * 2 + 20, 3) * 2.4
            if rr > edge { continue }
            let v = n.fbm(Float(i) / s * 0.11 + 40, Float(j) / s * 0.11, 5)
            let rings = 0.93 + 0.07 * sinf(rr * 1.7 + v * 3)
            let bevel: Float = rr > edge - 4 ? 0.8 + 0.2 * (edge - rr) / 4 : 1
            let speck: Float = n.n(Float(i) * 1.8 / s + 5, Float(j) * 1.8 / s) > 0.86 ? 0.82 : 1
            let idx = j * size + i
            value[idx] = clamp01((0.46 + (v - 0.5) * 1.3) * rings * bevel * speck)
            alpha[idx] = rr > edge - 0.7 ? (edge - rr) / 0.7 : 1
        }
    }
    return palettes.map { pair in
        let pixels = (0..<(size * size)).map { idx -> UInt32 in
            alpha[idx] <= 0 ? 0 : withAlpha(mixColor(pair.0, pair.1, value[idx]), alpha[idx])
        }
        return imageFromPixels(pixels, size, size)
    }
}

/// Radial "sun behind the tree" tint used by the day olive tree, drawn source-atop over `rect`.
nonisolated func drawTreeGlow(_ cg: CGContext, _ glow: UInt32, _ rect: CGRect) {
    let shader = radialShader(62, 196, 74, [withAlpha(glow, 0.6), withAlpha(glow, 0.6), withAlpha(glow, 0)], [0, 4.0 / 74.0, 1])
    cg.saveGState()
    cg.setBlendMode(.sourceAtop)
    cg.clip(to: rect)
    shader.draw(in: cg)
    cg.restoreGState()
}
