import Foundation

/// Admin setting `season_mode` in app_config.
nonisolated enum SeasonMode: Equatable, Hashable, Sendable {
    /// Follow the church calendar (default).
    case auto
    /// Season theme off for everyone.
    case off
    /// Show this season on every phone, whatever the date (previews and testing).
    case forced(LiturgicalSeason)

    var storageValue: String {
        switch self {
        case .auto: return "auto"
        case .off: return "off"
        case .forced(let season): return season.name.lowercased()
        }
    }

    /// Every option the admin picker offers, in Android's order.
    static var allOptions: [SeasonMode] {
        [.auto, .off] + LiturgicalSeason.allCases.map { .forced($0) }
    }

    static func parse(_ raw: String?) -> SeasonMode {
        let value = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch value {
        case "", SeasonMode.auto.storageValue: return .auto
        case SeasonMode.off.storageValue: return .off
        default:
            if let season = LiturgicalSeason.allCases.first(where: { $0.name.lowercased() == value }) {
                return .forced(season)
            }
            return .auto
        }
    }
}

/// Which season day to theme, or nil for the normal app.
/// Christmas always wins; then the user's switch; then the admin mode.
nonisolated func resolveSeason(
    today: LocalDate,
    mode: SeasonMode,
    userEnabled: Bool,
    christmasOn: Bool
) -> SeasonDay? {
    if christmasOn || !userEnabled { return nil }
    switch mode {
    case .auto: return LiturgicalCalendar.seasonOn(today)
    case .off: return nil
    case .forced(let season): return LiturgicalCalendar.representative(season, today: today)
    }
}

/// Admin label for a mode (Android `seasonModeLabel`).
nonisolated func seasonModeLabel(_ mode: SeasonMode) -> String {
    switch mode {
    case .auto: return "Automatic (church calendar)"
    case .off: return "Off for everyone"
    case .forced(let season):
        // "GOOD_FRIDAY" -> "Good friday", like Android.
        let words = season.name.lowercased().replacingOccurrences(of: "_", with: " ")
        return "Force: " + words.prefix(1).uppercased() + words.dropFirst()
    }
}

/// The user's season switch and the last season force-push version this device applied.
struct SeasonPushState: Equatable, Sendable {
    let userEnabled: Bool
    let appliedVersion: Int?

    /// Admin "force season theme push" (`season_force_push_version`), run after each successful
    /// config fetch. Same versioning as the Christmas push: the first version seen is only adopted,
    /// a different later version switches the user's theme back on once, and a missing version
    /// changes nothing. The user can switch it off again afterwards.
    func afterFetch(serverVersion: Int?) -> SeasonPushState {
        switch ChristmasForcePush.decide(serverVersion: serverVersion, appliedVersion: appliedVersion, serverChristmas: true) {
        case .noOp: return self
        case .adoptVersion(let version): return SeasonPushState(userEnabled: userEnabled, appliedVersion: version)
        case .forceApply(let version, _): return SeasonPushState(userEnabled: true, appliedVersion: version)
        }
    }
}
