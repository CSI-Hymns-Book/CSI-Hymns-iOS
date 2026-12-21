import Foundation

/// A calendar date with no time or time zone (Android `java.time.LocalDate` parity).
///
/// Day arithmetic runs on a proleptic Gregorian day count, so results never depend on the
/// device calendar, locale or time zone. Only `today(in:)` looks at a time zone, to know which
/// date it is for the user right now.
nonisolated struct LocalDate: Hashable, Comparable, Sendable, CustomStringConvertible {
    let year: Int
    let month: Int
    let day: Int

    init(_ year: Int, _ month: Int, _ day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// Days since 1970-01-01 (Howard Hinnant's days_from_civil).
    var epochDay: Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = (month + 9) % 12
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    /// The date `epochDay` days after 1970-01-01 (civil_from_days).
    init(epochDay: Int) {
        let z = epochDay + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        self.init(yoe + era * 400 + (m <= 2 ? 1 : 0), m, d)
    }

    func plusDays(_ n: Int) -> LocalDate { LocalDate(epochDay: epochDay + n) }
    func minusDays(_ n: Int) -> LocalDate { plusDays(-n) }

    /// Whole days from `self` to `other` (ChronoUnit.DAYS.between(self, other)).
    func daysUntil(_ other: LocalDate) -> Int { other.epochDay - epochDay }

    /// ISO day of week: 1 = Monday ... 7 = Sunday.
    var isoDayOfWeek: Int {
        // 1970-01-01 was a Thursday (4).
        let r = (epochDay + 3) % 7
        return (r < 0 ? r + 7 : r) + 1
    }

    var isSunday: Bool { isoDayOfWeek == 7 }

    /// ISO text like Android's LocalDate.toString(): 2027-03-28.
    var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    static func < (lhs: LocalDate, rhs: LocalDate) -> Bool { lhs.epochDay < rhs.epochDay }

    /// The user's date right now, read with the Gregorian calendar in `timeZone`.
    static func today(in timeZone: TimeZone = .current, now: Date = Date()) -> LocalDate {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: now)
        return LocalDate(parts.year ?? 1970, parts.month ?? 1, parts.day ?? 1)
    }
}
