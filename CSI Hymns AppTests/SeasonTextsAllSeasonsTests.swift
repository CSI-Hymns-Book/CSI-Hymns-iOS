import XCTest
@testable import CSI_Hymns_App

/// Port of Android SeasonTextsAllSeasonsTest: every season's words, pictures and panel look
/// (Easter 2027 = 28 March), plus the hero-state helpers.
@MainActor
final class SeasonTextsAllSeasonsTests: XCTestCase {

    private func on(_ m: Int, _ day: Int) throws -> SeasonDay {
        try XCTUnwrap(LiturgicalCalendar.seasonOn(d(2027, m, day)))
    }

    private func p(_ scene: SeasonSceneKind, _ emblem: SeasonEmblem, _ chip: String, _ small: String, _ title: String,
                   _ sub: String, _ order: String, _ panel: SeasonPanelLook, _ badge: String, _ band: Float,
                   introKey: String? = nil) -> SeasonPresentation {
        SeasonPresentation(scene: scene, emblem: emblem, chip: chip, small: small, title: title, sub: sub, order: order,
                           panel: panel, badge: badge, bandCenterY: band, introKey: introKey)
    }

    private var holySaturday: SeasonPresentation {
        p(.tomb, .lily, "Holy Saturday", "Holy Week · Holy Saturday", "The stone is sealed",
          "Matthew 27:66 · Easter dawns tomorrow", "Easter vigil", .dark, "Holy Saturday", 200)
    }

    func testAshWednesday() throws {
        XCTAssertEqual(SeasonTexts.present(try on(2, 10)),
                       p(.road, .lamp, "Day 1 of 40", "Lent · day 1 of 40", "The wilderness",
                         "Forty days and forty nights · Matthew 4:2", "Lenten service", .dusk, "Day 1", 196))
    }

    func testLaetareSunday() throws {
        XCTAssertEqual(SeasonTexts.present(try on(3, 7)),
                       p(.road, .lamp, "Laetare Sunday", "Lent · Laetare Sunday", "Rejoice",
                         "Rejoice ye with Jerusalem · Isaiah 66:10", "Lenten service", .dusk, "Day 22", 196))
    }

    func testPalmSunday() throws {
        XCTAssertEqual(SeasonTexts.present(try on(3, 21)),
                       p(.road, .palm, "Palm Sunday", "Holy Week · Palm Sunday", "Hosanna",
                         "Blessed is he that cometh · Matthew 21:9", "Holy Week", .dusk, "Palm Sunday", 196))
    }

    func testPlainHolyWeekDay() throws {
        XCTAssertEqual(SeasonTexts.present(try on(3, 22)),
                       p(.road, .lamp, "Holy Week", "Holy Week · day 35 of 40", "Toward Jerusalem",
                         "He stedfastly set his face to go · Luke 9:51", "Holy Week", .dusk, "Holy Week", 196))
    }

    func testMaundyThursday() throws {
        XCTAssertEqual(SeasonTexts.present(try on(3, 25)),
                       p(.road, .lamp, "Maundy Thursday", "Holy Week · Maundy Thursday", "In remembrance",
                         "This do in remembrance of me · Luke 22:19", "Holy Week", .dusk, "Maundy Thursday", 196))
    }

    func testGoodFriday() throws {
        XCTAssertEqual(SeasonTexts.present(try on(3, 26)),
                       p(.friday, .cross, "Good Friday", "Holy Week · Good Friday", "It is finished",
                         "John 19:30 · the sixth to the ninth hour", "Three hours", .dark, "Good Friday", 128))
    }

    func testHolySaturdayHasNoIntro() throws {
        XCTAssertEqual(SeasonTexts.present(try on(3, 27)), holySaturday)
        XCTAssertEqual(SeasonTexts.present(try on(3, 27), introDone: false), holySaturday)
    }

    func testEasterDayBeforeAndAfterTheIntro() throws {
        let day = try on(3, 28)
        var before = holySaturday
        before.introKey = "easter_2027-03-28"
        XCTAssertEqual(SeasonTexts.present(day, introDone: false), before)
        XCTAssertEqual(SeasonTexts.present(day),
                       p(.tomb, .lily, "He is risen", "Easter Sunday", "He is risen",
                         "Matthew 28:6 · Christ is risen indeed", "Easter service", .light, "He is risen", 200,
                         introKey: "easter_2027-03-28"))
    }

    func testEasterWeekDaysTwoToEight() throws {
        XCTAssertEqual(SeasonTexts.present(try on(3, 29)),
                       p(.garden, .lily, "Day 2 of 40", "Easter week · day 2 of 40", "He is risen",
                         "Matthew 28:6 · Ascension in 38 days", "Easter service", .light, "He is risen", 200))
        XCTAssertEqual(SeasonTexts.present(try on(4, 4)).small, "Easter week · day 8 of 40")
        XCTAssertNil(SeasonTexts.present(try on(4, 4)).introKey)
    }

