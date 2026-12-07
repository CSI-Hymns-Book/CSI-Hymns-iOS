import Foundation

/*
 * Pure maths shared by every season scene: the logical canvas size, easing curves,
 * a deterministic xorshift RNG and value noise with fBm. Ported 1:1 from Android's
 * SceneMath.kt (itself from the approved HTML mockup) so the procedural shapes come out
 * identical. Float (32-bit) on purpose, to match the Kotlin arithmetic.
 */

/// Logical scene width; every scene draws in a fixed SCENE_W x SCENE_H space.
nonisolated let SCENE_W: Float = 300
/// Logical scene height.
nonisolated let SCENE_H: Float = 360
nonisolated let TWO_PI: Float = 6.2831855
nonisolated let PI_F: Float = .pi

nonisolated func clamp01(_ x: Float) -> Float { x < 0 ? 0 : (x > 1 ? 1 : x) }

nonisolated func clampTo(_ x: Float, _ lo: Float, _ hi: Float) -> Float { x < lo ? lo : (x > hi ? hi : x) }

/// Normalised position of `p` inside [a, b], clamped to 0...1.
nonisolated func seg(_ p: Float, _ a: Float, _ b: Float) -> Float { clamp01((p - a) / (b - a)) }

/// Smoothstep.
nonisolated func sm(_ t: Float) -> Float { t * t * (3 - 2 * t) }

/// Ease out cubic.
nonisolated func eo(_ t: Float) -> Float { 1 - powf(1 - t, 3) }

/// Ease in cubic.
nonisolated func ei(_ t: Float) -> Float { t * t * t }

/// Ease in-out cubic.
nonisolated func eio(_ t: Float) -> Float { t < 0.5 ? 4 * t * t * t : 1 - powf(-2 * t + 2, 3) / 2 }

/// Gaussian bump centred on `c` with width `w`.
nonisolated func bell(_ p: Float, _ c: Float, _ w: Float) -> Float { expf(-((p - c) * (p - c)) / (2 * w * w)) }

nonisolated func lerpF(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }

/// Kotlin's Float `%` (truncated remainder, sign of the dividend).
nonisolated func fmodF(_ a: Float, _ b: Float) -> Float { a.truncatingRemainder(dividingBy: b) }

/// Deterministic xorshift32 generator, identical to the mockup's `rng(seed)`.
nonisolated final class SceneRng {
    private var s: UInt32

    init(_ seed: Int) {
        s = seed == 0 ? 1 : UInt32(truncatingIfNeeded: seed)
    }

    /// Next value in [0, 1).
    func next() -> Float {
        s ^= s << 13
        s ^= s >> 17
        s ^= s << 5
        return Float(Double(s) / 4_294_967_296.0)
    }
}

/// 2D value noise with smooth interpolation and fBm, identical to the mockup's `Noise(seed)`.
nonisolated final class SceneNoise {
    private static let permSize = 256
    private static let fbmLacunarity: Float = 2.03
    private var perm = [Int](repeating: 0, count: 512)
    private var values = [Float](repeating: 0, count: 256)

    init(_ seed: Int) {
        let r = SceneRng(seed &* 7919 &+ 13)
        for i in 0..<Self.permSize {
            perm[i] = i
            values[i] = r.next()
        }
        for i in stride(from: Self.permSize - 1, through: 1, by: -1) {
            let j = Int(r.next() * Float(i + 1))
            perm.swapAt(i, j)
        }
        for i in 0..<Self.permSize { perm[i + Self.permSize] = perm[i] }
    }

    @inline(__always) private func hash(_ a: Int, _ b: Int) -> Float {
        values[perm[(perm[a & 255] + b) & 255]]
    }

    /// Single octave value noise in [0, 1].
    func n(_ x: Float, _ y: Float) -> Float {
        let xf0 = x.rounded(.down)
        let yf0 = y.rounded(.down)
        let xi = Int(xf0)
        let yi = Int(yf0)
        let xf = x - xf0
        let yf = y - yf0
        let u = xf * xf * (3 - 2 * xf)
        let w = yf * yf * (3 - 2 * yf)
        let a = hash(xi, yi)
        let b = hash(xi + 1, yi)
        let c = hash(xi, yi + 1)
        let d = hash(xi + 1, yi + 1)
        return a + (b - a) * u + (c - a) * w + (a - b - c + d) * u * w
    }

    /// Fractal sum of `octaves` noise layers, normalised to [0, 1].
    func fbm(_ x: Float, _ y: Float, _ octaves: Int = 5) -> Float {
        var sum: Float = 0
        var amp: Float = 0.5
        var freq: Float = 1
        var total: Float = 0
        for _ in 0..<octaves {
            sum += amp * n(x * freq, y * freq)
            total += amp
            amp *= 0.5
            freq *= Self.fbmLacunarity
        }
        return sum / total
    }
}

