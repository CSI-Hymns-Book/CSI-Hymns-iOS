import CoreGraphics
import Foundation

/// Minimal SVG path-data parser for the season icons: M L H V C S Q T A Z, absolute and relative.
nonisolated enum SVGPathParser {
    static func append(_ d: String, to path: CGMutablePath) {
        var scanner = Tokens(d)
        var cmd: Character = "M"
        var cur = CGPoint.zero
        var start = CGPoint.zero
        var lastCtrl: CGPoint?
        while let next = scanner.nextCommandOrNumber() {
            if case .command(let c) = next {
                cmd = c
                if c == "Z" || c == "z" {
                    path.closeSubpath()
                    cur = start
                    lastCtrl = nil
                }
                continue
            }
            scanner.pushBack()
            let rel = cmd.isLowercase
            let base = rel ? cur : .zero
            func pt() -> CGPoint {
                let x = scanner.number(), y = scanner.number()
                return CGPoint(x: base.x + x, y: base.y + y)
            }
            switch cmd.uppercased().first! {
            case "M":
                cur = pt(); start = cur
                path.move(to: cur)
                cmd = rel ? "l" : "L"
                lastCtrl = nil
            case "L":
                cur = pt(); path.addLine(to: cur); lastCtrl = nil
            case "H":
                cur.x = (rel ? cur.x : 0) + scanner.number(); path.addLine(to: cur); lastCtrl = nil
            case "V":
                cur.y = (rel ? cur.y : 0) + scanner.number(); path.addLine(to: cur); lastCtrl = nil
            case "C":
                let c1 = pt(), c2 = pt(), end = pt()
                path.addCurve(to: end, control1: c1, control2: c2)
                cur = end; lastCtrl = c2
            case "S":
                let c1 = reflect(lastCtrl, cur)
                let c2 = pt(), end = pt()
                path.addCurve(to: end, control1: c1, control2: c2)
                cur = end; lastCtrl = c2
            case "Q":
                let c = pt(), end = pt()
                path.addQuadCurve(to: end, control: c)
                cur = end; lastCtrl = c
            case "T":
                let c = reflect(lastCtrl, cur), end = pt()
                path.addQuadCurve(to: end, control: c)
                cur = end; lastCtrl = c
            case "A":
                let rx = scanner.number(), ry = scanner.number(), rot = scanner.number()
                let large = scanner.number() != 0, sweep = scanner.number() != 0
                let end = pt()
                addArc(path, from: cur, to: end, rx: rx, ry: ry, rotationDeg: rot, large: large, sweep: sweep)
                cur = end; lastCtrl = nil
            default:
                _ = scanner.number()
            }
        }
    }

    private static func reflect(_ ctrl: CGPoint?, _ cur: CGPoint) -> CGPoint {
        guard let ctrl else { return cur }
        return CGPoint(x: 2 * cur.x - ctrl.x, y: 2 * cur.y - ctrl.y)
    }

    /// Endpoint-parameterised elliptical arc (SVG F.6.5) as cubic segments.
    private static func addArc(_ path: CGMutablePath, from p0: CGPoint, to p1: CGPoint,
                               rx rxIn: CGFloat, ry ryIn: CGFloat, rotationDeg: CGFloat, large: Bool, sweep: Bool) {
        if p0 == p1 { return }
        var rx = abs(rxIn), ry = abs(ryIn)
        if rx == 0 || ry == 0 { path.addLine(to: p1); return }
        let phi = rotationDeg * .pi / 180
        let cosP = cos(phi), sinP = sin(phi)
        let dx = (p0.x - p1.x) / 2, dy = (p0.y - p1.y) / 2
        let x1 = cosP * dx + sinP * dy, y1 = -sinP * dx + cosP * dy
        let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
        if lambda > 1 { rx *= sqrt(lambda); ry *= sqrt(lambda) }
        let num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let den = rx * rx * y1 * y1 + ry * ry * x1 * x1
        var coef = sqrt(max(0, num / den))
        if large == sweep { coef = -coef }
        let cxp = coef * rx * y1 / ry, cyp = -coef * ry * x1 / rx
        let cx = cosP * cxp - sinP * cyp + (p0.x + p1.x) / 2
        let cy = sinP * cxp + cosP * cyp + (p0.y + p1.y) / 2
        func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            let a = atan2(ux * vy - uy * vx, ux * vx + uy * vy)
            return a
        }
        let theta1 = angle(1, 0, (x1 - cxp) / rx, (y1 - cyp) / ry)
        var delta = angle((x1 - cxp) / rx, (y1 - cyp) / ry, (-x1 - cxp) / rx, (-y1 - cyp) / ry)
        if !sweep && delta > 0 { delta -= 2 * .pi } else if sweep && delta < 0 { delta += 2 * .pi }
        let segments = max(1, Int(ceil(abs(delta) / (.pi / 2))))
        let step = delta / CGFloat(segments)
        let k = 4.0 / 3.0 * tan(step / 4)
        var t = theta1
        for _ in 0..<segments {
            let c1 = point(cx, cy, rx, ry, cosP, sinP, t, k, true)
            let c2 = point(cx, cy, rx, ry, cosP, sinP, t + step, k, false)
            let end = onEllipse(cx, cy, rx, ry, cosP, sinP, t + step)
            path.addCurve(to: end, control1: c1, control2: c2)
            t += step
        }
    }

    private static func onEllipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat,
                                  _ cosP: CGFloat, _ sinP: CGFloat, _ t: CGFloat) -> CGPoint {
        let x = rx * cos(t), y = ry * sin(t)
        return CGPoint(x: cx + cosP * x - sinP * y, y: cy + sinP * x + cosP * y)
    }

    private static func point(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat,
                              _ cosP: CGFloat, _ sinP: CGFloat, _ t: CGFloat, _ k: CGFloat, _ forward: Bool) -> CGPoint {
        let p = onEllipse(cx, cy, rx, ry, cosP, sinP, t)
        let dx = -rx * sin(t), dy = ry * cos(t)
        let tx = cosP * dx - sinP * dy, ty = sinP * dx + cosP * dy
        let sign: CGFloat = forward ? 1 : -1
        return CGPoint(x: p.x + sign * k * tx, y: p.y + sign * k * ty)
    }

    private enum Token { case command(Character), number }

    /// Character scanner over path data.
    private struct Tokens {
        private let chars: [Character]
        private var i = 0
        private var mark = 0

        init(_ s: String) { chars = Array(s) }

        mutating func pushBack() { i = mark }

        mutating func nextCommandOrNumber() -> Token? {
            skipSeparators()
            mark = i
            guard i < chars.count else { return nil }
            let c = chars[i]
            if c.isLetter && c != "e" && c != "E" {
                i += 1
                return .command(c)
            }
            return .number
        }

        mutating func number() -> CGFloat {
            skipSeparators()
            let begin = i
            if i < chars.count, chars[i] == "-" || chars[i] == "+" { i += 1 }
            var seenDot = false
            while i < chars.count {
                let c = chars[i]
                if c.isNumber { i += 1; continue }
                if c == "." && !seenDot { seenDot = true; i += 1; continue }
                if (c == "e" || c == "E") && i + 1 < chars.count { i += 1; if chars[i] == "-" || chars[i] == "+" { i += 1 }; continue }
                break
            }
            return CGFloat(Double(String(chars[begin..<i])) ?? 0)
        }

        private mutating func skipSeparators() {
            while i < chars.count, chars[i] == " " || chars[i] == "," || chars[i] == "\n" { i += 1 }
        }
    }
}
