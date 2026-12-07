import XCTest
@testable import CSI_Hymns_App

/// Port of Android EasterDatesTest.
final class EasterDatesTests: XCTestCase {

    private let known: [Int: (Int, Int)] = [
        1818: (3, 22), 1943: (4, 25), 1954: (4, 18), 1961: (4, 2),
        2000: (4, 23), 2001: (4, 15), 2002: (3, 31), 2003: (4, 20), 2004: (4, 11),
        2005: (3, 27), 2006: (4, 16), 2007: (4, 8), 2008: (3, 23), 2009: (4, 12),
        2010: (4, 4), 2011: (4, 24), 2012: (4, 8), 2013: (3, 31), 2014: (4, 20),
        2015: (4, 5), 2016: (3, 27), 2017: (4, 16), 2018: (4, 1), 2019: (4, 21),
        2020: (4, 12), 2021: (4, 4), 2022: (4, 17), 2023: (4, 9), 2024: (3, 31),
        2025: (4, 20), 2026: (4, 5), 2027: (3, 28), 2028: (4, 16), 2029: (4, 1),
        2030: (4, 21), 2031: (4, 13), 2032: (3, 28), 2033: (4, 17), 2034: (4, 9),
        2035: (3, 25), 2036: (4, 13), 2037: (4, 5), 2038: (4, 25), 2039: (4, 10),
        2040: (4, 1), 2049: (4, 18), 2050: (4, 10), 2100: (3, 28), 2285: (3, 22),
    ]

    func testMatchesPublishedWesternEasterDatesForManyYears() {
        for (year, md) in known {
            XCTAssertEqual(LiturgicalCalendar.easter(year), d(year, md.0, md.1), "Easter \(year)")
        }
    }

    func testEdgeYearsLandOnTheRightDay() {
        XCTAssertEqual(LiturgicalCalendar.easter(2000), d(2000, 4, 23)) // century leap year
        XCTAssertEqual(LiturgicalCalendar.easter(2008), d(2008, 3, 23)) // earliest in a lifetime
        XCTAssertEqual(LiturgicalCalendar.easter(2011), d(2011, 4, 24)) // very late
        XCTAssertEqual(LiturgicalCalendar.easter(2038), d(2038, 4, 25)) // latest possible date
        XCTAssertEqual(LiturgicalCalendar.easter(2285), d(2285, 3, 22)) // earliest possible date
    }

    func testEasterIsAlwaysASundayBetweenMarch22AndApril25() {
        for year in 1583...4099 {
            let easter = LiturgicalCalendar.easter(year)
            XCTAssertEqual(easter.isoDayOfWeek, Weekday.sunday, "weekday in \(year)")
            let md = easter.month * 100 + easter.day
            XCTAssertTrue(md >= 322 && md <= 425, "range in \(year)")
        }
    }

    func testAgreesWithTheGaussAlgorithmForEveryGregorianYear() {
        for year in 1583...4099 {
            XCTAssertEqual(LiturgicalCalendar.easter(year), gaussEaster(year), "Easter \(year)")
        }
    }

    /// Gauss's Easter algorithm with the two Gregorian exceptions; an independent cross-check.
    private func gaussEaster(_ year: Int) -> LocalDate {
        let a = year % 19, b = year % 4, c = year % 7
        let k = year / 100
        let p = (13 + 8 * k) / 25
        let q = k / 4
        let m = (15 - p + k - q) % 30
        let n = (4 + k - q) % 7
        let dd = (19 * a + m) % 30
        let e = (2 * b + 4 * c + 6 * dd + n) % 7
        if dd == 29 && e == 6 { return d(year, 4, 19) }
        if dd == 28 && e == 6 && (11 * m + 11) % 30 < 19 { return d(year, 4, 18) }
        return d(year, 3, 22).plusDays(dd + e)
    }
}
