import Foundation

/// Shared, calendar-aware scheduling rules for snoozed messages.
public enum SnoozeSchedule {
    public static func todayAt(
        hour: Int,
        from now: Date = Date(),
        calendar: Calendar = .current
    ) -> Date {
        let candidate = calendar.date(
            bySettingHour: hour,
            minute: 0,
            second: 0,
            of: now
        ) ?? now
        return candidate > now ? candidate : dayAt(hour: 9, offset: 1, from: now, calendar: calendar)
    }

    public static func dayAt(
        hour: Int,
        offset: Int,
        from now: Date = Date(),
        calendar: Calendar = .current
    ) -> Date {
        let day = calendar.date(byAdding: .day, value: offset, to: now) ?? now
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
    }

    public static func nextSaturdayAtNine(
        from now: Date = Date(),
        calendar: Calendar = .current
    ) -> Date {
        nextWeekdayAtNine(7, from: now, calendar: calendar)
    }

    public static func nextMondayAtNine(
        from now: Date = Date(),
        calendar: Calendar = .current
    ) -> Date {
        nextWeekdayAtNine(2, from: now, calendar: calendar)
    }

    private static func nextWeekdayAtNine(
        _ weekday: Int,
        from now: Date,
        calendar: Calendar
    ) -> Date {
        let currentWeekday = calendar.component(.weekday, from: now)
        let difference = (weekday - currentWeekday + 7) % 7
        let offset = difference == 0 ? 7 : difference
        return dayAt(hour: 9, offset: offset, from: now, calendar: calendar)
    }
}
