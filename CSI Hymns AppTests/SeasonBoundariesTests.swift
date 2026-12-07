import XCTest
@testable import CSI_Hymns_App

/// Port of Android SeasonBoundariesTest: every season edge, checked on both sides, across years
/// with early, late and edge Easters.
final class SeasonBoundariesTests: XCTestCase {

    private let years = [2000, 2008, 2011, 2026, 2027, 2028, 2038, 2285]

    private func at(_ year: Int, _ offset: Int) -> SeasonDay? {
        LiturgicalCalendar.seasonOn(LiturgicalCalendar.easter(year).plusDays(offset))
    }

    private func season(_ year: Int, _ offset: Int) -> LiturgicalSeason? { at(year, offset)?.season }

    private func day(_ year: Int, _ offset: Int) throws -> SeasonDay {
        try XCTUnwrap(at(year, offset), "\(year) E\(offset)")
    }

    func testAshWednesdayOpensLentAndTheDayBeforeIsPlain() throws {
        for y in years {
            XCTAssertNil(at(y, -47), "\(y) E-47")
            let ash = try day(y, -46)
            XCTAssertEqual(ash.season, .lent)
            XCTAssertEqual(ash.date.isoDayOfWeek, Weekday.wednesday)
            XCTAssertEqual(ash.lentDay, 1)
            XCTAssertEqual(ash.eastertideDay, 0)
        }
    }

    func testLaetareIsTheFourthSundayOfLentOnly() throws {
        for y in years {
            XCTAssertFalse(try day(y, -22).isLaetare)
            let laetare = try day(y, -21)
            XCTAssertTrue(laetare.isLaetare)
            XCTAssertEqual(laetare.date.isoDayOfWeek, Weekday.sunday)
            XCTAssertEqual(laetare.lentDay, 22)
            XCTAssertFalse(try day(y, -20).isLaetare)
        }
    }

    func testPalmSundayStartsHolyWeek() throws {
        for y in years {
            XCTAssertEqual(season(y, -8), .lent)
            XCTAssertEqual(try day(y, -8).lentDay, 34)
            let palm = try day(y, -7)
            XCTAssertEqual(palm.season, .holyWeek)
            XCTAssertTrue(palm.isPalmSunday)
            XCTAssertEqual(palm.lentDay, 34)
            XCTAssertEqual(palm.daysToPalmSunday, 0)
            XCTAssertFalse(try day(y, -6).isPalmSunday)
            XCTAssertEqual(try day(y, -6).lentDay, 35)
        }
    }

    func testMaundyThursdayIsTheLastDayOfHolyWeek() throws {
        for y in years {
            XCTAssertEqual(season(y, -4), .holyWeek)
            let maundy = try day(y, -3)
            XCTAssertEqual(maundy.season, .holyWeek)
            XCTAssertEqual(maundy.date.isoDayOfWeek, Weekday.thursday)
            XCTAssertEqual(maundy.lentDay, 38)
            XCTAssertEqual(SeasonTexts.present(maundy).chip, "Maundy Thursday")
            XCTAssertEqual(SeasonTexts.present(try day(y, -4)).chip, "Holy Week")
        }
    }

    func testGoodFridayAndHolySaturdayAreSingleDays() throws {
        for y in years {
            XCTAssertEqual(season(y, -3), .holyWeek)
            XCTAssertEqual(season(y, -2), .goodFriday)
            XCTAssertEqual(try day(y, -2).lentDay, 39)
            XCTAssertEqual(season(y, -1), .holySaturday)
            XCTAssertEqual(try day(y, -1).lentDay, 40)
            XCTAssertEqual(try day(y, -1).eastertideDay, 0)
            XCTAssertEqual(season(y, 0), .easterWeek)
        }
    }

    func testEasterDayStartsTheFortyDays() throws {
        for y in years {
            let easter = try day(y, 0)
            XCTAssertTrue(easter.isEasterDay)
            XCTAssertEqual(easter.date.isoDayOfWeek, Weekday.sunday)
            XCTAssertEqual(easter.eastertideDay, 1)
            XCTAssertEqual(easter.lentDay, 0)
            XCTAssertEqual(easter.daysToAscension, 39)
            XCTAssertFalse(try day(y, 1).isEasterDay)
        }
    }

    func testEasterWeekIsEightDaysThenEastertide() throws {
        for y in years {
            XCTAssertEqual(season(y, 7), .easterWeek)
            XCTAssertEqual(try day(y, 7).eastertideDay, 8)
            XCTAssertEqual(season(y, 8), .eastertide)
            XCTAssertEqual(try day(y, 8).eastertideDay, 9)
        }
    }

