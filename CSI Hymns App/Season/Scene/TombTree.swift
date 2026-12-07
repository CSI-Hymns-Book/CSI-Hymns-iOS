import CoreGraphics
import Foundation

/*
 * The olive tree beside the tomb: twisted trunk, recursively branching limbs, silver leaf
 * clusters, rim-lit from behind. Geometry is generated once; each palette is painted into
 * its own image off the main thread.
 */

nonisolated struct TreePalette {
    let bark: UInt32, barkDark: UInt32, rim: UInt32, rimA: Float
    let leafDark: UInt32, leafLight: UInt32, glow: UInt32?
}

nonisolated let TREE_NIGHT = TreePalette(bark: rgb(0x07060C), barkDark: rgb(0x000000), rim: rgb(0x9AA4D8), rimA: 0.22,
                                         leafDark: rgb(0x08080F), leafLight: rgb(0x262A3E), glow: nil)
nonisolated let TREE_DAY = TreePalette(bark: rgb(0x4A3A2A), barkDark: rgb(0x2A2018), rim: rgb(0xFFD9A0), rimA: 0.6,
                                       leafDark: rgb(0x3C4A2E), leafLight: rgb(0xB2C096), glow: rgb(0xFFECAA))

/// Tree image placement in logical units.
nonisolated enum TreeBox {
    static let OX: Float = -26
    static let OY: Float = 146
    static let W: Float = 152
    static let H: Float = 156
}

nonisolated private struct Limb { let x, y, cx, cy, ex, ey, w0, w1: Float }