/// Ridge line sampled every 3 units across the scene: x, y pairs packed in one array.
nonisolated func ridgePoints(_ noise: SceneNoise, _ base: Float, _ amp: Float, _ freq: Float, _ off: Float) -> [Float] {
    let count = Int((SCENE_W + 12) / 3) + 1
    var out = [Float](repeating: 0, count: count * 2)
    for i in 0..<count {
        let x = -6 + Float(i) * 3
        out[i * 2] = x
        out[i * 2 + 1] = base - noise.fbm(x * freq + off, off * 0.7, 4) * amp
    }
    return out
}

/// Points from a function y(x) every `step` units between `x0` and `x1` inclusive.
nonisolated func samplePoints(_ x0: Float, _ x1: Float, _ step: Float, _ y: (Float) -> Float) -> [Float] {
    let count = Int((x1 - x0) / step) + 1
    var out = [Float](repeating: 0, count: count * 2)
    for i in 0..<count {
        let x = x0 + Float(i) * step
        out[i * 2] = x
        out[i * 2 + 1] = y(x)
    }
    return out
}

/// Linear interpolation of y on a packed x,y polyline sorted by x.
nonisolated func yAt(_ pts: [Float], _ x: Float) -> Float {
    var i = 2
    while i < pts.count {
        if pts[i] >= x {
            let ax = pts[i - 2]
            let ay = pts[i - 1]
            let t = (x - ax) / (pts[i] - ax)
            return ay + (pts[i + 1] - ay) * t
        }
        i += 2
    }
    return pts[pts.count - 1]
}

// MARK: - Colours (packed 0xAARRGGBB)

/// Opaque colour from 0xRRGGBB.
nonisolated func rgb(_ hex: UInt32) -> UInt32 { 0xFF00_0000 | (hex & 0xFFFFFF) }

nonisolated func colorR(_ c: UInt32) -> Int { Int((c >> 16) & 0xFF) }
nonisolated func colorG(_ c: UInt32) -> Int { Int((c >> 8) & 0xFF) }
nonisolated func colorB(_ c: UInt32) -> Int { Int(c & 0xFF) }
nonisolated func colorA(_ c: UInt32) -> Int { Int((c >> 24) & 0xFF) }

/// Same colour with alpha `a` in 0...1.
nonisolated func withAlpha(_ c: UInt32, _ a: Float) -> UInt32 {
    (UInt32(Int(clamp01(a) * 255 + 0.5)) << 24) | (c & 0xFFFFFF)
}

/// Per channel mix of two opaque colours, like the mockup's `mix`.
nonisolated func mixColor(_ a: UInt32, _ b: UInt32, _ t: Float) -> UInt32 {
    func ch(_ x: Int, _ y: Int) -> UInt32 { UInt32(truncatingIfNeeded: Int(Float(x) + Float(y - x) * t)) & 0xFF }
    let r = ch(colorR(a), colorR(b))
    let g = ch(colorG(a), colorG(b))
    let bl = ch(colorB(a), colorB(b))
    return 0xFF00_0000 | (r << 16) | (g << 8) | bl
}

/// Mix to RGBA with alpha in one go (rgba(mix(a,b,t), alpha)).
nonisolated func mixAlpha(_ a: UInt32, _ b: UInt32, _ t: Float, _ alpha: Float) -> UInt32 {
    withAlpha(mixColor(a, b, t), alpha)
}
