import CoreGraphics

/// Where a SCENE_W x SCENE_H scene lands in a `w` x `h` hero (Android SceneFit). The scene covers
/// the whole hero, status bar included, anchored at the bottom centre. A scene may name a
/// `keepTop` line (scene units) whose content must stay clear of the notch, Dynamic Island or punch
/// hole: when it would land above `safeTop + SceneFit.clearance`, the scene moves down and the bottom
/// is cropped instead, never leaving the top uncovered.
nonisolated struct SceneFit: Equatable {
    /// Uniform scale from scene units to points.
    let scale: CGFloat
    /// Scene origin on screen.
    let dx: CGFloat
    let dy: CGFloat
    /// Gap kept between the status bar / cutout and a scene's keep-clear content.
    static let clearance: CGFloat = 10

    init(w: CGFloat, h: CGFloat, safeTop: CGFloat = 0, keepTop: Float? = nil) {
        let sceneW = CGFloat(SCENE_W), sceneH = CGFloat(SCENE_H)
        scale = max(w / sceneW, h / sceneH)
        dx = (w - sceneW * scale) / 2
        let bottomAnchored = h - sceneH * scale
        guard let keepTop, safeTop > 0 else {
            dy = bottomAnchored
            return
        }
        let clear = safeTop + Self.clearance - CGFloat(keepTop) * scale
        dy = max(bottomAnchored, min(clear, 0))
    }
}

/// Portrait hero height (Android seasonHeroHeight): the whole scene at the screen width, its top
/// running up under the status bar, made shorter only when the panel under it would not fit, and
/// never below `minimum`.
nonisolated func seasonHeroHeight(width: CGFloat, available: CGFloat, panelHeight: CGFloat,
                                  minimum: CGFloat) -> CGFloat {
    let ideal = width * CGFloat(SCENE_H) / CGFloat(SCENE_W)
    let room = available - panelHeight
    return max(min(ideal, room), minimum)
}
