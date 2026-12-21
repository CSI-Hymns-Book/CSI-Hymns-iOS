import SwiftUI

/// The season look for the app-wide tokens: active only when a season day is themed and
/// Christmas mode is off (Christmas always wins). AMOLED keeps its black surfaces.
struct SeasonThemeTokens {
    let tones: SeasonTones
    let scheme: SeasonScheme
    let amoled: Bool

    var accent: Color { Color(argb: scheme.primary) }
    var background: Color { amoled ? .black : Color(argb: scheme.background) }
    var secondaryBackground: Color { amoled ? Color(hex: "121212") : Color(argb: scheme.surface) }
    var card: Color { amoled ? Color(hex: "181818") : Color(argb: tones.surface) }
    var cardStroke: Color { Color(argb: tones.line) }
    var textPrimary: Color { Color(argb: tones.ink) }
    var textSecondary: Color { Color(argb: tones.muted) }
    var gradient: LinearGradient {
        LinearGradient(colors: [background, amoled ? .black : Color(argb: scheme.surface)], startPoint: .top, endPoint: .bottom)
    }
}

extension ThemeManager {
    /// Season tokens, or nil for the normal (or Christmas) look.
    var seasonTokens: SeasonThemeTokens? {
        if ChristmasModeService.shared.isChristmasTime { return nil }
        guard let day = SeasonService.shared.day else { return nil }
        let dark = effectiveIsDark
        let tones = SeasonPalette.forSeason(day.season).tones(dark: dark)
        return SeasonThemeTokens(tones: tones, scheme: SeasonScheme(tones: tones, dark: dark), amoled: activeTheme == .amoled)
    }
}
