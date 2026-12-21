import XCTest
@testable import CSI_Hymns_App

/// Port of Android SeasonTextsTest.
final class SeasonTextsTests: XCTestCase {

    private func on(_ y: Int, _ m: Int, _ day: Int) throws -> SeasonDay {
        try XCTUnwrap(LiturgicalCalendar.seasonOn(d(y, m, day)))
    }

    func testLentShowsTheDayCountAndTheWilderness() throws {
        let p = SeasonTexts.present(try on(2027, 2, 23))
        XCTAssertEqual(p.scene, .road)
        XCTAssertEqual(p.chip, "Day 12 of 40")
        XCTAssertEqual(p.title, "The wilderness")
    }

    func testLaetareSundayRejoices() throws {
        let p = SeasonTexts.present(try on(2027, 3, 7))
        XCTAssertEqual(p.chip, "Laetare Sunday")
        XCTAssertEqual(p.title, "Rejoice")
    }

    func testPalmSundayAndMaundyThursdayHaveTheirOwnWords() throws {
        XCTAssertEqual(SeasonTexts.present(try on(2027, 3, 21)).title, "Hosanna")
        XCTAssertEqual(SeasonTexts.present(try on(2027, 3, 25)).chip, "Maundy Thursday")
    }

    func testEasterDayShowsTheSealedTombUntilTheIntroFlips() throws {
        let day = try on(2027, 3, 28)
        let before = SeasonTexts.present(day, introDone: false)
        let after = SeasonTexts.present(day, introDone: true)
        XCTAssertEqual(before.title, "The stone is sealed")
        XCTAssertEqual(after.title, "He is risen")
        XCTAssertEqual(after.panel, .light)
        XCTAssertNotNil(after.introKey)
        XCTAssertEqual(after.introKey, before.introKey)
    }

    func testEastertideMovesFromEmmausToGalileeAfterDay21() throws {
        XCTAssertEqual(SeasonTexts.present(try on(2027, 4, 17)).scene, .emmaus)
        let galilee = SeasonTexts.present(try on(2027, 4, 22))
        XCTAssertEqual(galilee.scene, .galilee)
        XCTAssertEqual(galilee.sub, "John 21:12 · Ascension in 14 days")
    }

    func testAscensionIntroOnlyOnAscensionDay() throws {
        XCTAssertNotNil(SeasonTexts.present(try on(2027, 5, 6)).introKey)
        XCTAssertEqual(SeasonTexts.present(try on(2027, 5, 6), introDone: false).title, "He was taken up")
        let later = SeasonTexts.present(try on(2027, 5, 10), introDone: false)
        XCTAssertNil(later.introKey)
        XCTAssertEqual(later.title, "He ascended")
        XCTAssertEqual(later.sub, "Acts 1:11 · Pentecost in 6 days")
    }
}
