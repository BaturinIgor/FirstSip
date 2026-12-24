import Foundation

/// What to remind about and when. The app turns each kind into words.
public struct ReminderPlan: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// `dose` is set only when it changes from day to day.
        case tablet(dose: Double?)
        case breakfast
        case coffee
        case minerals
        case bloodTestTomorrow(biotin: Bool)
        /// Sent early enough that the whole stop period is still ahead.
        case stopBiotin(days: Int)
    }

    public struct Item: Equatable, Sendable {
        public let id: String
        public let at: Date
        public let kind: Kind
    }

    public struct Input: Sendable {
        public var today: String
        public var hour: Int
        public var minute: Int
        public var periods: [DosePeriod]
        /// Days with the tablet logged as taken or skipped.
        public var loggedDays: Set<String>
        public var takenAtToday: Date?
        public var waits: Waits
        public var rules: LeafletRules
        public var bloodTest: String?
        public var takesBiotin: Bool
        public var remindTablet: Bool
        public var remindWaits: Bool

        public init(today: String, hour: Int, minute: Int, periods: [DosePeriod], loggedDays: Set<String>, takenAtToday: Date?,
                    waits: Waits, rules: LeafletRules, bloodTest: String?, takesBiotin: Bool, remindTablet: Bool, remindWaits: Bool) {
            self.today = today
            self.hour = hour
            self.minute = minute
            self.periods = periods
            self.loggedDays = loggedDays
            self.takenAtToday = takenAtToday
            self.waits = waits
            self.rules = rules
            self.bloodTest = bloodTest
            self.takesBiotin = takesBiotin
            self.remindTablet = remindTablet
            self.remindWaits = remindWaits
        }
    }

    /// iOS keeps at most 64 pending requests; this stays well under.
    public static let daysAhead = 21
    public static let dayHour = 10

    public let items: [Item]

    public static func make(_ i: Input, now: Date, calendar: Calendar = .current) -> ReminderPlan {
        var items: [Item] = []
        func add(_ id: String, _ at: Date?, _ kind: Kind) {
            if let at, at > now { items.append(Item(id: id, at: at, kind: kind)) }
        }
        if i.remindTablet {
            for n in 0..<daysAhead {
                guard let day = DayKey.adding(n, to: i.today, calendar: calendar), !i.loggedDays.contains(day),
                      let period = DoseHistory.period(on: day, in: i.periods) else { continue }
                let dose = period.schedule.dose(on: day, calendar: calendar)
                guard dose > 0 else { continue }
                add("tablet-\(day)", DayKey.time(day, hour: i.hour, minute: i.minute, calendar: calendar),
                    .tablet(dose: period.schedule.varies ? dose : nil))
            }
        }
        if i.remindWaits, let t = i.takenAtToday {
            func after(_ m: Int) -> Date { t.addingTimeInterval(TimeInterval(m * 60)) }
            add("breakfast", after(i.waits.food), .breakfast)
            if i.waits.coffee != i.waits.food { add("coffee", after(i.waits.coffee), .coffee) }
            if let m = i.waits.minerals { add("minerals", after(m), .minerals) }
        }
        if let test = i.bloodTest {
            func daysBefore(_ n: Int) -> Date? {
                DayKey.adding(-n, to: test, calendar: calendar).flatMap { DayKey.time($0, hour: dayHour, minute: 0, calendar: calendar) }
            }
            var tellLab = false
            if i.takesBiotin {
                switch i.rules.biotin {
                case .stopBefore(let days): add("biotin", daysBefore(days + 1), .stopBiotin(days: days))
                case .tellTheLab: tellLab = true
                }
            }
            add("test", daysBefore(1), .bloodTestTomorrow(biotin: tellLab))
        }
        return ReminderPlan(items: items.sorted { $0.at < $1.at })
    }
}
