import XCTest
@testable import CSI_Hymns_App

/// Port of Android SeasonModeAndPushTest, plus the iOS force-push decision helpers.
@MainActor
final class SeasonModeAndPushTests: XCTestCase {

    private let lentDay = d(2027, 2, 20)
    private let december = d(2026, 12, 7)
    private let goodFriday = d(2027, 3, 26)

    private var allModes: [SeasonMode] { [.auto, .off] + LiturgicalSeason.allCases.map { .forced($0) } }

    func testParsesEverySeasonNameInAnyCase() {
        let expected: [String: LiturgicalSeason] = [
            "lent": .lent, "holy_week": .holyWeek, "good_friday": .goodFriday, "holy_saturday": .holySaturday,
            "easter_week": .easterWeek, "eastertide": .eastertide, "ascension": .ascension,
        ]
        for (raw, season) in expected {
            XCTAssertEqual(SeasonMode.parse(raw), .forced(season))
            XCTAssertEqual(SeasonMode.parse(raw.uppercased()), .forced(season))
            XCTAssertEqual(SeasonMode.parse("  \(raw.prefix(1).uppercased() + raw.dropFirst())\t"), .forced(season))
            XCTAssertEqual(SeasonMode.forced(season).storageValue, raw)
        }
        XCTAssertEqual(SeasonMode.parse("EasterTide"), .forced(.eastertide))
    }

    func testAutoAndOffParseInAnyCase() {
        for raw in ["auto", "AUTO", " Auto ", "aUtO"] { XCTAssertEqual(SeasonMode.parse(raw), .auto) }
        for raw in ["off", "OFF", " Off\n", "oFf"] { XCTAssertEqual(SeasonMode.parse(raw), .off) }
        XCTAssertEqual(SeasonMode.auto.storageValue, "auto")
        XCTAssertEqual(SeasonMode.off.storageValue, "off")
    }

    func testNilBlankAndUnknownValuesFallBackToAuto() {
        let values: [String?] = [nil, "", "   ", "pentecost", "good friday", "holy-week", "lent!", "true", "1"]
        for raw in values { XCTAssertEqual(SeasonMode.parse(raw), .auto, "value '\(raw ?? "nil")'") }
    }

    func testChristmasWinsOverEveryModeAndUserChoice() {
        for mode in allModes {
            for user in [true, false] {
                XCTAssertNil(resolveSeason(today: lentDay, mode: mode, userEnabled: user, christmasOn: true), "\(mode) user=\(user)")
            }
        }
    }

    func testUserSwitchOffHidesEveryMode() {
        for mode in allModes {
            XCTAssertNil(resolveSeason(today: lentDay, mode: mode, userEnabled: false, christmasOn: false))
        }
    }

    func testAdminOffHidesTheSeasonEvenInsideItsDates() {
        XCTAssertNil(resolveSeason(today: lentDay, mode: .off, userEnabled: true, christmasOn: false))
        XCTAssertNil(resolveSeason(today: goodFriday, mode: .off, userEnabled: true, christmasOn: false))
    }

    func testAutoFollowsTheCalendar() {
        XCTAssertEqual(resolveSeason(today: lentDay, mode: .auto, userEnabled: true, christmasOn: false)?.season, .lent)
        XCTAssertEqual(resolveSeason(today: goodFriday, mode: .auto, userEnabled: true, christmasOn: false)?.date, goodFriday)
        XCTAssertNil(resolveSeason(today: december, mode: .auto, userEnabled: true, christmasOn: false))
    }

    func testForcedModeShowsTheSeasonOutsideItsDatesAndTodayInsideThem() {
        for s in LiturgicalSeason.allCases {
            XCTAssertEqual(resolveSeason(today: december, mode: .forced(s), userEnabled: true, christmasOn: false)?.season, s)
        }
        let inside = resolveSeason(today: goodFriday, mode: .forced(.goodFriday), userEnabled: true, christmasOn: false)
        XCTAssertEqual(inside?.date, goodFriday)
        let other = resolveSeason(today: lentDay, mode: .forced(.ascension), userEnabled: true, christmasOn: false)
        XCTAssertEqual(other?.season, .ascension)
    }

