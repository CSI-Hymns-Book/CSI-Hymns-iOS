import Foundation
import Observation
import SwiftUI

/// Resolves which Lent-to-Pentecost day (if any) the app themes, and owns the season's local
/// preferences. `day` is nil whenever Christmas mode is on, the user switched the theme off,
/// the admin set `season_mode` to off, or today is outside Ash Wednesday ... Pentecost eve.
@MainActor
@Observable
final class SeasonService {
    static let shared = SeasonService()

    /// The device's local date; refreshed when the app becomes active (not at midnight).
    private(set) var today = LocalDate.today()
    /// The user's "Season theme" switch (default on).
    private(set) var userEnabled: Bool
    /// Admin Local Override Mode and its saved config, read once and on `localConfigChanged()`.
    private var overridesOn = false
    private var localConfig: [String: Any]?

    private init() {
        userEnabled = UserDefaults.standard.object(forKey: SeasonConfig.themeKey) as? Bool ?? true
        loadLocalConfig()
    }

    /// The admin mode in force: the local override (Local Override Mode) or the remote value.
    var mode: SeasonMode {
        SeasonMode.parse(SeasonConfig.effectiveMode(
            remote: AppConfigService.shared.config.seasonMode,
            overridesOn: overridesOn,
            localConfig: localConfig
        ))
    }

    /// The themed day, or nil for the normal app. Christmas always wins.
    var day: SeasonDay? {
        resolveSeason(
            today: today,
            mode: mode,
            userEnabled: userEnabled,
            christmasOn: ChristmasModeService.shared.isChristmasTime
        )
    }

    func refreshDate() {
        let now = LocalDate.today()
        if now != today { today = now }
    }

    /// Call after Local Override Mode or the local admin config changes.
    func localConfigChanged() { loadLocalConfig() }

    private func loadLocalConfig() {
        let defaults = UserDefaults.standard
        overridesOn = defaults.bool(forKey: SeasonConfig.adminLocalOverrideKey)
        localConfig = defaults.data(forKey: SeasonConfig.adminLocalConfigKey)
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }

    func setUserEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: SeasonConfig.themeKey)
        userEnabled = enabled
    }

    func hasSeenIntro(_ key: String) -> Bool {
        UserDefaults.standard.bool(forKey: SeasonConfig.introSeenPrefix + key)
    }

    func markIntroSeen(_ key: String) {
        UserDefaults.standard.set(true, forKey: SeasonConfig.introSeenPrefix + key)
    }

    /// Runs after each successful config fetch (never on a failure).
    func applyForcePush(serverVersion: Int?) {
        let defaults = UserDefaults.standard
        let state = SeasonPushState(
            userEnabled: userEnabled,
            appliedVersion: defaults.object(forKey: SeasonConfig.forcePushAppliedKey) as? Int
        )
        let next = state.afterFetch(serverVersion: serverVersion)
        guard next != state else { return }
        if let version = next.appliedVersion { defaults.set(version, forKey: SeasonConfig.forcePushAppliedKey) }
        if next.userEnabled != userEnabled { setUserEnabled(next.userEnabled) }
    }
}

private struct SeasonDayKey: EnvironmentKey {
    static let defaultValue: SeasonDay? = nil
}

extension EnvironmentValues {
    /// The themed season day (Android `LocalSeasonDay`); nil outside the season or in Christmas mode.
    var seasonDay: SeasonDay? {
        get { self[SeasonDayKey.self] }
        set { self[SeasonDayKey.self] = newValue }
    }
}
