import XCTest
@testable import CSI_Hymns_App

/// ISO weekdays (LocalDate.isoDayOfWeek): Monday = 1 ... Sunday = 7.
enum Weekday {
    static let wednesday = 3
    static let thursday = 4
    static let sunday = 7
}

func d(_ y: Int, _ m: Int, _ day: Int) -> LocalDate { LocalDate(y, m, day) }
