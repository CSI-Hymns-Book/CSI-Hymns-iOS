import CoreGraphics
import Foundation

/*
 * Procedural textures shared by the scenes. Generated once per scene off the main thread, then
 * only drawn (scaled) every frame. Pixels are written as premultiplied BGRA words.
 */

/// A pixel canvas: write packed ARGB pixels, optionally draw over them, then make a CGImage.
nonisolated final class SceneBitmap {
    let width: Int
    let height: Int
    let context: CGContext

    init?(width: Int, height: Int) {
        self.width = max(1, width)
        self.height = max(1, height)
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let ctx = CGContext(data: nil, width: self.width, height: self.height, bitsPerComponent: 8,
                                  bytesPerRow: self.width * 4, space: sceneColorSpace, bitmapInfo: info) else { return nil }
        context = ctx
        // y-down, like Android's Canvas: memory row 0 is the top of the image.
        ctx.translateBy(x: 0, y: CGFloat(self.height))
        ctx.scaleBy(x: 1, y: -1)
    }

    /// Copies `pixels` (row-major, top row first, straight 0xAARRGGBB) into the bitmap.
    func setPixels(_ pixels: [UInt32]) {
        guard let data = context.data else { return }
        let out = data.bindMemory(to: UInt32.self, capacity: width * height)
        let count = min(pixels.count, width * height)
        for i in 0..<count { out[i] = premultiplied(pixels[i]) }
    }

    func image() -> CGImage? { context.makeImage() }
}

/// Straight 0xAARRGGBB to premultiplied (little-endian BGRA in memory reads back as ARGB).
@inline(__always)
nonisolated func premultiplied(_ c: UInt32) -> UInt32 {
    let a = c >> 24
    if a == 255 { return c }
    if a == 0 { return 0 }
    let r = (((c >> 16) & 0xFF) * a + 127) / 255
    let g = (((c >> 8) & 0xFF) * a + 127) / 255
    let b = ((c & 0xFF) * a + 127) / 255
    return (a << 24) | (r << 16) | (g << 8) | b
}

nonisolated func imageFromPixels(_ pixels: [UInt32], _ w: Int, _ h: Int) -> CGImage? {
    guard let bmp = SceneBitmap(width: w, height: h) else { return nil }
    bmp.setPixels(pixels)
    return bmp.image()
}

/// Options for `cloudTexture`, mirroring the mockup's cloudTex options object.
nonisolated struct CloudSpec {
    var w: Int, h: Int
    var sx: Float, sy: Float
    var cover: Float, soft: Float
    var light: UInt32, shadow: UInt32
    var lx: Float = -3, ly: Float = -3
    var alpha: Float = 1
    var contrast: Float = 9
    var blob = false
}

/// Cloud textures stay at the mockup's 1 px per unit: they are soft and scaled anyway.
nonisolated let CLOUD_RES: Float = 1

/// Lit cloud texture: fBm coverage with a directional "emboss" for light and shadow.
/// Non-blob textures wrap seamlessly horizontally so they can scroll.
nonisolated func cloudTexture(_ noise: SceneNoise, _ spec: CloudSpec, _ res: Float = 1) -> CGImage? {
    let pw = max(1, Int(Float(spec.w) * res))
    let ph = max(1, Int(Float(spec.h) * res))
    var pixels = [UInt32](repeating: 0, count: pw * ph)
    let w = Float(spec.w), h = Float(spec.h)
    for pj in 0..<ph {
        let j = Float(pj) / res
        for pi in 0..<pw {
            pixels[pj * pw + pi] = cloudPixel(noise, spec, Float(pi) / res, j, w, h)
        }
    }
    return imageFromPixels(pixels, pw, ph)
}

