import XCTest
@testable import MailyUI

final class SnoozeScheduleTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        value.firstWeekday = 1
        return value
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(
            year: year,
            month: month,
            day: day,
            hour: hour
        ))!
    }

    func testTodayAtReturnsRequestedTimeWhenItIsStillAhead() {
        let now = date(2026, 12, 7, 10)

        let result = SnoozeSchedule.todayAt(hour: 17, from: now, calendar: calendar)

        XCTAssertEqual(result, date(2026, 12, 7, 17))
    }

    func testTodayAtMovesToTomorrowMorningWhenRequestedTimeHasPassed() {
        let now = date(2026, 12, 7, 18)

        let result = SnoozeSchedule.todayAt(hour: 17, from: now, calendar: calendar)

        XCTAssertEqual(result, date(2026, 12, 8, 9))
    }

    func testDayAtUsesCalendarDaysRatherThanFixedTwentyFourHourIntervals() {
        let now = date(2026, 12, 7, 22)

        let result = SnoozeSchedule.dayAt(hour: 9, offset: 1, from: now, calendar: calendar)

        XCTAssertEqual(result, date(2026, 12, 8, 9))
    }

    func testNextSaturdayAndMondayAreStrictlyInTheFuture() {
        let monday = date(2026, 12, 7, 10)

        XCTAssertEqual(
            SnoozeSchedule.nextSaturdayAtNine(from: monday, calendar: calendar),
            date(2026, 12, 12, 9)
        )
        XCTAssertEqual(
            SnoozeSchedule.nextMondayAtNine(from: monday, calendar: calendar),
            date(2026, 12, 14, 9)
        )
    }

    func testNextMondayFromSundayIsTheFollowingDay() {
        let sunday = date(2026, 12, 6, 10)

        XCTAssertEqual(
            SnoozeSchedule.nextMondayAtNine(from: sunday, calendar: calendar),
            date(2026, 12, 7, 9)
        )
    }
}
