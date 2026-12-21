import Foundation

/// How the season values live in the remote-config cache dictionary ("remote_app_config_cache_v1").
extension RemoteAppConfig {
    /// Cache entries for the season values that are present (missing values write nothing).
    var seasonCacheEntries: [String: Any] {
        var entries: [String: Any] = [:]
        if let seasonMode { entries[AppConfigKeys.seasonMode] = seasonMode }
        if let seasonForcePushVersion { entries[AppConfigKeys.seasonForcePushVersion] = seasonForcePushVersion }
        return entries
    }

    /// A copy with the season values read back from a cache dictionary.
    func withSeasonCache(_ cache: [String: Any]) -> RemoteAppConfig {
        var copy = self
        copy.seasonMode = cache[AppConfigKeys.seasonMode] as? String
        copy.seasonForcePushVersion = cache[AppConfigKeys.seasonForcePushVersion] as? Int
        return copy
    }
}