nonisolated private func cloudPixel(_ noise: SceneNoise, _ o: CloudSpec, _ i: Float, _ j: Float, _ w: Float, _ h: Float) -> UInt32 {
    let v: Float, v2: Float
    if o.blob {
        v = noise.fbm(i * o.sx, j * o.sy, 5)
        v2 = noise.fbm((i + o.lx) * o.sx, (j + o.ly) * o.sy, 5)
    } else {
        let f = i / w
        v = noise.fbm(i * o.sx, j * o.sy, 5) * (1 - f) + noise.fbm((i - w) * o.sx, j * o.sy, 5) * f
        v2 = noise.fbm((i + o.lx) * o.sx, (j + o.ly) * o.sy, 5) * (1 - f) +
            noise.fbm((i + o.lx - w) * o.sx, (j + o.ly) * o.sy, 5) * f
    }
    var cover = o.cover
    if o.blob {
        let ex = (i - w / 2) / (w / 2)
        let ey = (j - h * 0.55) / (h * 0.5)
        cover += (ex * ex + ey * ey * 1.3) * 0.32
    }
    var a = sm(clamp01((v - cover) / o.soft))
    if !o.blob {
        let e = min(j / (h * 0.3), (h - j) / (h * 0.35), 1)
        a *= clamp01(e)
    }
    if a < 0.004 { return 0 }
    let s = clamp01(0.55 + (v - v2) * o.contrast)
    return withAlpha(mixColor(o.shadow, o.light, s), a * o.alpha)
}

nonisolated let GRAIN_SIZE = 128

/// 128 x 128 grey noise for the film grain overlay (mockup GRAIN, seed 7).
nonisolated func grainTexture() -> CGImage? {
    let r = SceneRng(7)
    var pixels = [UInt32](repeating: 0, count: GRAIN_SIZE * GRAIN_SIZE)
    for i in pixels.indices {
        let v = UInt32(Int(r.next() * 255))
        pixels[i] = 0xFF00_0000 | (v << 16) | (v << 8) | v
    }
    return imageFromPixels(pixels, GRAIN_SIZE, GRAIN_SIZE)
}

/// The mockup's finish(): a radial vignette plus animated film grain (overlay blend).
nonisolated final class SceneFinish {
    private let vignette: SceneShader
    private let grain: CGImage?
    private let grainA: Float

    init(_ grain: CGImage?, _ vig: Float, _ grainA: Float, _ vc: UInt32) {
        self.grain = grain
        self.grainA = grainA
        vignette = radialShader(SCENE_W / 2, SCENE_H * 0.48, SCENE_H * 0.82,
                                [vc & 0xFFFFFF, vc & 0xFFFFFF, withAlpha(vc, vig)], [0, 0.28 / 0.82, 1])
    }

    func draw(_ p: ScenePainter, _ t: Float, _ a: Float = 1) {
        if a <= 0.002 { return }
        let cg: CGContext = p.cg
        cg.saveGState()
        cg.setAlpha(CGFloat(clamp01(a)))
        cg.clip(to: CGRect(x: 0, y: 0, width: CGFloat(SCENE_W), height: CGFloat(SCENE_H)))
        vignette.draw(in: cg)
        cg.restoreGState()
        guard let grain else { return }
        let size = Float(GRAIN_SIZE)
        let ox = Float(Int(t * 157) % GRAIN_SIZE)
        let oy = Float(Int(t * 91) % GRAIN_SIZE)
        cg.saveGState()
        cg.clip(to: CGRect(x: 0, y: 0, width: CGFloat(SCENE_W), height: CGFloat(SCENE_H)))
        cg.setBlendMode(.overlay)
        cg.setAlpha(CGFloat(clamp01(grainA * a)))
        cg.interpolationQuality = .none
        var y = -oy
        while y < SCENE_H {
            var x = -ox
            while x < SCENE_W {
                cg.saveGState()
                cg.translateBy(x: CGFloat(x), y: CGFloat(y + size))
                cg.scaleBy(x: 1, y: -1)
                cg.draw(grain, in: CGRect(x: 0, y: 0, width: CGFloat(size), height: CGFloat(size)))
                cg.restoreGState()
                x += size
            }
            y += size
        }
        cg.restoreGState()
    }
}
