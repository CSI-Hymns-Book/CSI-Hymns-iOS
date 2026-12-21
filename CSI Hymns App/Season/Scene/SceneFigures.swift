import CoreGraphics
import Foundation

/*
 * Small figures shared by several scenes (stars, flames, lilies, petals, birds, robed figures),
 * ported from Android SceneFigures.kt. Particle data is generated once into arrays.
 */

nonisolated struct Star { let x, y, s, ph, sp: Float }

nonisolated func makeStars(_ r: SceneRng, _ n: Int, _ maxY: Float) -> [Star] {
    (0..<n).map { _ in
        let x = r.next() * SCENE_W
        let y = r.next() * maxY
        let s = r.next() * 1.1 + 0.35
        let ph = r.next() * 6.28
        let sp = 0.8 + r.next() * 2
        return Star(x: x, y: y, s: s, ph: ph, sp: sp)
    }
}

nonisolated private let starColor: UInt32 = 0xFFF6E8
nonisolated private let starGlow = rgb(0xFFF0DC)

nonisolated private let lilyStem = rgb(0x4C7A34)
nonisolated private let lilyLeaf = rgb(0x5D8C3E)
nonisolated private let lilyPetalA = rgb(0xFFFAF0)
nonisolated private let lilyPetalB = rgb(0xFBF2E0)
nonisolated private let lilyEdge = withAlpha(0xD6BE8C, 0.6)
nonisolated private let lilyHeart = rgb(0xE6B84A)
nonisolated private let petalColor: UInt32 = 0xFFFAEE
nonisolated private let staffColor = rgb(0x3A2618)

nonisolated struct Petal { let x, y0, sp, dr, ph, rot, vr, sz: Float }

nonisolated func makePetals(_ r: SceneRng, _ n: Int) -> [Petal] {
    (0..<n).map { _ in
        let x = r.next() * SCENE_W, y0 = r.next() * SCENE_H
        let sp = 18 + r.next() * 22, dr = 10 + r.next() * 14
        let ph = r.next() * 6.28, rot = r.next() * 6.28
        let vr = 0.6 + r.next() * 1.6, sz = 0.7 + r.next() * 0.7
        return Petal(x: x, y0: y0, sp: sp, dr: dr, ph: ph, rot: rot, vr: vr, sz: sz)
    }
}

/// Options for `robeFigure` (mockup robeFigure opts).
nonisolated struct RobeStyle {
    var robe: UInt32
    var mantle: UInt32
    var light: UInt32? = nil
    var staff = false
    var skin: UInt32 = rgb(0x7A5038)
    var hood: UInt32? = nil
}

extension ScenePainter {
    nonisolated func drawStars(_ list: [Star], _ t: Float, _ alpha: Float, _ maxY: Float) {
        for s in list {
            let a = alpha * (1 - s.y / maxY) * (0.55 + 0.45 * sinf(t * s.sp + s.ph))
            if a <= 0.02 { continue }
            rect(s.x, s.y, s.s, s.s, withAlpha(starColor, a))
            if s.s > 1.2 { glow(s.x + 0.5, s.y + 0.5, 4, starGlow, a * 0.4) }
        }
    }

    /// Teardrop flame with optional inner core (mockup flameShape).
    nonisolated func flame(_ x: Float, _ y: Float, _ h: Float, _ w: Float, _ col: UInt32, _ inner: UInt32?) {
        let p = CGMutablePath()
        p.moveTo(x, y - h)
        p.cubicTo(x + w, y - h * 0.45, x + w * 0.8, y, x, y)
        p.cubicTo(x - w * 0.8, y, x - w, y - h * 0.45, x, y - h)
        drawPath(p, fill(col))
        guard let inner else { return }
        let q = CGMutablePath()
        q.moveTo(x, y - h * 0.55)
        q.cubicTo(x + w * 0.45, y - h * 0.25, x + w * 0.35, y, x, y)
        q.cubicTo(x - w * 0.35, y, x - w * 0.45, y - h * 0.25, x, y - h * 0.55)
        drawPath(q, fill(inner))
    }

