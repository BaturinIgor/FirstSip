import Foundation

/// A note on the Today screen that appears only when something is going on. Never a daily filler.
public enum Card: Equatable, Sendable {
    /// Nothing logged for a few days. No backfill is asked for.
    case welcomeBack
    /// The clocks change on `day`.
    case clockChange(day: String, forward: Bool)
    case bloodTest(inDays: Int, takesBiotin: Bool)
    /// A planned blood test has passed and no result from that day or later is entered.
    case enterResults(testDay: String)
    /// Where the country's text names an interval for the TSH check after a dose change.
    case recheckWindow(changedOn: String, weeks: ClosedRange<Int>)
    case stockLow(daysLeft: Int, strength: Double)

    public struct Input: Sendable {
        public var today: String
        /// Days with the tablet logged as taken or skipped.
        public var loggedDays: Set<String>
        public var doseToday: Double
        public var periods: [DosePeriod]
        public var rules: LeafletRules
        public var bloodTest: String?
        public var takesBiotin: Bool
        public var latestLabDay: String?
        public var runOut: Stock.RunOut?
        public var stockLeadDays: Int

        public init(today: String, loggedDays: Set<String>, doseToday: Double, periods: [DosePeriod], rules: LeafletRules,
                    bloodTest: String?, takesBiotin: Bool, latestLabDay: String?, runOut: Stock.RunOut?, stockLeadDays: Int = 10) {
            self.today = today
            self.loggedDays = loggedDays
            self.doseToday = doseToday
            self.periods = periods
            self.rules = rules
            self.bloodTest = bloodTest
            self.takesBiotin = takesBiotin
            self.latestLabDay = latestLabDay
            self.runOut = runOut
            self.stockLeadDays = stockLeadDays
        }
    }

    /// Most pressing first.
    public static func make(_ i: Input, calendar: Calendar = .current) -> [Card] {
        var cards: [Card] = []
        func days(to day: String) -> Int? { DayKey.distance(from: i.today, to: day, calendar: calendar) }

        if let test = i.bloodTest, let n = days(to: test) {
            if (0...3).contains(n) {
                cards.append(.bloodTest(inDays: n, takesBiotin: i.takesBiotin))
            } else if (-14 ..< 0).contains(n), (i.latestLabDay ?? "") < test {
                cards.append(.enterResults(testDay: test))
            }
        }
        if let out = i.runOut, out.daysLeft <= i.stockLeadDays {
            cards.append(.stockLow(daysLeft: out.daysLeft, strength: out.strength))
        }
        // A change, not the first prescription.
        let sorted = i.periods.sorted { $0.from < $1.from }
        if let weeks = i.rules.recheckWeeks, sorted.count > 1, let last = sorted.last, let since = days(to: last.from).map({ -$0 }),
           (weeks.lowerBound * 7 ... weeks.upperBound * 7).contains(since), (i.latestLabDay ?? "") <= last.from, i.bloodTest == nil {
            cards.append(.recheckWindow(changedOn: last.from, weeks: weeks))
        }
        if let change = clockChange(today: i.today, calendar: calendar) { cards.append(change) }
        if i.doseToday > 0, let last = i.loggedDays.filter({ $0 < i.today }).max(), let gap = days(to: last), gap <= -3,
           !i.loggedDays.contains(i.today) {
            cards.append(.welcomeBack)
        }
        return cards
    }

    /// A clock change from yesterday to two days ahead.
    static func clockChange(today: String, calendar: Calendar) -> Card? {
        guard let start = DayKey.adding(-1, to: today, calendar: calendar).flatMap({ DayKey.date($0, calendar: calendar) }),
              let end = DayKey.adding(3, to: today, calendar: calendar).flatMap({ DayKey.date($0, calendar: calendar) }),
              let change = calendar.timeZone.nextDaylightSavingTimeTransition(after: start), change < end else { return nil }
        let before = calendar.timeZone.secondsFromGMT(for: change.addingTimeInterval(-60))
        let after = calendar.timeZone.secondsFromGMT(for: change.addingTimeInterval(60))
        return .clockChange(day: DayKey.of(change, calendar: calendar), forward: after > before)
    }
}