    func testEmmausUntilDay21ThenGalileeFromDay22() throws {
        for y in years {
            XCTAssertEqual(try day(y, 20).eastertideDay, 21)
            XCTAssertEqual(SeasonTexts.present(try day(y, 20)).scene, .emmaus)
            XCTAssertEqual(try day(y, 21).eastertideDay, 22)
            XCTAssertEqual(SeasonTexts.present(try day(y, 21)).scene, .galilee)
        }
    }

    func testAscensionDayIsTheFortiethDay() throws {
        for y in years {
            let eve = try day(y, 38)
            XCTAssertEqual(eve.season, .eastertide)
            XCTAssertEqual(eve.eastertideDay, 39)
            XCTAssertEqual(eve.daysToAscension, 1)
            let asc = try day(y, 39)
            XCTAssertEqual(asc.season, .ascension)
            XCTAssertTrue(asc.isAscensionDay)
            XCTAssertEqual(asc.date.isoDayOfWeek, Weekday.thursday)
            XCTAssertEqual(asc.eastertideDay, 40)
            XCTAssertEqual(asc.daysToPentecost, 10)
            XCTAssertFalse(try day(y, 40).isAscensionDay)
        }
    }

    func testPentecostAndTheDayAfterReturnNil() throws {
        for y in years {
            let eve = try day(y, 48)
            XCTAssertEqual(eve.season, .ascension)
            XCTAssertEqual(eve.daysToPentecost, 1)
            XCTAssertNil(at(y, 49), "\(y) Pentecost")
            XCTAssertNil(at(y, 50), "\(y) Pentecost Monday")
        }
    }

    func testTheWindowHasFixedLengthsPerSeason() {
        let expected: [LiturgicalSeason: Int] = [
            .lent: 39, .holyWeek: 5, .goodFriday: 1, .holySaturday: 1, .easterWeek: 8, .eastertide: 31, .ascension: 10,
        ]
        for y in years {
            let counts = (-60...60).compactMap { season(y, $0) }.reduce(into: [LiturgicalSeason: Int]()) { $0[$1, default: 0] += 1 }
            XCTAssertEqual(counts, expected, "\(y)")
        }
    }

    func testLentDayCountsWeekdaysOnlyAndSundaysRepeatSaturday() throws {
        for y in years {
            var previous = 0
            for offset in -46...(-1) {
                let dd = try day(y, offset)
                if dd.date.isoDayOfWeek == Weekday.sunday {
                    XCTAssertEqual(dd.lentDay, previous, "\(y) E\(offset)")
                } else {
                    XCTAssertEqual(dd.lentDay, previous + 1, "\(y) E\(offset)")
                }
                previous = dd.lentDay
            }
            XCTAssertEqual(previous, 40)
        }
    }

    func testNewYearAndChristmasAreOutsideTheWindow() {
        XCTAssertNil(LiturgicalCalendar.seasonOn(d(2027, 1, 1)))
        XCTAssertNil(LiturgicalCalendar.seasonOn(d(2026, 12, 25)))
        XCTAssertNil(LiturgicalCalendar.seasonOn(d(2285, 1, 31)))
    }

    func testRepresentativeDayLandsInTheForcedSeason() {
        for today in [d(2026, 12, 7), d(2027, 1, 10), d(2027, 4, 2)] {
            for s in LiturgicalSeason.allCases {
                XCTAssertEqual(LiturgicalCalendar.representative(s, today: today).season, s, "\(s) from \(today)")
            }
        }
    }

    func testRepresentativeDayIsTodayWhenTodayIsAlreadyInThatSeason() {
        let goodFriday = d(2027, 3, 26)
        XCTAssertEqual(LiturgicalCalendar.representative(.goodFriday, today: goodFriday).date, goodFriday)
    }

    func testRepresentativeDayUsesNextEasterAfterPentecost() {
        XCTAssertEqual(LiturgicalCalendar.representative(.lent, today: d(2027, 6, 1)).easter, LiturgicalCalendar.easter(2028))
        XCTAssertEqual(LiturgicalCalendar.representative(.lent, today: d(2027, 1, 5)).easter, LiturgicalCalendar.easter(2027))
    }

    func testRepresentativeDaysUsedForForcedPreviews() {
        let easter = LiturgicalCalendar.easter(2027)
        let today = d(2026, 12, 7)
        func rep(_ s: LiturgicalSeason) -> LocalDate { LiturgicalCalendar.representative(s, today: today).date }
        XCTAssertEqual(rep(.lent), easter.minusDays(35))
        XCTAssertEqual(rep(.holyWeek), easter.minusDays(7))
        XCTAssertEqual(rep(.goodFriday), easter.minusDays(2))
        XCTAssertEqual(rep(.holySaturday), easter.minusDays(1))
        XCTAssertEqual(rep(.easterWeek), easter)
        XCTAssertEqual(rep(.eastertide), easter.plusDays(25))
        XCTAssertEqual(rep(.ascension), easter.plusDays(39))
    }
}
