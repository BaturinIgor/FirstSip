import Foundation

/// The prescribed dose in micrograms, exactly as the user copies it. The app never works a dose out.
public enum DoseSchedule: Equatable, Codable, Sendable {
    case everyDay(Double)
    /// Seven doses, Monday first. 0 means no tablet that day.
    case weekdays([Double])
    /// Two doses in turn. `first` is taken on the day `start`.
    case alternating(first: Double, second: Double, start: String)

    /// Micrograms on a day. 0 means no tablet that day.
    public func dose(on day: String, calendar: Calendar = .current) -> Double {
        switch self {
        case .everyDay(let d): return d
        case .weekdays(let week):
            guard week.count == 7, let w = DayKey.weekday(day, calendar: calendar) else { return 0 }
            return week[(w + 5) % 7]
        case .alternating(let first, let second, let start):
            guard let n = DayKey.distance(from: start, to: day, calendar: calendar) else { return first }
            return n % 2 == 0 ? first : second
        }
    }

    /// True when the dose differs from day to day, so today's amount is worth showing big.
    public var varies: Bool {
        switch self {
        case .everyDay: return false
        case .weekdays(let w): return Set(w).count > 1
        case .alternating(let a, let b, _): return a != b
        }
    }

    public var dailyAverage: Double {
        switch self {
        case .everyDay(let d): return d
        case .weekdays(let w): return w.isEmpty ? 0 : w.reduce(0, +) / Double(w.count)
        case .alternating(let a, let b, _): return (a + b) / 2
        }
    }

    public var isValid: Bool {
        let ok: (Double) -> Bool = { $0.isFinite && $0 >= 0 && $0 <= 1000 }
        switch self {
        case .everyDay(let d): return ok(d) && d > 0
        case .weekdays(let w): return w.count == 7 && w.allSatisfy(ok) && w.contains { $0 > 0 }
        case .alternating(let a, let b, let s): return ok(a) && ok(b) && a + b > 0 && DayKey.date(s) != nil
        }
    }
}

/// A schedule and the day it began.
public struct DosePeriod: Equatable, Codable, Sendable {
    public var from: String
    public var schedule: DoseSchedule

    public init(from: String, schedule: DoseSchedule) {
        self.from = from
        self.schedule = schedule
    }
}

public enum DoseHistory {
    /// The period in force on a day: the latest one that had begun.
    public static func period(on day: String, in periods: [DosePeriod]) -> DosePeriod? {
        periods.enumerated().filter { $0.element.from <= day }
            .max { ($0.element.from, $0.offset) < ($1.element.from, $1.offset) }?.element
    }

    /// Nil before the first period.
    public static func dose(on day: String, in periods: [DosePeriod], calendar: Calendar = .current) -> Double? {
        period(on: day, in: periods)?.schedule.dose(on: day, calendar: calendar)
    }
}
