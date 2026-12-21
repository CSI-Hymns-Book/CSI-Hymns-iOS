import CoreGraphics
import Foundation

/// Door, stone, seal cord, ground, dust and Easter bloom layers of `TombScene`.
extension TombScene {
    nonisolated func drawDoor(_ p: ScenePainter, _ pr: Float, _ light: Float, _ k: Float) {
        p.drawPath(doorPath, p.fillShader(doorFill))
        p.rect(Self.DX1 - 3.5, Self.DY0 + 6, 3.5, Self.DY1 - Self.DY0 - 6, mixAlpha(rgb(0x1A1726), rgb(0x9A8466), k, 0.85))
        p.rect(Self.DX0, Self.DY1 - 3, Self.DX1 - Self.DX0, 3, mixColor(rgb(0x151220), rgb(0xA08A6A), k))
        if light <= 0 { return }
        p.save()
        p.clip(doorPath)
        p.drawRect(160, 220, 220, 292, p.fillShader(doorLight, light))
        let la = seg(pr, 1.9, 2.6)
        if la > 0 {
            p.alpha = la
            p.rect(179, 277, 16, 5, rgb(0xEFE5D0))
            p.rect(179, 279.5, 16, 0.8, rgb(0xE2D6BC))
            p.rect(196, 275, 6, 4, rgb(0xF6EFE0))
            p.alpha = 1
        }
        p.restore()
        p.glow(190, 260, 70, rgb(0xFFF2C8), 0.55 * light)
    }

    nonisolated func drawStone(_ p: ScenePainter, _ pr: Float, _ light: Float, _ k: Float) {
        let sr = Self.SR, sy = Self.SY
        let stx = 190 + 60 * eio(seg(pr, 0.6, 2.3))
        p.circle(stx + 9, sy + 3, sr, withAlpha(0, 0.22 + 0.15 * k))
        p.circle(stx + 4.5, sy + 0.5, sr - 0.5, mixColor(rgb(0x0B0912), rgb(0x5E4C3A), k))
        p.save()
        p.translate(stx, sy)
        p.rotate((stx - 190) / sr)
        if k < 1, let stoneN { p.bitmap(stoneN, -sr - 1, -sr - 1, sr * 2 + 2, sr * 2 + 2) }
        if k > 0, let stoneD { p.bitmap(stoneD, -sr - 1, -sr - 1, sr * 2 + 2, sr * 2 + 2, k) }
        let sealA = 1 - seg(pr, 0.42, 0.8)
        if sealA > 0 {
            p.alpha = sealA
            p.circle(0, 0, 4.4, Self.SEAL)
            p.circle(-1.2, -1.2, 1.5, withAlpha(0xFFBEA0, 0.35))
            p.alpha = 1
        }
        p.restore()
        p.save()
        p.translate(stx, sy)
        p.clip(stoneClip)
        p.drawRect(-sr, -sr, sr, sr, p.fillShader(k > 0.5 ? stoneShadeDay : stoneShadeNight))
        if light > 0 {
            p.additive = true
            p.drawRect(-sr, -sr, 0, sr, p.fillShader(stoneDoorLight, light))
            p.additive = false
        }
        p.restore()
        let l = stx - sr + 1.2, tp = sy - sr + 1.2, r = stx + sr - 1.2, b = sy + sr - 1.2
        p.drawArc(l, tp, r, b, 183.6, 108, p.stroke(mixAlpha(rgb(0x8088B0), rgb(0xFFF4DC), k, 0.45), 1.2))
        p.drawArc(l, tp, r, b, 9, 99, p.stroke(withAlpha(0, 0.35), 1.2))
    }

    nonisolated func drawCord(_ p: ScenePainter, _ pr: Float, _ k: Float) {
        let cordA = 1 - seg(pr, 1.0, 1.4)
        if cordA <= 0 { return }
        let snap = seg(pr, 0.42, 1.3)
        let angL: Float = pr < 0.42 ? 0 : min(1.35, ei(snap) * 3 + snap * 0.6)
        p.alpha = cordA
        let paint = p.stroke(mixColor(rgb(0xBBA57E), rgb(0xC9B088), k), 1.3)
        p.drawLine(150, 252, 150 + cosf(angL) * 38, 252 + sinf(angL) * 38, paint)
        p.drawLine(230, 252, 230 - cosf(angL) * 38, 252 + sinf(angL) * 38, paint)
        p.circle(150, 252, 3.4, Self.SEAL)
        p.circle(230, 252, 3.4, Self.SEAL)
        p.alpha = 1
    }