/// Olive tree geometry (mockup TombScene tree section), seeded identically.
nonisolated final class OliveTree {
    private static let limbSteps = 6
    private let tr = SceneRng(99)
    private var limbs: [Limb] = []
    private var tips: [(Float, Float, Float)] = []
    private var trunkL: [Float] = []
    private var trunkR: [Float] = []

    init(_ n: SceneNoise) {
        let rows = 26
        var left = [Float](repeating: 0, count: rows * 2)
        var right = [Float](repeating: 0, count: rows * 2)
        for k in 0..<rows {
            let ty = 296 - Float(k) * 2
            let u = (296 - ty) / 50
            let cxT = 34 + sinf(u * 3.2) * 4 + u * 4
            let hw = 6.5 + 5 * powf(1 - u, 3) + (n.n(ty * 0.2, 3) - 0.5) * 2.5
            left[k * 2] = cxT - hw; left[k * 2 + 1] = ty
            right[k * 2] = cxT + hw * 0.85; right[k * 2 + 1] = ty
        }
        trunkL = left
        trunkR = right
        let topX = 34 + sinf(3.2) * 4 + 4
        let up = -PI_F / 2
        grow(topX - 3, 249, up - 0.8, 24, 6, 3)
        grow(topX, 247, up - 0.08, 25, 6.5, 3)
        grow(topX + 3, 249, up + 0.72, 23, 5.5, 3)
    }

    private func grow(_ x0: Float, _ y0: Float, _ ang: Float, _ len: Float, _ w: Float, _ depth: Int) {
        let ex = x0 + cosf(ang) * len
        let ey = y0 + sinf(ang) * len
        let bend = (tr.next() - 0.5) * len * 0.5
        limbs.append(Limb(x: x0, y: y0, cx: (x0 + ex) / 2 - sinf(ang) * bend, cy: (y0 + ey) / 2 + cosf(ang) * bend,
                          ex: ex, ey: ey, w0: w, w1: w * 0.6))
        if depth == 0 { tips.append((ex, ey, 1)); return }
        if depth <= 1 { tips.append((ex, ey, 0.6)) }
        let nb = 2 + (tr.next() < 0.4 ? 1 : 0)
        for b in 0..<nb {
            let a = ang + (Float(b) - Float(nb - 1) / 2) * 0.62 + (tr.next() - 0.5) * 0.35
            grow(ex, ey, a, len * (0.66 + tr.next() * 0.14), w * 0.6, depth - 1)
        }
    }

    /// Paints the tree for `pal` at `s` px per unit. When `under` is given it is painted first (baked night tree).
    func paint(_ pal: TreePalette, _ s: Float, under: TreePalette? = nil) -> CGImage? {
        guard let bmp = SceneBitmap(width: Int(TreeBox.W * s), height: Int(TreeBox.H * s)) else { return nil }
        let c = bmp.context
        c.scaleBy(x: CGFloat(s), y: CGFloat(s))
        c.translateBy(x: CGFloat(-TreeBox.OX), y: CGFloat(-TreeBox.OY))
        let p = ScenePainter()
        p.cg = c
        if let under { paintInto(p, under) }
        paintInto(p, pal)
        return bmp.image()
    }

    private func paintInto(_ p: ScenePainter, _ pal: TreePalette) {
        let lr = SceneRng(123)
        drawTrunk(p, pal)
        drawLimbs(p, pal)
        drawBark(p, pal)
        drawRim(p, pal)
        drawLeaves(p, pal, lr)
        if let glow = pal.glow {
            drawTreeGlow(p.cg, glow, CGRect(x: CGFloat(TreeBox.OX), y: CGFloat(TreeBox.OY),
                                            width: CGFloat(TreeBox.W), height: CGFloat(TreeBox.H)))
        }
    }

    private func drawTrunk(_ p: ScenePainter, _ pal: TreePalette) {
        let path = CGMutablePath()
        path.moveTo(trunkL[0], trunkL[1])
        for k in 1..<(trunkL.count / 2) { path.lineTo(trunkL[k * 2], trunkL[k * 2 + 1]) }
        for k in stride(from: trunkR.count / 2 - 1, through: 0, by: -1) { path.lineTo(trunkR[k * 2], trunkR[k * 2 + 1]) }
        path.close()
        p.drawPath(path, p.fill(pal.bark))
        let foot = CGMutablePath()
        foot.moveTo(trunkL[0] - 9, 298)
        foot.quadTo(trunkL[0], 293, trunkL[6], 290)
        foot.lineTo(trunkR[6], 290)
        foot.quadTo(trunkR[0] + 2, 293, trunkR[0] + 10, 298)
        foot.close()
        p.drawPath(foot, p.fill(pal.bark))
    }

    private func drawLimbs(_ p: ScenePainter, _ pal: TreePalette) {
        let steps = Float(Self.limbSteps)
        for s in limbs {
            for k in 0..<Self.limbSteps {
                let t0 = Float(k) / steps
                let t1 = Float(k + 1) / steps
                let paint = p.stroke(pal.bark, s.w0 + (s.w1 - s.w0) * t0, round: true)
                p.drawLine(Self.bez(s.x, s.cx, s.ex, t0), Self.bez(s.y, s.cy, s.ey, t0),
                           Self.bez(s.x, s.cx, s.ex, t1), Self.bez(s.y, s.cy, s.ey, t1), paint)
            }
        }
    }

    private func drawBark(_ p: ScenePainter, _ pal: TreePalette) {
        let paint = p.stroke(withAlpha(pal.barkDark, 0.8), 0.8)
        for f in 0..<5 {
            let path = CGMutablePath()
            for k in 0..<(trunkL.count / 2) {
                let lx = trunkL[k * 2]
                let xx = lx + (trunkR[k * 2] - lx) * (0.18 + Float(f) * 0.16) + sinf(Float(k) * 0.5 + Float(f)) * 1.3
                if k == 0 { path.moveTo(xx, trunkL[1]) } else { path.lineTo(xx, trunkL[k * 2 + 1]) }
            }
            p.drawPath(path, paint)
        }
    }

    private func drawRim(_ p: ScenePainter, _ pal: TreePalette) {
        p.additive = true
        p.polyline(trunkR, p.stroke(withAlpha(pal.rim, pal.rimA), 1.1), dx: -0.6)
        for s in limbs where s.w0 >= 2 {
            let path = CGMutablePath()
            path.moveTo(s.x + s.w0 * 0.35, s.y)
            path.quadTo(s.cx + s.w0 * 0.3, s.cy, s.ex + s.w1 * 0.3, s.ey)
            p.drawPath(path, p.stroke(withAlpha(pal.rim, pal.rimA), max(0.6, s.w0 * 0.22)))
        }
        p.additive = false
    }

    private func drawLeaves(_ p: ScenePainter, _ pal: TreePalette, _ lr: SceneRng) {
        for tp in tips {
            p.ellipse(tp.0, tp.1, 11 * tp.2 + 3, 7 * tp.2 + 2, 0, p.fill(withAlpha(pal.leafDark, 0.55)))
        }
        for tp in tips {
            let count = Int((26 * tp.2).rounded())
            for _ in 0..<count {
                let a = lr.next() * TWO_PI
                let rr = sqrtf(lr.next()) * (13 * tp.2 + 3)
                let lx = tp.0 + cosf(a) * rr * 1.2
                let ly = tp.1 + sinf(a) * rr * 0.75
                let col = mixColor(pal.leafDark, pal.leafLight, clamp01(0.5 - (ly - tp.1) / 20 + (lr.next() - 0.5) * 0.6))
                let rot = lr.next() * 3.14
                p.ellipse(lx, ly, 3.3, 1.05, rot, p.fill(col))
            }
        }
    }

    private static func bez(_ a: Float, _ c: Float, _ b: Float, _ t: Float) -> Float {
        let u = 1 - t
        return u * u * a + 2 * u * t * c + t * t * b
    }
}
