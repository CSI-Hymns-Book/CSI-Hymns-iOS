import CoreGraphics
import Foundation

/*
 * Small value types the scene painter draws with: paints (what Android's Paint carried),
 * gradients ("shaders") and a Float path builder, so the Kotlin drawing code ports line by line.
 */

/// sRGB colour space shared by every scene draw.
nonisolated let sceneColorSpace: CGColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

nonisolated func cgColor(_ argb: UInt32, alpha: Float = 1) -> CGColor {
    CGColor(
        colorSpace: sceneColorSpace,
        components: [
            CGFloat((argb >> 16) & 0xFF) / 255,
            CGFloat((argb >> 8) & 0xFF) / 255,
            CGFloat(argb & 0xFF) / 255,
            CGFloat((argb >> 24) & 0xFF) / 255 * CGFloat(alpha),
        ]
    ) ?? CGColor(gray: 0, alpha: 0)
}

/// A gradient fill (Android LinearGradient / RadialGradient with CLAMP tiling).
nonisolated final class SceneShader {
    enum Geometry {
        case linear(x0: Float, y0: Float, x1: Float, y1: Float)
        case radial(cx: Float, cy: Float, r: Float)
    }

    let geometry: Geometry
    let gradient: CGGradient

    init(_ geometry: Geometry, colors: [UInt32], positions: [Float]) {
        self.geometry = geometry
        let cgColors = colors.map { cgColor($0) } as CFArray
        let locations = positions.map { CGFloat($0) }
        self.gradient = CGGradient(colorsSpace: sceneColorSpace, colors: cgColors, locations: locations)
            ?? CGGradient(colorsSpace: sceneColorSpace, colors: [cgColor(0), cgColor(0)] as CFArray, locations: [0, 1])!
    }

    /// Paints the gradient over the current clip.
    func draw(in cg: CGContext) {
        let clamp: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        switch geometry {
        case let .linear(x0, y0, x1, y1):
            cg.drawLinearGradient(gradient, start: CGPoint(x: CGFloat(x0), y: CGFloat(y0)),
                                  end: CGPoint(x: CGFloat(x1), y: CGFloat(y1)), options: clamp)
        case let .radial(cx, cy, r):
            let c = CGPoint(x: CGFloat(cx), y: CGFloat(cy))
            cg.drawRadialGradient(gradient, startCenter: c, startRadius: 0, endCenter: c,
                                  endRadius: CGFloat(r), options: clamp)
        }
    }
}

/// Vertical linear gradient across `y0`...`y1` with colour `stops` at `positions`.
nonisolated func vGradient(_ y0: Float, _ y1: Float, _ stops: [UInt32], _ positions: [Float]) -> SceneShader {
    SceneShader(.linear(x0: 0, y0: y0, x1: 0, y1: y1), colors: stops, positions: positions)
}

nonisolated func linearShader(_ x0: Float, _ y0: Float, _ x1: Float, _ y1: Float,
                              _ colors: [UInt32], _ positions: [Float] = [0, 1]) -> SceneShader {
    SceneShader(.linear(x0: x0, y0: y0, x1: x1, y1: y1), colors: colors, positions: positions)
}

nonisolated func radialShader(_ cx: Float, _ cy: Float, _ r: Float,
                              _ colors: [UInt32], _ positions: [Float] = [0, 1]) -> SceneShader {
    SceneShader(.radial(cx: cx, cy: cy, r: r), colors: colors, positions: positions)
}

/// What one draw call uses, captured when it is made (alpha and blend included), like a Paint.
nonisolated struct ScenePaint {
    enum Kind {
        case solid(UInt32)
        case shader(SceneShader, Float)
        case stroke(UInt32, Float, Bool)
    }

    let kind: Kind
    let additive: Bool
    /// Soft edge in logical units (Android BlurMaskFilter); 0 = sharp.
    var blur: Float = 0
}

extension CGMutablePath {
    nonisolated func moveTo(_ x: Float, _ y: Float) { move(to: CGPoint(x: CGFloat(x), y: CGFloat(y))) }
    nonisolated func lineTo(_ x: Float, _ y: Float) { addLine(to: CGPoint(x: CGFloat(x), y: CGFloat(y))) }

    nonisolated func quadTo(_ cx: Float, _ cy: Float, _ x: Float, _ y: Float) {
        addQuadCurve(to: CGPoint(x: CGFloat(x), y: CGFloat(y)), control: CGPoint(x: CGFloat(cx), y: CGFloat(cy)))
    }

    nonisolated func cubicTo(_ c1x: Float, _ c1y: Float, _ c2x: Float, _ c2y: Float, _ x: Float, _ y: Float) {
        addCurve(to: CGPoint(x: CGFloat(x), y: CGFloat(y)),
                 control1: CGPoint(x: CGFloat(c1x), y: CGFloat(c1y)),
                 control2: CGPoint(x: CGFloat(c2x), y: CGFloat(c2y)))
    }

    nonisolated func close() { closeSubpath() }

    nonisolated func addCircle(_ x: Float, _ y: Float, _ r: Float) {
        addEllipse(in: CGRect(x: CGFloat(x - r), y: CGFloat(y - r), width: CGFloat(2 * r), height: CGFloat(2 * r)))
    }

    /// Arc on the oval inscribed in the rect, angles in degrees clockwise from +x (y down),
    /// like Android's Path.arcTo / Canvas.drawArc. Continues the current subpath when there is one.
    nonisolated func arcDeg(_ l: Float, _ t: Float, _ r: Float, _ b: Float, _ startDeg: Float, _ sweepDeg: Float) {
        let cx = (l + r) / 2, cy = (t + b) / 2, rx = (r - l) / 2, ry = (b - t) / 2
        let start = startDeg / 57.29578, sweep = sweepDeg / 57.29578
        let steps = max(6, Int(abs(sweepDeg) / 6))
        for k in 0...steps {
            let a = start + sweep * Float(k) / Float(steps)
            let x = cx + rx * cosf(a), y = cy + ry * sinf(a)
            if k == 0 && isEmpty { moveTo(x, y) } else { lineTo(x, y) }
        }
    }
}
