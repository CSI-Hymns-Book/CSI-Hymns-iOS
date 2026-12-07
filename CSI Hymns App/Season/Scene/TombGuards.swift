import CoreGraphics
import Foundation

/// Roman guards at the tomb (mockup guard()): silhouettes with crested helmet, shield, spear and torch.
nonisolated final class TombGuards {
    private static let silhouette = rgb(0x0A0810)
    private static let torchStick = rgb(0x2A1A10)

    func draw(_ p: ScenePainter, _ x0: Float, _ y0: Float, _ ang: Float, _ a: Float, _ torch: Bool, _ torchI: Float, _ t: Float) {
        if a <= 0.01 { return }
        p.save()
        p.translate(x0, y0)
        p.rotate(ang)
        p.alpha = a
        body(p)
        p.drawLine(8, 2, 8, -50, p.stroke(Self.silhouette, 1.2))
        p.quad(8, -56, 9.6, -50, 6.4, -50, 8, -56, Self.silhouette)
        if torch {
            p.drawLine(4, -21, -2, -36, p.stroke(Self.torchStick, 1.7))
            if torchI > 0.02 {
                let f = 0.85 + 0.15 * sinf(t * 14) + 0.08 * sinf(t * 31)
                p.alpha = a * torchI
                p.flame(-2.4, -37, 9 * f, 3.4, rgb(0xFFA646), rgb(0xFFE6A2))
            }
        }
        p.alpha = 1
        p.restore()
    }

    private func body(_ p: ScenePainter) {
        let fill = Self.silhouette
        p.rect(-3.6, -9, 2.6, 9, fill)
        p.rect(1, -9, 2.6, 9, fill)
        p.quad(-7, -9, 7, -9, 6, -17, -6, -17, fill)
        p.quad(-6, -17, 6, -17, 5.6, -31, -5.6, -31, fill)
        let cape = CGMutablePath()
        cape.moveTo(-6, -30); cape.quadTo(-11, -22, -9, -10); cape.lineTo(-6, -11); cape.close()
        p.drawPath(cape, p.fill(fill))
        p.circle(0, -35, 4.2, fill)
        let helmet = CGMutablePath()
        helmet.moveTo(-5.4, -35); helmet.quadTo(0, -42.5, 5.4, -35); helmet.close()
        p.drawPath(helmet, p.fill(fill))
        let crest = CGMutablePath()
        crest.moveTo(-4, -40); crest.quadTo(0.5, -49, 6, -40); crest.quadTo(0.5, -44.5, -4, -40)
        p.drawPath(crest, p.fill(fill))
        let shield = CGMutablePath()
        shield.moveTo(-13, -30); shield.quadTo(-15, -21, -13, -12); shield.lineTo(-8, -12)
        shield.quadTo(-10, -21, -8, -30); shield.close()
        p.drawPath(shield, p.fill(fill))
    }
}