    func testEastertideEmmausAndGalilee() throws {
        XCTAssertEqual(SeasonTexts.present(try on(4, 5)),
                       p(.emmaus, .fish, "Day 9 of 40", "Eastertide · day 9 of 40", "The road to Emmaus",
                         "Luke 24:32 · Ascension in 31 days", "Sunday", .dusk, "Day 9", 236))
        XCTAssertEqual(SeasonTexts.present(try on(4, 18)),
                       p(.galilee, .fish, "Day 22 of 40", "Eastertide · day 22 of 40", "Breakfast by the sea",
                         "John 21:12 · Ascension in 18 days", "Sunday", .sea, "Day 22", 236))
    }

    func testSingularAndPluralDayCounts() throws {
        XCTAssertEqual(SeasonTexts.present(try on(5, 5)).sub, "John 21:12 · Ascension in 1 day")
        XCTAssertEqual(SeasonTexts.present(try on(5, 4)).sub, "John 21:12 · Ascension in 2 days")
        XCTAssertEqual(SeasonTexts.present(try on(5, 15)).sub, "Acts 1:11 · Pentecost in 1 day")
        XCTAssertEqual(SeasonTexts.present(try on(5, 14)).sub, "Acts 1:11 · Pentecost in 2 days")
        XCTAssertEqual(SeasonTexts.present(try on(4, 4)).sub, "Matthew 28:6 · Ascension in 32 days")
    }

    func testAscensionDayIntroAndTheDaysAfter() throws {
        let day = try on(5, 6)
        let before = SeasonTexts.present(day, introDone: false)
        XCTAssertEqual(before, p(.ascension, .cloud, "Ascension", "Ascension Day · the fortieth day", "He was taken up",
                                 "Acts 1:9 · Pentecost in 10 days", "Ascension", .sky, "Ascension", 120,
                                 introKey: "ascension_2027-05-06"))
        var after = before
        after.title = "He ascended"
        after.sub = "Acts 1:11 · Pentecost in 10 days"
        XCTAssertEqual(SeasonTexts.present(day), after)
        let later = SeasonTexts.present(try on(5, 7), introDone: false)
        XCTAssertEqual(later.small, "Ascensiontide")
        XCTAssertEqual(later.title, "He ascended")
        XCTAssertNil(later.introKey)
    }

    func testIntroKeysOnlyOnEasterDayAndAscensionDay() throws {
        var date = d(2027, 2, 10)
        var keyed: [String] = []
        while date < d(2027, 5, 16) {
            if let key = SeasonTexts.present(try XCTUnwrap(LiturgicalCalendar.seasonOn(date))).introKey { keyed.append(key) }
            date = date.plusDays(1)
        }
        XCTAssertEqual(keyed, ["easter_2027-03-28", "ascension_2027-05-06"])
    }

    func testListTitlesAndSeasonNames() {
        let titles = Dictionary(uniqueKeysWithValues: LiturgicalSeason.allCases.map { ($0, SeasonTexts.listTitle($0)) })
        XCTAssertEqual(titles, [
            .lent: "Lenten hymns", .holyWeek: "Passion hymns", .goodFriday: "Passion hymns", .holySaturday: "Easter hymns",
            .easterWeek: "Easter hymns", .eastertide: "Eastertide hymns", .ascension: "Ascension hymns",
        ])
        let today = d(2026, 12, 7)
        let names = LiturgicalSeason.allCases.map { SeasonTexts.seasonName(LiturgicalCalendar.representative($0, today: today)) }
        XCTAssertEqual(names, ["Lent", "Holy Week", "Good Friday", "Holy Saturday", "Easter", "Eastertide", "Ascension"])
    }

    /// Ascensiontide after Ascension Day starts the hero in the 'after' state; the intro day does not.
    func testShowsAfterStateOnlyAfterAscensionDay() throws {
        XCTAssertFalse(SeasonTexts.present(try on(5, 6), introDone: false).showsAfterState)
        for day in 7...15 { XCTAssertTrue(SeasonTexts.present(try on(5, day)).showsAfterState, "May \(day)") }
        XCTAssertFalse(SeasonTexts.present(try on(3, 29)).showsAfterState)
        XCTAssertFalse(SeasonTexts.present(try on(3, 27)).showsAfterState)
    }

    func testDarkSkiesForTheStatusBar() {
        XCTAssertTrue(SeasonSceneKind.road.hasDarkSky(introFlipped: false))
        XCTAssertTrue(SeasonSceneKind.friday.hasDarkSky(introFlipped: true))
        XCTAssertTrue(SeasonSceneKind.emmaus.hasDarkSky(introFlipped: false))
        XCTAssertTrue(SeasonSceneKind.tomb.hasDarkSky(introFlipped: false))
        XCTAssertFalse(SeasonSceneKind.tomb.hasDarkSky(introFlipped: true))
        XCTAssertFalse(SeasonSceneKind.garden.hasDarkSky(introFlipped: false))
        XCTAssertFalse(SeasonSceneKind.galilee.hasDarkSky(introFlipped: false))
        XCTAssertFalse(SeasonSceneKind.ascension.hasDarkSky(introFlipped: false))
    }
}
