import Foundation

/// Remote-config parsing and local preference keys for the season theme (Android AppConfigRepository parity).
nonisolated enum SeasonConfig {
    /// User switch "Season theme" (default on).
    static let themeKey = "season_theme"
    /// Last season force-push version applied or adopted on this device.
    static let forcePushAppliedKey = "season_force_push_applied"
    /// Prefix of the one-time intro flags (`season_intro_seen_<introKey>`).
    static let introSeenPrefix = "season_intro_seen_"
    /// Admin "Local Override Mode" switch and its saved config map (existing iOS admin keys).
    static let adminLocalOverrideKey = "admin_local_override"
    static let adminLocalConfigKey = "admin_local_config"
    /// Remote keys (mirrored in `AppConfigKeys`).
    static let modeKey = "season_mode"
    static let forcePushVersionKey = "season_force_push_version"

    /// `season_mode`: trimmed; blank or missing means "no value".
    static func parseText(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    /// `season_force_push_version`: a whole number only ("2.0" or text means "no value").
    static func parseWholeNumber(_ raw: String?) -> Int? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return Int(trimmed)
    }

    /// The season mode the app uses: the admin's local override when Local Override Mode is on
    /// and it holds a `season_mode`, otherwise the fetched/cached remote value.
    static func effectiveMode(remote: String?, overridesOn: Bool, localConfig: [String: Any]?) -> String? {
        if overridesOn, let local = parseText(localConfig?[modeKey] as? String) { return local }
        return remote
    }

    /// Copies the season keys of the saved local admin config into a freshly built one, so a general
    /// "Push Config Update" in Local Override Mode does not drop the local season settings.
    static func keepingSeasonKeys(of saved: [String: Any]?, in fresh: [String: Any]) -> [String: Any] {
        var merged = fresh
        for key in [modeKey, forcePushVersionKey] where merged[key] == nil {
            if let value = saved?[key] { merged[key] = value }
        }
        return merged
    }

    /// The local admin config with one value replaced (a new dictionary; the input is untouched).
    static func settingLocal(_ value: Any, for key: String, in saved: [String: Any]?) -> [String: Any] {
        var updated = saved ?? [:]
        updated[key] = value
        return updated
    }
}
