import CoreGraphics

/// Where a SCENE_W x SCENE_H scene lands in a `w` x `h` hero whose top `band` points sit under the
/// status bar (Android SceneFit). The scene covers the area below the band, anchored at the bottom
/// centre; the band is filled with the scene's top sky colour, fading into the scene.
nonisolated struct SceneFit: Equatable {
    /// Uniform scale from scene units to points.
    let scale: CGFloat
    /// Scene origin on screen.
    let dx: CGFloat
    let dy: CGFloat
    /// Height of the band (0 = no band).
    let band: CGFloat
    /// Points over which the band colour fades into the top of the scene.
    static let fade: CGFloat = 64

    init(w: CGFloat, h: CGFloat, band: CGFloat = 0) {
        let sceneW = CGFloat(SCENE_W), sceneH = CGFloat(SCENE_H)
        let clampedBand = min(max(band, 0), max(h - 1, 0))
        let area = max(h - clampedBand, 1)
        scale = max(w / sceneW, area / sceneH)
        dx = (w - sceneW * scale) / 2
        dy = h - sceneH * scale
        self.band = clampedBand
    }
}

/// Portrait hero height (Android seasonHeroHeight): the status bar band plus the whole scene at the
/// screen width, made shorter only when the panel under it would not fit, and never below `minimum`.
nonisolated func seasonHeroHeight(width: CGFloat, available: CGFloat, topInset: CGFloat,
                                  panelHeight: CGFloat, minimum: CGFloat) -> CGFloat {
    let ideal = topInset + width * CGFloat(SCENE_H) / CGFloat(SCENE_W)
    let room = available - panelHeight
    return max(min(ideal, room), minimum)
}
