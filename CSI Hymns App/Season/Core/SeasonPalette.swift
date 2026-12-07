import SwiftUI

/// The six tokens of one season look (from the approved mockup), as packed 0xAARRGGBB.
nonisolated struct SeasonTones: Equatable, Sendable {
    let background: UInt32
    let surface: UInt32
    let ink: UInt32
    let muted: UInt32
    let accent: UInt32
    let line: UInt32
}

/// A season's inner-screen colours in both light and dark.
nonisolated struct SeasonPalette: Equatable, Sendable {
    let light: SeasonTones
    let dark: SeasonTones

    func tones(dark isDark: Bool) -> SeasonTones { isDark ? dark : light }

    static func forSeason(_ season: LiturgicalSeason) -> SeasonPalette {
        switch season {
        case .lent, .holyWeek, .holySaturday: return lent
        case .goodFriday: return friday
        case .easterWeek: return easter
        case .eastertide: return tide
        case .ascension: return ascension
        }
    }

    static let lent = SeasonPalette(
        light: SeasonTones(background: 0xFFF6F0F4, surface: 0xFFFFFFFF, ink: 0xFF2A1F2E,
                           muted: 0xFF6F5F70, accent: 0xFF9A5A1E, line: 0xFFE6DBE3),
        dark: SeasonTones(background: 0xFF1B1420, surface: 0xFF261C2C, ink: 0xFFF2E6EE,
                          muted: 0xFFB9A6B8, accent: 0xFFE8A86E, line: 0xFF3A2C40)
    )

    static let friday = SeasonPalette(
        light: SeasonTones(background: 0xFFF5EFEF, surface: 0xFFFFFFFF, ink: 0xFF2A1A1E,
                           muted: 0xFF7A6468, accent: 0xFFA83A32, line: 0xFFE8DCDC),
        dark: SeasonTones(background: 0xFF0F0B0E, surface: 0xFF1A1317, ink: 0xFFECE2E4,
                          muted: 0xFFA38E94, accent: 0xFFD0564C, line: 0xFF2C2026)
    )

    static let easter = SeasonPalette(
        light: SeasonTones(background: 0xFFFBF7EF, surface: 0xFFFFFFFF, ink: 0xFF2A2230,
                           muted: 0xFF7B6F80, accent: 0xFFA87A1C, line: 0xFFEEE2C8),
        dark: SeasonTones(background: 0xFF1A1612, surface: 0xFF241F19, ink: 0xFFF4ECDC,
                          muted: 0xFFB6AA96, accent: 0xFFE2B24E, line: 0xFF3A3226)
    )

    static let tide = SeasonPalette(
        light: SeasonTones(background: 0xFFF5F3EE, surface: 0xFFFFFFFF, ink: 0xFF22262D,
                           muted: 0xFF6E7480, accent: 0xFF3B6488, line: 0xFFE2DDD0),
        dark: SeasonTones(background: 0xFF11161C, surface: 0xFF1A212A, ink: 0xFFE6EBF1,
                          muted: 0xFF98A4B2, accent: 0xFF86B2D8, line: 0xFF2A3440)
    )

    static let ascension = SeasonPalette(
        light: SeasonTones(background: 0xFFF4F8FC, surface: 0xFFFFFFFF, ink: 0xFF1D2836,
                           muted: 0xFF66768A, accent: 0xFF2D6AA6, line: 0xFFDCE8F4),
        dark: SeasonTones(background: 0xFF0F1622, surface: 0xFF172133, ink: 0xFFE8EEF6,
                          muted: 0xFF94A3B8, accent: 0xFF8CBCEC, line: 0xFF26344A)
    )
}

/// The app-wide colour roles derived from the tones, like Android's `toColorScheme`.
nonisolated struct SeasonScheme: Equatable, Sendable {
    let primary: UInt32
    let onPrimary: UInt32
    let primaryContainer: UInt32
    let background: UInt32
    let surface: UInt32
    let surfaceVariant: UInt32
    let onSurface: UInt32
    let onSurfaceVariant: UInt32
    let outlineVariant: UInt32

    private static let containerTint: Float = 0.18
    private static let variantTint: Float = 0.06

    init(tones: SeasonTones, dark: Bool) {
        let container = compositeOver(withAlpha(tones.accent, Self.containerTint), tones.surface)
        let variant = compositeOver(withAlpha(tones.accent, Self.variantTint),
                                    compositeOver(withAlpha(tones.line, 0.5), tones.surface))
        primary = tones.accent
        onPrimary = readableOn(tones.accent)
        primaryContainer = container
        background = tones.background
        // Android: the light scheme uses the background as its surface, the dark one the surface tone.
        surface = dark ? tones.surface : tones.background
        surfaceVariant = variant
        onSurface = tones.ink
        onSurfaceVariant = tones.muted
        outlineVariant = tones.line
    }
}

/// Source-over of a translucent colour on an opaque one.
nonisolated func compositeOver(_ top: UInt32, _ bottom: UInt32) -> UInt32 {
    let a = Float((top >> 24) & 0xFF) / 255
    func ch(_ shift: UInt32) -> UInt32 {
        let t = Float((top >> shift) & 0xFF)
        let b = Float((bottom >> shift) & 0xFF)
        return UInt32((t * a + b * (1 - a)).rounded()) & 0xFF
    }
    return 0xFF00_0000 | (ch(16) << 16) | (ch(8) << 8) | ch(0)
}

/// Relative luminance (sRGB, like Compose `Color.luminance()`).
nonisolated func luminance(_ c: UInt32) -> Float {
    func lin(_ shift: UInt32) -> Float {
        let v = Float((c >> shift) & 0xFF) / 255
        return v <= 0.04045 ? v / 12.92 : powf((v + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * lin(16) + 0.7152 * lin(8) + 0.0722 * lin(0)
}

/// Dark ink on light accents, white on dark ones.
nonisolated func readableOn(_ c: UInt32) -> UInt32 {
    luminance(c) > 0.45 ? 0xFF15110F : 0xFFFFFFFF
}

extension Color {
    /// SwiftUI colour from packed 0xAARRGGBB.
    init(argb: UInt32) {
        self.init(
            .sRGB,
            red: Double((argb >> 16) & 0xFF) / 255,
            green: Double((argb >> 8) & 0xFF) / 255,
            blue: Double(argb & 0xFF) / 255,
            opacity: Double((argb >> 24) & 0xFF) / 255
        )
    }
}
