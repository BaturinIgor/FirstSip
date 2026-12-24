import Foundation

/// "What can I have now?" worked out from today's log. Pure, so it can be tested with any clock.
public struct Morning: Equatable, Sendable {
    public enum Tablet: Equatable, Sendable {
        case noneToday
        case due(at: Date, overdue: Bool)
        case taken(at: Date)
        case skipped
    }

    public enum Gate: Equatable, Sendable {
        /// Nothing to wait for: no tablet today, or it was skipped.
        case free
        /// The wait starts when the tablet is taken.
        case afterTablet
        case opens(at: Date)
        case open(since: Date)
        /// The leaflet gives no number and the user has not entered one.
        case askPharmacist
    }

    public var tablet: Tablet
    public var food: Gate
    public var coffee: Gate
    public var minerals: Gate

    public static let overdueAfter: TimeInterval = 2 * 3600

    public struct Input: Sendable {
        public var day: String
        public var dose: Double
        public var hour: Int
        public var minute: Int
        public var takenAt: Date?
        public var skipped: Bool
        public var waits: Waits

        public init(day: String, dose: Double, hour: Int, minute: Int, takenAt: Date?, skipped: Bool, waits: Waits) {
            self.day = day
            self.dose = dose
            self.hour = hour
            self.minute = minute
            self.takenAt = takenAt
            self.skipped = skipped
            self.waits = waits
        }
    }

    public static func make(_ i: Input, now: Date, calendar: Calendar = .current) -> Morning {
        if let t = i.takenAt {
            func gate(_ minutes: Int) -> Gate {
                let at = t.addingTimeInterval(TimeInterval(max(0, minutes) * 60))
                return now < at ? .opens(at: at) : .open(since: at)
            }
            return Morning(tablet: .taken(at: t), food: gate(i.waits.food), coffee: gate(i.waits.coffee),
                           minerals: i.waits.minerals.map(gate) ?? .askPharmacist)
        }
        if i.skipped { return Morning(tablet: .skipped, food: .free, coffee: .free, minerals: .free) }
        if i.dose <= 0 { return Morning(tablet: .noneToday, food: .free, coffee: .free, minerals: .free) }
        let due = DayKey.time(i.day, hour: i.hour, minute: i.minute, calendar: calendar) ?? now
        return Morning(tablet: .due(at: due, overdue: now.timeIntervalSince(due) > overdueAfter),
                       food: .afterTablet, coffee: .afterTablet,
                       minerals: i.waits.minerals == nil ? .askPharmacist : .afterTablet)
    }

    /// The next moment something changes on screen.
    public func nextChange(after now: Date) -> Date? {
        var times: [Date] = []
        for g in [food, coffee, minerals] { if case .opens(let at) = g { times.append(at) } }
        if case .due(let at, false) = tablet { times.append(at.addingTimeInterval(Self.overdueAfter + 1)) }
        return times.filter { $0 > now }.min()
    }
}

/// How calcium or iron logged today sits against the tablet.
public enum MineralSpacing: Equatable, Sendable {
    case fine
    /// Closer than the wait. `minutes` is the actual gap.
    case tooClose(minutes: Int, wait: Int)
    /// No number to compare with.
    case unknown

    public static func check(tablet: Date, minerals: Date, waits: Waits, rules: LeafletRules) -> MineralSpacing {
        let gap = Int((minerals.timeIntervalSince(tablet) / 60).rounded(.down))
        if gap >= 0 {
            guard let w = waits.minerals else { return .unknown }
            return gap >= w ? .fine : .tooClose(minutes: gap, wait: w)
        }
        guard let w = rules.mineralsBeforeMinutes else { return .unknown }
        let before = Int((tablet.timeIntervalSince(minerals) / 60).rounded(.down))
        return before >= w ? .fine : .tooClose(minutes: before, wait: w)
    }
}
