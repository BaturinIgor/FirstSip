import Foundation

/// Days are stored as local calendar dates in `yyyy-MM-dd` form, so a log belongs to the day the user lived it.
/// The keys are always Gregorian, whatever calendar the phone uses, so they sort and compare as text.
public enum DayKey {
    static func gregorian(_ calendar: Calendar) -> Calendar {
        var g = Calendar(identifier: .gregorian)
        g.timeZone = calendar.timeZone
        return g
    }

    public static func of(_ date: Date, calendar: Calendar = .current) -> String {
        let c = gregorian(calendar).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Local midnight of a key, or nil when the key is malformed.
    public static func date(_ key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, key.count == 10 else { return nil }
        let g = gregorian(calendar)
        guard let d = g.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              of(d, calendar: calendar) == key else { return nil }
        return d
    }

    public static func adding(_ days: Int, to key: String, calendar: Calendar = .current) -> String? {
        guard let d = date(key, calendar: calendar),
              let moved = gregorian(calendar).date(byAdding: .day, value: days, to: d) else { return nil }
        return of(moved, calendar: calendar)
    }

    /// Whole days from `a` to `b`. Negative when `b` is earlier.
    public static func distance(from a: String, to b: String, calendar: Calendar = .current) -> Int? {
        guard let x = date(a, calendar: calendar), let y = date(b, calendar: calendar) else { return nil }
        return gregorian(calendar).dateComponents([.day], from: x, to: y).day
    }

    /// 1 = Sunday … 7 = Saturday.
    public static func weekday(_ key: String, calendar: Calendar = .current) -> Int? {
        date(key, calendar: calendar).map { gregorian(calendar).component(.weekday, from: $0) }
    }

    /// The moment `hour:minute` on the day of `key`.
    public static func time(_ key: String, hour: Int, minute: Int, calendar: Calendar = .current) -> Date? {
        guard let d = date(key, calendar: calendar) else { return nil }
        return gregorian(calendar).date(bySettingHour: hour, minute: minute, second: 0, of: d)
    }
}
