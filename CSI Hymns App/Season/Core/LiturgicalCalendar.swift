import Foundation

/// The seasons the app themes, from Ash Wednesday to the eve of Pentecost.
nonisolated enum LiturgicalSeason: String, CaseIterable, Sendable {
    case lent = "LENT"
    case holyWeek = "HOLY_WEEK"
    case goodFriday = "GOOD_FRIDAY"
    case holySaturday = "HOLY_SATURDAY"
    case easterWeek = "EASTER_WEEK"
    case eastertide = "EASTERTIDE"
    case ascension = "ASCENSION"

    /// Android enum `name` (e.g. "GOOD_FRIDAY"); the admin config stores it lower-cased.
    var name: String { rawValue }
}

/// One day inside the season window, with the counts the home screen shows.
nonisolated struct SeasonDay: Equatable, Hashable, Sendable {
    let date: LocalDate
    let season: LiturgicalSeason
    let easter: LocalDate
    /// 1...40 from Ash Wednesday to Holy Saturday, Sundays not counted; 0 after Easter.
    let lentDay: Int
    /// 1...40 from Easter Day to Ascension Day; 0 before Easter.
    let eastertideDay: Int

    static let ashWednesdayOffset = 46
    static let laetareOffset = 21
    static let palmSundayOffset = 7
    static let ascensionOffset = 39
    static let pentecostOffset = 49

    var isLaetare: Bool { date == easter.minusDays(Self.laetareOffset) }
    var isPalmSunday: Bool { date == easter.minusDays(Self.palmSundayOffset) }
    var isEasterDay: Bool { date == easter }
    var isAscensionDay: Bool { date == easter.plusDays(Self.ascensionOffset) }
    var daysToPalmSunday: Int { date.daysUntil(easter.minusDays(Self.palmSundayOffset)) }
    var daysToAscension: Int { date.daysUntil(easter.plusDays(Self.ascensionOffset)) }
    var daysToPentecost: Int { date.daysUntil(easter.plusDays(Self.pentecostOffset)) }
}

nonisolated enum LiturgicalCalendar {
    private static let easterWeekLast = 7
    private static let representativeLentDay = 11
    private static let representativeTideDay = 25

    /// Western (Gregorian) Easter Sunday, anonymous Gregorian algorithm.
    static func easter(_ year: Int) -> LocalDate {
        let a = year % 19
        let b = year / 100
        let c = year % 100
        let d = b / 4
        let e = b % 4
        let f = (b + 8) / 25
        let g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4
        let k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31
        let day = ((h + l - 7 * m + 114) % 31) + 1
        return LocalDate(year, month, day)
    }

    /// The season for `date`, or nil outside Ash Wednesday ... Pentecost eve.
    static func seasonOn(_ date: LocalDate) -> SeasonDay? {
        let easter = easter(date.year)
        let offset = easter.daysUntil(date)
        guard let season = seasonForOffset(offset) else { return nil }
        return SeasonDay(
            date: date,
            season: season,
            easter: easter,
            lentDay: offset < 0 ? lentDayFor(date, easter: easter) : 0,
            eastertideDay: offset >= 0 ? offset + 1 : 0
        )
    }

    /// A day to show when an admin forces `season`: today if it already falls in it,
    /// otherwise a typical day of that season around the next Easter.
    static func representative(_ season: LiturgicalSeason, today: LocalDate) -> SeasonDay {
        if let current = seasonOn(today), current.season == season { return current }
        let thisEaster = easter(today.year)
        let easter = today > thisEaster.plusDays(SeasonDay.pentecostOffset) ? easter(today.year + 1) : thisEaster
        let date: LocalDate
        switch season {
        case .lent: date = easter.minusDays(SeasonDay.ashWednesdayOffset - representativeLentDay)
        case .holyWeek: date = easter.minusDays(SeasonDay.palmSundayOffset)
        case .goodFriday: date = easter.minusDays(2)
        case .holySaturday: date = easter.minusDays(1)
        case .easterWeek: date = easter
        case .eastertide: date = easter.plusDays(representativeTideDay)
        case .ascension: date = easter.plusDays(SeasonDay.ascensionOffset)
        }
        guard let day = seasonOn(date) else {
            preconditionFailure("Representative date \(date) fell outside the season window")
        }
        return day
    }

    private static func seasonForOffset(_ offset: Int) -> LiturgicalSeason? {
        if offset < -SeasonDay.ashWednesdayOffset { return nil }
        if offset < -SeasonDay.palmSundayOffset { return .lent }
        if offset < -2 { return .holyWeek }
        if offset == -2 { return .goodFriday }
        if offset == -1 { return .holySaturday }
        if offset <= easterWeekLast { return .easterWeek }
        if offset < SeasonDay.ascensionOffset { return .eastertide }
        if offset < SeasonDay.pentecostOffset { return .ascension }
        return nil
    }

    private static func lentDayFor(_ date: LocalDate, easter: LocalDate) -> Int {
        let ash = easter.minusDays(SeasonDay.ashWednesdayOffset)
        let span = ash.daysUntil(date)
        guard span >= 0 else { return 0 }
        var counted = 0
        for i in 0...span where !ash.plusDays(i).isSunday {
            counted += 1
        }
        return counted
    }
}