    /// Easter lily with `bloom` 0...1 and a sway offset (mockup lily).
    nonisolated func lily(_ x: Float, _ y: Float, _ s: Float, _ bloom: Float, _ sway: Float) {
        save()
        translate(x, y)
        let stem = CGMutablePath()
        stem.moveTo(0, 0)
        stem.quadTo(sway * 0.4, -16 * s, sway, -32 * s)
        drawPath(stem, stroke(lilyStem, 1.6 * s))
        ellipse(-5 * s, -10 * s, 2.2 * s, 9 * s, -0.5, fill(lilyLeaf))
        ellipse(5 * s, -14 * s, 2 * s, 8 * s, 0.6, fill(lilyLeaf))
        if bloom > 0.01 {
            translate(sway, -32 * s)
            for i in 0..<6 {
                let a = -PI_F / 2 + (Float(i) - 2.5) * 0.42 * (0.55 + 0.45 * bloom)
                save()
                rotate(a + PI_F / 2)
                ellipse(0, -6 * s * bloom, 2.4 * s, 7 * s * bloom, 0, fill(i % 2 == 1 ? lilyPetalA : lilyPetalB))
                ellipse(0, -6 * s * bloom, 2.4 * s, 7 * s * bloom, 0, stroke(lilyEdge, 0.5))
                restore()
            }
            circle(0, -3 * s * bloom, 1.3 * s, lilyHeart)
        }
        restore()
    }

    nonisolated func drawPetals(_ list: [Petal], _ t: Float, _ alpha: Float) {
        if alpha <= 0 { return }
        let paint = fill(withAlpha(petalColor, 0.92 * alpha))
        for p in list {
            let y = fmodF(p.y0 + t * p.sp, SCENE_H + 30) - 15
            var x = p.x + sinf(t * 0.7 + p.ph) * p.dr - fmodF(t * 6, SCENE_W)
            x = fmodF(fmodF(x, SCENE_W + 20) + SCENE_W + 20, SCENE_W + 20) - 10
            save()
            translate(x, y)
            rotate(p.rot + t * p.vr)
            let sx = cosf(t * p.vr * 1.7 + p.ph)
            // A zero horizontal scale collapses the petal edge-on; CG cannot draw a singular transform.
            if abs(sx) > 0.0001 {
                scale(sx, 1)
                ellipse(0, 0, 2.6 * p.sz, 4.2 * p.sz, 0, paint)
            }
            restore()
        }
    }

    /// Gull-wing bird stroke (mockup bird).
    nonisolated func bird(_ x: Float, _ y: Float, _ s: Float, _ t: Float, _ ph: Float, _ col: UInt32) {
        let f = sinf(t * 9 + ph) * 3.2 * s
        let p = CGMutablePath()
        p.moveTo(x - 6 * s, y - f)
        p.quadTo(x - 2.5 * s, y - 2 * s, x, y)
        p.quadTo(x + 2.5 * s, y - 2 * s, x + 6 * s, y - f)
        drawPath(p, stroke(col, 1.2 * s))
    }

    /// Robed, hooded figure standing at x,y (feet). `arm` raises an arm 0...1, `tilt` tilts the head.
    nonisolated func robeFigure(_ x: Float, _ y: Float, _ s: Float, _ st: RobeStyle, arm: Float = 0, tilt: Float = 0) {
        save()
        translate(x, y)
        scale(s, s)
        quad(-5, -17, 5, -17, 7.5, 0, -7.5, 0, st.robe)
        quad(-5.5, -17, 1, -17, -2, 0, -7.5, 0, st.mantle)
        if let light = st.light { quad(-5, -17, -3.6, -17, -6, 0, -7.5, 0, light) }
        if arm != 0 {
            drawLine(3.5, -14, 7, -18 - arm * 7, stroke(st.robe, 2.2, round: true))
        }
        if st.staff {
            drawLine(6.5, 1, 8.5, -26, stroke(staffColor, 0.9))
        }
        translate(0, -17)
        rotate(tilt)
        circle(0, -3.6, 3.2, st.skin)
        let hood = CGMutablePath()
        hood.moveTo(-3.8, -2)
        hood.quadTo(-4.4, -8, 0, -8.2)
        hood.quadTo(4.4, -8, 3.8, -2)
        hood.lineTo(3.4, 0.5)
        hood.lineTo(-3.4, 0.5)
        hood.close()
        drawPath(hood, fill(st.hood ?? st.mantle))
        restore()
    }

    /// Filled quadrilateral helper.
    nonisolated func quad(_ x0: Float, _ y0: Float, _ x1: Float, _ y1: Float,
                          _ x2: Float, _ y2: Float, _ x3: Float, _ y3: Float, _ color: UInt32) {
        let p = CGMutablePath()
        p.moveTo(x0, y0)
        p.lineTo(x1, y1)
        p.lineTo(x2, y2)
        p.lineTo(x3, y3)
        p.close()
        drawPath(p, fill(color))
    }
}
