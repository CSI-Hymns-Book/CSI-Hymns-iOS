import CoreGraphics
import Foundation

/*
 * Thin Canvas2D-like layer over CGContext (Android ScenePainter.kt over android.graphics.Canvas).
 * The context is always y-down in logical scene units. `alpha` mirrors Canvas2D's globalAlpha
 * (applied per draw, not as a layer) and `additive` mirrors globalCompositeOperation = 'lighter'
 * (CGBlendMode.plusLighter, Android PorterDuff ADD). Glow gradients are cached per colour.
 */
nonisolated final class ScenePainter {
    static let radToDeg: Float = 57.29578

    var cg: CGContext!
    var alpha: Float = 1
    var additive = false
    private var glowCache: [UInt32: CGGradient] = [:]

    init(_ cg: CGContext? = nil) { self.cg = cg }

    // MARK: Paints

    func fill(_ color: UInt32) -> ScenePaint {
        ScenePaint(kind: .solid(scaled(color)), additive: additive)
    }

    func fillShader(_ shader: SceneShader, _ a: Float = 1) -> ScenePaint {
        ScenePaint(kind: .shader(shader, clamp01(a * alpha)), additive: additive)
    }

    func stroke(_ color: UInt32, _ width: Float, round: Bool = false) -> ScenePaint {
        ScenePaint(kind: .stroke(scaled(color), width, round), additive: additive)
    }

    private func scaled(_ color: UInt32) -> UInt32 {
        let a = Int(Float(colorA(color)) * alpha + 0.5)
        return (UInt32(max(0, min(255, a))) << 24) | (color & 0xFFFFFF)
    }

    // MARK: Canvas state

    func save() { cg.saveGState() }
    func restore() { cg.restoreGState() }
    func translate(_ x: Float, _ y: Float) { cg.translateBy(x: CGFloat(x), y: CGFloat(y)) }
    func scale(_ x: Float, _ y: Float) { cg.scaleBy(x: CGFloat(x), y: CGFloat(y)) }
    func rotate(_ rad: Float) { cg.rotate(by: CGFloat(rad)) }

    func clip(_ path: CGPath) {
        cg.addPath(path)
        cg.clip()
    }

    // MARK: Primitive draws

    func drawPath(_ path: CGPath, _ paint: ScenePaint) {
        cg.saveGState()
        cg.setBlendMode(paint.additive ? .plusLighter : .normal)
        applyBlur(paint)
        switch paint.kind {
        case .solid(let c):
            cg.setFillColor(cgColor(c))
            cg.addPath(path)
            cg.fillPath()
        case let .shader(shader, a):
            cg.setAlpha(CGFloat(a))
            cg.addPath(path)
            cg.clip()
            shader.draw(in: cg)
        case let .stroke(c, w, round):
            cg.setStrokeColor(cgColor(c))
            cg.setLineWidth(CGFloat(w))
            cg.setLineCap(round ? .round : .butt)
            cg.addPath(path)
            cg.strokePath()
        }
        cg.restoreGState()
    }

    private func applyBlur(_ paint: ScenePaint) {
        guard paint.blur > 0 else { return }
        let color: UInt32
        switch paint.kind {
        case .solid(let c), .stroke(let c, _, _): color = c
        case .shader: return
        }
        // CG shadows are in device pixels, so scale the logical blur by the current transform.
        let unit = hypot(cg.ctm.a, cg.ctm.b)
        cg.setShadow(offset: .zero, blur: CGFloat(paint.blur) * 2 * unit, color: cgColor(color))
    }

    func drawRect(_ l: Float, _ t: Float, _ r: Float, _ b: Float, _ paint: ScenePaint) {
        drawPath(CGPath(rect: CGRect(x: CGFloat(l), y: CGFloat(t), width: CGFloat(r - l), height: CGFloat(b - t)),
                        transform: nil), paint)
    }

    func drawCircle(_ x: Float, _ y: Float, _ r: Float, _ paint: ScenePaint) {
        drawPath(CGPath(ellipseIn: CGRect(x: CGFloat(x - r), y: CGFloat(y - r), width: CGFloat(2 * r), height: CGFloat(2 * r)),
                        transform: nil), paint)
    }

    func drawLine(_ x0: Float, _ y0: Float, _ x1: Float, _ y1: Float, _ paint: ScenePaint) {
        let p = CGMutablePath()
        p.moveTo(x0, y0)
        p.lineTo(x1, y1)
        drawPath(p, paint)
    }

    /// Android Canvas.drawArc(rect, start, sweep, useCenter = false, paint).
    func drawArc(_ l: Float, _ t: Float, _ r: Float, _ b: Float, _ startDeg: Float, _ sweepDeg: Float, _ paint: ScenePaint) {
        let p = CGMutablePath()
        p.arcDeg(l, t, r, b, startDeg, sweepDeg)
        if case .stroke = paint.kind {} else { p.close() }
        drawPath(p, paint)
    }

    func rect(_ x: Float, _ y: Float, _ w: Float, _ h: Float, _ color: UInt32) {
        drawRect(x, y, x + w, y + h, fill(color))
    }

    func circle(_ x: Float, _ y: Float, _ r: Float, _ color: UInt32) {
        drawCircle(x, y, r, fill(color))
    }

    /// Filled ellipse with radii `rx`, `ry` rotated by `rot` radians.
    func ellipse(_ x: Float, _ y: Float, _ rx: Float, _ ry: Float, _ rot: Float, _ paint: ScenePaint) {
        let oval = CGRect(x: CGFloat(-rx), y: CGFloat(-ry), width: CGFloat(2 * rx), height: CGFloat(2 * ry))
        var tf = CGAffineTransform(translationX: CGFloat(x), y: CGFloat(y))
        if rot != 0 { tf = tf.rotated(by: CGFloat(rot)) }
        drawPath(CGPath(ellipseIn: oval, transform: &tf), paint)
    }

    // MARK: Composite helpers

    /// Radial glow like the mockup's glow(): additive unless `additiveGlow` is false.
    func glow(_ x: Float, _ y: Float, _ r: Float, _ color: UInt32, _ a: Float, additiveGlow: Bool = true) {
        if a <= 0.001 || r <= 0 { return }
        let key = color & 0xFFFFFF
        let gradient: CGGradient
        if let cached = glowCache[key] {
            gradient = cached
        } else {
            let colors = [cgColor(0xFF00_0000 | key), cgColor((102 << 24) | key), cgColor(key)] as CFArray
            gradient = CGGradient(colorsSpace: sceneColorSpace, colors: colors, locations: [0, 0.35, 1])!
            glowCache[key] = gradient
        }
        cg.saveGState()
        cg.setBlendMode(additiveGlow ? .plusLighter : .normal)
        cg.setAlpha(CGFloat(clamp01(a * alpha)))
        let c = CGPoint(x: CGFloat(x), y: CGFloat(y))
        cg.clip(to: CGRect(x: CGFloat(x - r), y: CGFloat(y - r), width: CGFloat(2 * r), height: CGFloat(2 * r)))
        cg.drawRadialGradient(gradient, startCenter: c, startRadius: 0, endCenter: c, endRadius: CGFloat(r), options: [])
        cg.restoreGState()
    }

    /// Vertical 0...1 gradient from `top` to `bottom`; draw it after scaling so y 0...1 spans the area.
    func unitVertical(_ top: UInt32, _ bottom: UInt32) -> SceneShader {
        vGradient(0, 1, [top, bottom], [0, 1])
    }

    /// Path of the region under a packed x,y polyline down to `bottom`.
    func underPath(_ pts: [Float], _ bottom: Float) -> CGMutablePath {
        let p = CGMutablePath()
        p.moveTo(pts[0], bottom)
        var i = 0
        while i < pts.count {
            p.lineTo(pts[i], pts[i + 1])
            i += 2
        }
        p.lineTo(pts[pts.count - 2], bottom)
        p.close()
        return p
    }

    /// Fills the region under a packed x,y polyline down to `bottom` (pathPts + fill).
    func fillUnder(_ pts: [Float], _ bottom: Float, _ paint: ScenePaint) {
        drawPath(underPath(pts, bottom), paint)
    }

    /// Polyline stroke through packed points.
    func polyline(_ pts: [Float], _ paint: ScenePaint, dx: Float = 0) {
        let p = CGMutablePath()
        p.moveTo(pts[0] + dx, pts[1])
        var i = 2
        while i < pts.count {
            p.lineTo(pts[i] + dx, pts[i + 1])
            i += 2
        }
        drawPath(p, paint)
    }

    /// Additive rim light along a ridge, like the mockup's rim().
    func rim(_ pts: [Float], _ color: UInt32, _ a: Float, _ width: Float = 1) {
        let saved = additive
        additive = true
        polyline(pts, stroke(withAlpha(color, a), width))
        additive = saved
    }

    /// Draws an image into a logical rectangle with `a` opacity (upright in the y-down space).
    func bitmap(_ img: CGImage, _ x: Float, _ y: Float, _ w: Float, _ h: Float, _ a: Float = 1) {
        if a <= 0.002 { return }
        cg.saveGState()
        cg.setBlendMode(additive ? .plusLighter : .normal)
        cg.setAlpha(CGFloat(clamp01(a * alpha)))
        cg.interpolationQuality = .default
        cg.translateBy(x: CGFloat(x), y: CGFloat(y + h))
        cg.scaleBy(x: 1, y: -1)
        cg.draw(img, in: CGRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h)))
        cg.restoreGState()
    }

    /// Horizontally wrapping texture (mockup scrollTex); `logicalW` is the texture's width in scene units.
    func scrollTex(_ tex: CGImage, _ logicalW: Float, _ offset: Float, _ y: Float, _ h: Float, _ a: Float) {
        if a <= 0.002 { return }
        let ox = fmodF(fmodF(offset, logicalW) + logicalW, logicalW)
        bitmap(tex, -ox, y, logicalW, h, a)
        bitmap(tex, logicalW - ox, y, logicalW, h, a)
    }
}