    func testForcePushAdoptsTheFirstVersionWithoutTouchingTheSwitch() {
        let off = SeasonPushState(userEnabled: false, appliedVersion: nil)
        XCTAssertEqual(off.afterFetch(serverVersion: 3), SeasonPushState(userEnabled: false, appliedVersion: 3))
        XCTAssertEqual(SeasonPushState(userEnabled: true, appliedVersion: nil).afterFetch(serverVersion: 0),
                       SeasonPushState(userEnabled: true, appliedVersion: 0))
    }

    func testMissingServerVersionChangesNothing() {
        XCTAssertEqual(SeasonPushState(userEnabled: false, appliedVersion: nil).afterFetch(serverVersion: nil),
                       SeasonPushState(userEnabled: false, appliedVersion: nil))
        XCTAssertEqual(SeasonPushState(userEnabled: false, appliedVersion: 2).afterFetch(serverVersion: nil),
                       SeasonPushState(userEnabled: false, appliedVersion: 2))
    }

    func testANewerVersionSwitchesTheThemeBackOnOnce() {
        XCTAssertEqual(SeasonPushState(userEnabled: false, appliedVersion: 1).afterFetch(serverVersion: 2),
                       SeasonPushState(userEnabled: true, appliedVersion: 2))
        XCTAssertEqual(SeasonPushState(userEnabled: true, appliedVersion: 1).afterFetch(serverVersion: 2),
                       SeasonPushState(userEnabled: true, appliedVersion: 2))
    }

    func testTheSameVersionIsANoOpSoTheUserCanSwitchOffAgain() {
        XCTAssertEqual(SeasonPushState(userEnabled: false, appliedVersion: 2).afterFetch(serverVersion: 2),
                       SeasonPushState(userEnabled: false, appliedVersion: 2))
    }

    func testFullForcePushFlowAcrossFetches() {
        var state = SeasonPushState(userEnabled: true, appliedVersion: nil)
        state = state.afterFetch(serverVersion: 1) // first run: adopt
        XCTAssertEqual(state, SeasonPushState(userEnabled: true, appliedVersion: 1))
        state = SeasonPushState(userEnabled: false, appliedVersion: state.appliedVersion) // user switches off
        state = state.afterFetch(serverVersion: 1) // nothing new
        XCTAssertEqual(state, SeasonPushState(userEnabled: false, appliedVersion: 1))
        state = state.afterFetch(serverVersion: nil) // failed fetch
        XCTAssertEqual(state, SeasonPushState(userEnabled: false, appliedVersion: 1))
        state = state.afterFetch(serverVersion: 2) // admin pushes
        XCTAssertEqual(state, SeasonPushState(userEnabled: true, appliedVersion: 2))
        state = SeasonPushState(userEnabled: false, appliedVersion: 2).afterFetch(serverVersion: 2) // off again, stays off
        XCTAssertEqual(state, SeasonPushState(userEnabled: false, appliedVersion: 2))
        state = state.afterFetch(serverVersion: 3)
        XCTAssertEqual(state, SeasonPushState(userEnabled: true, appliedVersion: 3))
    }

    /// The season push reuses the Christmas decision with "server Christmas" fixed to true.
    func testForcePushDecisionMatchesTheChristmasRule() {
        XCTAssertEqual(ChristmasForcePush.decide(serverVersion: nil, appliedVersion: 1, serverChristmas: true), .noOp)
        XCTAssertEqual(ChristmasForcePush.decide(serverVersion: 4, appliedVersion: nil, serverChristmas: true), .adoptVersion(4))
        XCTAssertEqual(ChristmasForcePush.decide(serverVersion: 4, appliedVersion: 4, serverChristmas: true), .noOp)
        let later = ChristmasForcePush.decide(serverVersion: 5, appliedVersion: 4, serverChristmas: true)
        guard case .forceApply(let version, _) = later else { return XCTFail("expected forceApply, got \(later)") }
        XCTAssertEqual(version, 5)
    }
}
