import XCTest
@testable import CSI_Hymns_App

/// iOS adaptation of Android data/SeasonAppConfigTest: fetched keys, parsing, coalescing, the remote-config
/// cache entries and the admin local override. (iOS caches in the "remote_app_config_cache_v1" dictionary
/// and keeps the admin override in "admin_local_config", so those parts test the pure helpers.)
@MainActor
final class SeasonAppConfigTests: XCTestCase {

    func testRemoteFetchAsksForBothSeasonKeys() {
        XCTAssertTrue(AppConfigKeys.fetched.contains(AppConfigKeys.seasonMode))
        XCTAssertTrue(AppConfigKeys.fetched.contains(AppConfigKeys.seasonForcePushVersion))
        XCTAssertEqual(Set(AppConfigKeys.fetched).count, AppConfigKeys.fetched.count)
    }

    func testRemoteKeyNamesAreStable() {
        XCTAssertEqual(AppConfigKeys.seasonMode, "season_mode")
        XCTAssertEqual(AppConfigKeys.seasonForcePushVersion, "season_force_push_version")
        XCTAssertEqual(SeasonConfig.modeKey, AppConfigKeys.seasonMode)
        XCTAssertEqual(SeasonConfig.forcePushVersionKey, AppConfigKeys.seasonForcePushVersion)
    }

    func testSeasonModeTextIsTrimmedAndBlankMeansMissing() {
        XCTAssertEqual(SeasonConfig.parseText(" good_friday \n"), "good_friday")
        XCTAssertEqual(SeasonConfig.parseText("Auto"), "Auto")
        XCTAssertNil(SeasonConfig.parseText("   "))
        XCTAssertNil(SeasonConfig.parseText(""))
        XCTAssertNil(SeasonConfig.parseText(nil))
    }

    func testPushVersionMustBeAWholeNumber() {
        XCTAssertEqual(SeasonConfig.parseWholeNumber("3"), 3)
        XCTAssertEqual(SeasonConfig.parseWholeNumber(" 0 "), 0)
        XCTAssertEqual(SeasonConfig.parseWholeNumber("3000000000"), 3_000_000_000)
        XCTAssertNil(SeasonConfig.parseWholeNumber("2.0"))
        XCTAssertNil(SeasonConfig.parseWholeNumber("abc"))
        XCTAssertNil(SeasonConfig.parseWholeNumber(""))
        XCTAssertNil(SeasonConfig.parseWholeNumber(nil))
    }

    func testJsonbValuesArriveAsPlainStrings() throws {
        func value(_ json: String) throws -> AppConfigValue {
            try JSONDecoder().decode(AppConfigValue.self, from: Data(json.utf8))
        }
        XCTAssertEqual(try value("3").stringValue, "3")
        XCTAssertEqual(try value("3000000000").stringValue, "3000000000")
        XCTAssertEqual(try value("\"good_friday\"").stringValue, "good_friday")
        XCTAssertNil(SeasonConfig.parseText(try value("null").stringValue))
        XCTAssertEqual(SeasonConfig.parseWholeNumber(try value("3").stringValue), 3)
    }

    func testEmptyCacheHasNoSeasonValues() {
        let cached = RemoteAppConfig().withSeasonCache([:])
        XCTAssertNil(cached.seasonMode)
        XCTAssertNil(cached.seasonForcePushVersion)
    }

    func testFetchedSeasonValuesAreCached() throws {
        var fetched = RemoteAppConfig()
        fetched.seasonMode = "good_friday"
        fetched.seasonForcePushVersion = 4
        let entries = fetched.seasonCacheEntries
        XCTAssertEqual(entries["season_mode"] as? String, "good_friday")
        XCTAssertEqual(entries["season_force_push_version"] as? Int, 4)
        // Round trip through the JSON the cache is stored as.
        let data = try JSONSerialization.data(withJSONObject: entries)
        let back = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let cached = RemoteAppConfig().withSeasonCache(back)
        XCTAssertEqual(cached.seasonMode, "good_friday")
        XCTAssertEqual(cached.seasonForcePushVersion, 4)
    }

    func testMissingValuesWriteNoCacheEntries() {
        XCTAssertTrue(RemoteAppConfig().seasonCacheEntries.isEmpty)
    }

    func testCoalesceKeepsPreviousSeasonValuesWhenAFetchOmitsThem() {
        var previous = RemoteAppConfig()
        previous.seasonMode = "eastertide"
        previous.seasonForcePushVersion = 7
        XCTAssertEqual(RemoteAppConfig().coalescing(previous).seasonMode, "eastertide")
        XCTAssertEqual(RemoteAppConfig().coalescing(previous).seasonForcePushVersion, 7)
        var off = RemoteAppConfig()
        off.seasonMode = "off"
        XCTAssertEqual(off.coalescing(previous).seasonMode, "off")
    }

    func testNewerFetchedValuesReplaceTheOldOnes() {
        var old = RemoteAppConfig()
        old.seasonMode = "lent"
        old.seasonForcePushVersion = 0
        var newer = RemoteAppConfig()
        newer.seasonMode = "auto"
        newer.seasonForcePushVersion = 1
        let merged = newer.coalescing(old)
        XCTAssertEqual(merged.seasonMode, "auto")
        XCTAssertEqual(merged.seasonForcePushVersion, 1)
    }

    func testAdminLocalOverrideOfSeasonModeAppliesOnlyWhenOverridesAreOn() {
        let local: [String: Any] = ["season_mode": "ascension"]
        XCTAssertEqual(SeasonConfig.effectiveMode(remote: "auto", overridesOn: false, localConfig: local), "auto")
        XCTAssertEqual(SeasonConfig.effectiveMode(remote: "auto", overridesOn: true, localConfig: local), "ascension")
        XCTAssertEqual(SeasonConfig.effectiveMode(remote: "auto", overridesOn: true, localConfig: nil), "auto")
        XCTAssertEqual(SeasonConfig.effectiveMode(remote: "auto", overridesOn: true, localConfig: ["season_mode": "  "]), "auto")
    }

    func testLocalAdminSavesKeepTheSeasonKeys() {
        let saved: [String: Any] = ["season_mode": "lent", "season_force_push_version": 2, "is_christmas_time": true]
        let fresh: [String: Any] = ["is_christmas_time": false]
        let merged = SeasonConfig.keepingSeasonKeys(of: saved, in: fresh)
        XCTAssertEqual(merged["season_mode"] as? String, "lent")
        XCTAssertEqual(merged["season_force_push_version"] as? Int, 2)
        XCTAssertEqual(merged["is_christmas_time"] as? Bool, false)
        let updated = SeasonConfig.settingLocal("off", for: "season_mode", in: saved)
        XCTAssertEqual(updated["season_mode"] as? String, "off")
        XCTAssertEqual(saved["season_mode"] as? String, "lent")
    }
}
