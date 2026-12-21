import XCTest
@testable import CSI_Hymns_App

/// Port of Android LiturgicalCalendarTest.
final class LiturgicalCalendarTests: XCTestCase {

    private func on(_ y: Int, _ m: Int, _ day: Int) throws -> SeasonDay {
        try XCTUnwrap(LiturgicalCalendar.seasonOn(d(y, m, day)))
    }

    func testComputesWesternEasterForKnownYears() {
        XCTAssertEqual(LiturgicalCalendar.easter(2026), d(2026, 4, 5))
        XCTAssertEqual(LiturgicalCalendar.easter(2027), d(2027, 3, 28))
        XCTAssertEqual(LiturgicalCalendar.easter(2028), d(2028, 4, 16))
        XCTAssertEqual(LiturgicalCalendar.easter(2038), d(2038, 4, 25))
        XCTAssertEqual(LiturgicalCalendar.easter(2035), d(2035, 3, 25))
    }

    func testReturnsNilOutsideTheLentToPentecostWindow() {
        XCTAssertNil(LiturgicalCalendar.seasonOn(d(2026, 12, 7)))
        XCTAssertNil(LiturgicalCalendar.seasonOn(d(2027, 2, 9)))
        XCTAssertNil(LiturgicalCalendar.seasonOn(d(2027, 5, 16)))
    }

    func testAshWednesdayIsLentDay1AndSundaysAreNotCounted() throws {
        let ash = try on(2027, 2, 10)
        XCTAssertEqual(ash.season, .lent)
        XCTAssertEqual(ash.lentDay, 1)
        // First Sunday of Lent keeps the Saturday count
        XCTAssertEqual(try on(2027, 2, 13).lentDay, 4)
        XCTAssertEqual(try on(2027, 2, 14).lentDay, 4)
        XCTAssertEqual(try on(2027, 2, 15).lentDay, 5)
    }

    func testHolyWeekAndTheTriduumLandOnTheRightDays() throws {
        let palm = try on(2027, 3, 21)
        XCTAssertEqual(palm.season, .holyWeek)
        XCTAssertTrue(palm.isPalmSunday)
        XCTAssertEqual(try on(2027, 3, 25).season, .holyWeek)
        let friday = try on(2027, 3, 26)
        XCTAssertEqual(friday.season, .goodFriday)
        XCTAssertEqual(friday.lentDay, 39)
        let saturday = try on(2027, 3, 27)
        XCTAssertEqual(saturday.season, .holySaturday)
        XCTAssertEqual(saturday.lentDay, 40)
    }

    func testLaetareSundayIsTheFourthSundayOfLent() throws {
        XCTAssertTrue(try on(2027, 3, 7).isLaetare)
        XCTAssertFalse(try on(2027, 3, 8).isLaetare)
    }

    func testEasterWeekThenEastertideThenAscensionUntilPentecostEve() throws {
        let easter = try on(2027, 3, 28)
        XCTAssertEqual(easter.season, .easterWeek)
        XCTAssertTrue(easter.isEasterDay)
        XCTAssertEqual(easter.eastertideDay, 1)
        let lowSunday = try on(2027, 4, 4)
        XCTAssertEqual(lowSunday.season, .easterWeek)
        XCTAssertEqual(lowSunday.eastertideDay, 8)
        let tide = try on(2027, 4, 5)
        XCTAssertEqual(tide.season, .eastertide)
        XCTAssertEqual(tide.eastertideDay, 9)
        XCTAssertEqual(try on(2027, 5, 5).eastertideDay, 39)
        let asc = try on(2027, 5, 6)
        XCTAssertEqual(asc.season, .ascension)
        XCTAssertTrue(asc.isAscensionDay)
        XCTAssertEqual(asc.daysToPentecost, 10)
        let eve = try on(2027, 5, 15)
        XCTAssertEqual(eve.season, .ascension)
        XCTAssertEqual(eve.daysToPentecost, 1)
    }

    func testCountsDownToPalmSundayAndAscension() throws {
        XCTAssertEqual(try on(2027, 2, 16).daysToPalmSunday, 33)
        XCTAssertEqual(try on(2027, 4, 22).daysToAscension, 14)
    }

    func test2028DatesFollowItsOwnEaster() throws {
        XCTAssertEqual(try on(2028, 3, 1).season, .lent)
        XCTAssertEqual(try on(2028, 4, 14).season, .goodFriday)
        XCTAssertEqual(try on(2028, 5, 25).season, .ascension)
        XCTAssertNil(LiturgicalCalendar.seasonOn(d(2028, 6, 4)))
    }

    func testForcedSeasonBuildsARepresentativeDay() {
        let forced = LiturgicalCalendar.representative(.eastertide, today: d(2026, 12, 7))
        XCTAssertEqual(forced.season, .eastertide)
        XCTAssertTrue((9...39).contains(forced.eastertideDay))
    }
}
