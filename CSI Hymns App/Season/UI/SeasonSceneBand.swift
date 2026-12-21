import SwiftUI

/// Band images are rendered at half the layout resolution and scaled up when drawn.
private let bandRes: CGFloat = 0.5

/// Top of the crop window (logical y), clamped to the scene like the mockup.
nonisolated func bandTop(_ cropCenterY: Float, _ cropH: Float) -> Float {
    cropH >= SCENE_H ? 0 : clampTo(cropCenterY - cropH / 2, 0, SCENE_H - cropH)
}

nonisolated private struct BandKey: Hashable, Sendable {
    let scene: SeasonSceneKind
    let lentDay: Int
    let pixelWidth: Int
    let pixelHeight: Int
    let cropCenterY: Float
    let nightTomb: Bool
}

/// Single-entry cache so moving between inner screens does not re-render the same band.
nonisolated private final class BandCache: @unchecked Sendable {
    static let shared = BandCache()
    private let lock = NSLock()
    private var key: BandKey?
    private var image: CGImage?

    func get(_ k: BandKey) -> CGImage? {
        lock.lock(); defer { lock.unlock() }
        return k == key ? image : nil
    }

    func put(_ k: BandKey, _ img: CGImage) {
        lock.lock(); defer { lock.unlock() }
        key = k
        image = img
    }
}

/// Renders the cropped still frame; the scene and its textures are released straight after.
nonisolated private func renderBand(_ key: BandKey) -> CGImage? {
    let env = SceneEnv(texScale: 1, lentDay: key.lentDay, needNight: key.nightTomb, needDay: !key.nightTomb)
    let renderer = buildScene(key.scene, env)
    guard let bmp = SceneBitmap(width: key.pixelWidth, height: key.pixelHeight) else { return nil }
    let scale = Float(key.pixelWidth) / SCENE_W
    let cropH = Float(key.pixelHeight) / scale
    let top = bandTop(key.cropCenterY, cropH)
    let cg = bmp.context
    cg.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    cg.translateBy(x: 0, y: CGFloat(-top))
    let painter = ScenePainter()
    painter.cg = cg
    let progress = introTimingFor(key.scene) != nil && !key.nightTomb ? SETTLED_PROGRESS : BEFORE_PROGRESS
    renderer.draw(painter, STILL_T, progress)
    return bmp.image()
}

/// Static strip of a scene for inner screens and the settings header (Android SeasonSceneBand):
/// one still frame (t = 8 s, TOMB/GARDEN in day, ASCENSION 'after'; TOMB at night when `night`),
/// cropped to a horizontal band centred on logical y = `cropCenterY`. Fills its frame. It is rendered
/// once into a small image off the main thread and cached; it never animates.
struct SeasonSceneBand: View {
    let scene: SeasonSceneKind
    let cropCenterY: Float
    var lentDay = 12
    var night = false

    @Environment(\.displayScale) private var displayScale
    @State private var size: CGSize = .zero
    @State private var image: CGImage?

    private var nightTomb: Bool { night && scene == .tomb }

    private var key: BandKey? {
        guard size.width > 0, size.height > 0 else { return nil }
        return BandKey(
            scene: scene, lentDay: lentDay,
            pixelWidth: max(1, Int(size.width * displayScale * bandRes)),
            pixelHeight: max(1, Int(size.height * displayScale * bandRes)),
            cropCenterY: cropCenterY, nightTomb: nightTomb
        )
    }

    var body: some View {
        ZStack {
            if let image {
                Image(decorative: image, scale: 1).resizable().interpolation(.medium)
            } else {
                LinearGradient(colors: placeholderSky(scene, settled: !nightTomb).map { Color(argb: $0) },
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .task(id: key) {
            guard let key else { return }
            if let cached = BandCache.shared.get(key) {
                image = cached
                return
            }
            let rendered = await Task.detached(priority: .utility) { () -> CGImageBox in
                CGImageBox(renderBand(key))
            }.value
            guard !Task.isCancelled, let img = rendered.image else { return }
            BandCache.shared.put(key, img)
            image = img
        }
    }
}

nonisolated private final class CGImageBox: @unchecked Sendable {
    let image: CGImage?
    init(_ image: CGImage?) { self.image = image }
}
