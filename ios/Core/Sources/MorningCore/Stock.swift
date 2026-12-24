import Foundation

/// Tablets of one strength, counted by the user at a moment.
public struct StockPack: Equatable, Codable, Sendable {
    public var strength: Double
    public var count: Int
    public var countedAt: Date

    public init(strength: Double, count: Int, countedAt: Date) {
        self.strength = strength
        self.count = count
        self.countedAt = countedAt
    }
}

/// Plain arithmetic on what the user counted and logged. One tablet per day of the strength in the schedule.
public enum Stock {
    /// Tablets left now: the count minus tablets of that strength logged after counting.
    public static func left(_ pack: StockPack, taken: [String: Date], periods: [DosePeriod], calendar: Calendar = .current) -> Int {
        let used = taken.filter { $0.value > pack.countedAt && DoseHistory.dose(on: $0.key, in: periods, calendar: calendar) == pack.strength }.count
        return max(0, pack.count - used)
    }

    public struct RunOut: Equatable, Sendable {
        /// The first day without a tablet of `strength`.
        public let day: String
        public let strength: Double
        /// Days from today until then. 0: none left for today.
        public let daysLeft: Int
    }

    /// The first day the schedule needs a strength that has run out. Strengths the user never counted are ignored.
    public static func runsOut(packs: [StockPack], taken: [String: Date], periods: [DosePeriod], today: String,
                               horizon: Int = 400, calendar: Calendar = .current) -> RunOut? {
        var left: [Double: Int] = [:]
        for p in packs { left[p.strength] = Stock.left(p, taken: taken, periods: periods, calendar: calendar) }
        guard !left.isEmpty else { return nil }
        for n in 0..<horizon {
            guard let day = DayKey.adding(n, to: today, calendar: calendar) else { break }
            if n == 0, taken[day] != nil { continue }
            let dose = DoseHistory.dose(on: day, in: periods, calendar: calendar) ?? 0
            guard dose > 0, let have = left[dose] else { continue }
            if have == 0 { return RunOut(day: day, strength: dose, daysLeft: n) }
            left[dose] = have - 1
        }
        return nil
    }
}
