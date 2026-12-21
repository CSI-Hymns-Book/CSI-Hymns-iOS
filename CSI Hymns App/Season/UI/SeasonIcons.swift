import SwiftUI

/*
 * Stroke icons from the approved mockup (24 x 24 viewBox, 1.7 stroke, round caps and joins),
 * parsed from the same SVG path strings Android uses.
 */

private let emblemPaths: [SeasonEmblem: [String]] = [
    .lamp: ["M12 3c2 3 3 4.5 3 6.5a3 3 0 0 1-6 0C9 7.5 10 6 12 3z", "M5 15h14l-2 4H7z", "M12 12.5V15"],
    .palm: ["M12 21V9", "M12 9c-2-3-5-4-8-3", "M12 9c2-3 5-4 8-3", "M12 9c-1-3-1-5 0-6", "M12 9c-3-1-6 0-7 3", "M12 9c3-1 6 0 7 3"],
    .cross: ["M12 3v18M7 8h10", "M8.6 8a3.4 3.4 0 1 0 6.8 0a3.4 3.4 0 1 0 -6.8 0"],
    .lily: ["M12 21v-8", "M12 13c-1.5-3-1.5-6 0-9 1.5 3 1.5 6 0 9z", "M12 13c-3 0-5.5-1.5-7-4 3 0 5.5 1.5 7 4z",
            "M12 13c3 0 5.5-1.5 7-4-3 0-5.5 1.5-7 4z"],
    .fish: ["M3 12c4-5 11-5 15 0-4 5-11 5-15 0z", "M18 12l3-3v6z"],
    .cloud: ["M7 18h10a3.5 3.5 0 0 0 0-7 5 5 0 0 0-9.6 1.2A3 3 0 0 0 7 18z", "M12 3v3M5 5l1.5 1.5M19 5l-1.5 1.5"],
]

/// Home card icons from the same mockup.
enum SeasonCardIcon {
    case book, note, order

    var paths: [String] {
        switch self {
        case .book: return ["M5 4h10a3 3 0 0 1 3 3v13H8a3 3 0 0 1-3-3z", "M11 8v6M9 10h4"]
        case .note: return ["M9 18V6l10-2v12", "M5 18a2 2 0 1 0 4 0a2 2 0 1 0 -4 0", "M15 16a2 2 0 1 0 4 0a2 2 0 1 0 -4 0"]
        case .order: return ["M6 3h12v18H6z", "M9 8h6M9 12h6M9 16h4"]
        }
    }
}

extension SeasonEmblem {
    var paths: [String] { emblemPaths[self] ?? [] }
}

/// A 24-unit stroke icon scaled to its frame, drawn in `color`.
struct SeasonStrokeIcon: View {
    let paths: [String]
    let color: Color
    let size: CGFloat

    var body: some View {
        SVGStrokeShape(paths: paths)
            .stroke(color, style: StrokeStyle(lineWidth: 1.7 * size / 24, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Shape built from SVG path strings in a 24 x 24 viewBox.
struct SVGStrokeShape: Shape {
    let paths: [String]

    func path(in rect: CGRect) -> Path {
        let base = CGMutablePath()
        for d in paths { SVGPathParser.append(d, to: base) }
        let s = min(rect.width, rect.height) / 24
        let transform = CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: s, y: s)
        return Path(base).applying(transform)
    }
}
