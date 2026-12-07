import XCTest
@testable import CSI_Hymns_App

/// Port of Android SeasonResolverTest.
final class SeasonResolverTests: XCTestCase {

    private let lentDay = d(2027, 2, 20)
    private let december = d(2026, 12, 7)

    func testParsesRemoteSeasonModeValues() {
        XCTAssertEqual(SeasonMode.parse(nil), .auto)
        XCTAssertEqual(SeasonMode.parse(" auto "), .auto)
        XCTAssertEqual(SeasonMode.parse("OFF"), .off)
        XCTAssertEqual(SeasonMode.parse("good_friday"), .forced(.goodFriday))
        XCTAssertEqual(SeasonMode.parse("nonsense"), .auto)
    }

    func testRoundTripsTheStoredValue() {
        for mode in [SeasonMode.auto, .off, .forced(.ascension)] {
            XCTAssertEqual(SeasonMode.parse(mode.storageValue), mode)
        }
    }

    func testAutomaticModeFollowsTheCalendar() {
        XCTAssertEqual(resolveSeason(today: lentDay, mode: .auto, userEnabled: true, christmasOn: false)?.season, .lent)
        XCTAssertNil(resolveSeason(today: december, mode: .auto, userEnabled: true, christmasOn: false))
    }

    func testUserOffAdminOffAndChristmasAllSwitchItOff() {
        XCTAssertNil(resolveSeason(today: lentDay, mode: .auto, userEnabled: false, christmasOn: false))
        XCTAssertNil(resolveSeason(today: lentDay, mode: .off, userEnabled: true, christmasOn: false))
        XCTAssertNil(resolveSeason(today: lentDay, mode: .auto, userEnabled: true, christmasOn: true))
    }

    func testAdminCanForceASeasonOutsideItsDates() {
        let forced = resolveSeason(today: december, mode: .forced(.easterWeek), userEnabled: true, christmasOn: false)
        XCTAssertEqual(forced?.season, .easterWeek)
    }

    func testAdminLabelsMatchAndroid() {
        XCTAssertEqual(seasonModeLabel(.auto), "Automatic (church calendar)")
        XCTAssertEqual(seasonModeLabel(.off), "Off for everyone")
        XCTAssertEqual(seasonModeLabel(.forced(.goodFriday)), "Force: Good friday")
        XCTAssertEqual(seasonModeLabel(.forced(.lent)), "Force: Lent")
        XCTAssertEqual(SeasonMode.allOptions.count, 2 + LiturgicalSeason.allCases.count)
    }
}