    nonisolated func drawGround(_ p: ScenePainter, _ t: Float, _ light: Float, _ k: Float) {
        if k < 1 { p.drawPath(groundPath, p.fillShader(groundN)) }
        if k > 0 { p.drawPath(groundPath, p.fillShader(groundD, k)) }
        if light > 0 {
            p.additive = true
            for b in 0..<6 {
                let fb = Float(b)
                let spread = (fb - 2.5) * 34 + sinf(t * 0.9 + fb) * 5
                let a2 = (0.16 + 0.05 * sinf(t * 1.3 + fb * 2)) * light
                let path = CGMutablePath()
                path.moveTo(181, 278); path.lineTo(199, 278)
                path.lineTo(190 + spread + 22, SCENE_H); path.lineTo(190 + spread - 22, SCENE_H); path.close()
                p.drawPath(path, p.fillShader(beamShader, a2))
            }
            p.additive = false
        }
        if k > 0 {
            let paint = p.stroke(withAlpha(0x4E7434, 0.8 * k), 0.9)
            let path = CGMutablePath()
            for g in grassD {
                let sw = sinf(t * 1.4 + g[2]) * 1.2
                path.moveTo(g[0], SCENE_H)
                path.lineTo(g[0] + sw, SCENE_H - g[1])
            }
            p.drawPath(path, paint)
        }
    }

    nonisolated func drawDustAndPuffs(_ p: ScenePainter, _ pr: Float, _ k: Float) {
        if pr > 0 && pr < 2 {
            let dust = mixColor(rgb(0x6A6080), rgb(0xD8C4A0), k)
            for di in 0..<Self.DUST {
                let pp = pr - Float(di % 14) * 0.05
                if pp <= 0 { continue }
                let dy = dustTop[di] + 2 + 140 * pp * pp
                let da = (1 - seg(pp, 0.7, 1.4)) * 0.8
                if dy > 296 || da <= 0 { continue }
                let sz: Float = di % 3 != 0 ? 1 : 1.8
                p.rect(Self.dustX(di) + sinf(Float(di)) * 3, dy, sz, sz, withAlpha(dust, da))
            }
        }
        for pi in 0..<12 {
            let tau = 0.7 + Float(pi) * 0.13
            let age = pr - tau
            if age < 0 || age > 1.1 { continue }
            let px = 190 + 60 * eio(seg(tau, 0.6, 2.3)) - 20
            let rad = 6 + age * 22
            let pa = 0.28 * (1 - age / 1.1)
            p.glow(px - age * 10, 287 - age * 8, rad, Self.PUFF_NIGHT, pa * (1 - k), additiveGlow: false)
            p.glow(px - age * 10, 287 - age * 8, rad, Self.PUFF_DAY, pa * k, additiveGlow: false)
        }
    }

    nonisolated func drawBloom(_ p: ScenePainter, _ t: Float, _ pr: Float, _ light: Float, _ k: Float) {
        if k < 1, let nightCl {
            p.additive = true
            p.scrollTex(nightCl, 600, t * 6, 272, 50, 0.22 * (1 - k))
            p.additive = false
        }
        if pr > 2.2 {
            let bl = eo(seg(pr, 2.4, 3.3))
            for (li, q) in Self.LILIES.enumerated() {
                p.lily(q[0], q[1], q[2], bl, sinf(t * 1.2 + Float(li)) * 1.5)
            }
        }
        if light > 0 {
            p.additive = true
            for m in motes {
                let y = 282 - fmodF(t * m[1] + m[3], 120)
                let a3 = light * 0.5 * (1 - (282 - y) / 120)
                p.rect(m[0] + sinf(t + m[2]) * 6, y, 1.4, 1.4, withAlpha(0xFFF0C8, a3))
            }
            p.additive = false
        }
        p.drawPetals(petals, t, seg(pr, 2.5, 3.3))
        if pr > 2.6 {
            let ba = seg(pr, 2.6, 3.2)
            for bi in 0..<4 {
                let fb = Float(bi)
                let bx = -20 + fmodF(t * 20 + fb * 70, 360)
                let by = 84 + fb * 13 + sinf(t * 0.8 + fb) * 6
                p.bird(bx, by, 0.9 - fb * 0.08, t, fb * 1.3, withAlpha(0x46323C, 0.7 * ba))
            }
        }
    }
}
