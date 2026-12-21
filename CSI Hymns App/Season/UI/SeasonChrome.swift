import SwiftUI

private let badgeTint: Double = 0.16
private let topStripBarHeight: CGFloat = 64
private let readerWashAlpha: Double = 0.16
private let readerWashHeight: CGFloat = 220

/// Small accent pill with the season emblem, e.g. "Day 12" or "He is risen".
struct SeasonBadge: View {
    let emblem: SeasonEmblem
    let text: String
    let tint: Color

    var body: some View {
        HStack(spacing: 5) {
            SeasonStrokeIcon(paths: emblem.paths, color: tint, size: 13)
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule().fill(tint.opacity(badgeTint)))
        .fixedSize()
    }
}

/// Badge for the current season, or nothing when no season is themed.
struct CurrentSeasonBadge: View {
    @Environment(\.seasonDay) private var day
    private let theme = ThemeManager.shared

    var body: some View {
        if let day {
            let p = SeasonTexts.present(day)
            SeasonBadge(emblem: p.emblem, text: p.badge, tint: theme.accentColor)
                .padding(.trailing, 6)
        }
    }
}

/// Static strip of the season scene fading into the screen background, filling the top bar area
/// (status bar plus navigation bar, at least 64 pt). Draws nothing when no season is themed.
struct SeasonTopStrip: View {
    @Environment(\.seasonDay) private var day
    private let theme = ThemeManager.shared

    var body: some View {
        if let day {
            let p = SeasonTexts.present(day)
            GeometryReader { geo in
                let height = max(geo.safeAreaInsets.top, topStripBarHeight)
                let background = theme.backgroundColor
                ZStack {
                    SeasonSceneBand(scene: p.scene, cropCenterY: p.bandCenterY, lentDay: max(day.lentDay, 1),
                                    night: day.season == .holySaturday)
                    LinearGradient(stops: [
                        .init(color: background.opacity(0), location: 0),
                        .init(color: background.opacity(0.35), location: 0.45),
                        .init(color: background.opacity(0.85), location: 0.8),
                        .init(color: background, location: 1),
                    ], startPoint: .top, endPoint: .bottom)
                }
                .frame(width: geo.size.width, height: height)
                .ignoresSafeArea(edges: .top)
            }
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

extension View {
    /// Puts the season strip under this screen's top bar (over the screen's own opaque background,
    /// never taking touches); no-op outside the season.
    func seasonTopStrip() -> some View {
        overlay(alignment: .top) { SeasonTopStrip() }
    }

    /// Adds the season badge to the trailing toolbar; no-op outside the season.
    func seasonToolbarBadge() -> some View {
        modifier(SeasonToolbarBadgeModifier())
    }
}

private struct SeasonToolbarBadgeModifier: ViewModifier {
    @Environment(\.seasonDay) private var day

    func body(content: Content) -> some View {
        if day != nil {
            content.toolbar {
                ToolbarItem(placement: .topBarTrailing) { CurrentSeasonBadge() }
                    .sharedBackgroundVisibility(.hidden)
            }
        } else {
            content
        }
    }
}

/// Header with a strip of the season scene and the season name (Android drawer header).
/// iOS has no drawer, so it sits at the top of Settings, which the home menu button opens.
struct SeasonDrawerHeader: View {
    @Environment(\.seasonDay) private var day
    private let theme = ThemeManager.shared

    var body: some View {
        if let day {
            let p = SeasonTexts.present(day)
            let accent = theme.accentColor
            VStack(alignment: .leading, spacing: 0) {
                SeasonSceneBand(scene: p.scene, cropCenterY: p.bandCenterY, lentDay: max(day.lentDay, 1),
                                night: day.season == .holySaturday)
                    .frame(height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                HStack(spacing: 5) {
                    SeasonStrokeIcon(paths: p.emblem.paths, color: accent, size: 12)
                    Text(p.small.uppercased())
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .tracking(1.3)
                        .foregroundStyle(accent)
                        .lineLimit(1)
                }
                .padding(.top, 10)
                .padding(.leading, 4)
                Text(SeasonTexts.seasonName(day))
                    .font(.system(size: 22, weight: .semibold, design: .serif))
                    .foregroundStyle(theme.textPrimary)
                    .padding(.leading, 4)
                Text(p.sub)
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .padding(.leading, 4)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }
}

/// Reader backdrop for the season: the background with a soft accent wash over the top 220 pt.
/// Pure drawing, no images. Draws nothing outside the season.
struct SeasonReaderWash: View {
    @Environment(\.seasonDay) private var day
    private let theme = ThemeManager.shared

    var body: some View {
        if day != nil {
            ZStack(alignment: .top) {
                theme.backgroundColor
                LinearGradient(colors: [theme.accentColor.opacity(readerWashAlpha), theme.accentColor.opacity(0)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: readerWashHeight)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }
}
