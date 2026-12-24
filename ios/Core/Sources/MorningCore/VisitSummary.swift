import Foundation

public enum LabKind: String, CaseIterable, Codable, Sendable {
    case tsh, ft4, ft3, tpo, ferritin, vitaminD, b12

    /// Units labs print. The app never converts between them.
    public var units: [String] {
        switch self {
        case .tsh: return ["mU/l", "µU/ml", "mIU/L"]
        case .ft4: return ["ng/l", "pmol/l", "ng/dL", "pg/ml"]
        case .ft3: return ["ng/l", "pmol/l", "pg/mL"]
        case .tpo: return ["U/ml", "IU/mL", "kU/l"]
        case .ferritin: return ["µg/l", "ng/ml"]
        case .vitaminD: return ["ng/ml", "nmol/l", "µg/l"]
        case .b12: return ["pg/ml", "pmol/l", "ng/l"]
        }
    }

    public func defaultUnit(_ country: LeafletCountry) -> String {
        // Canada and Australia report in the same SI units as the UK.
        // France and the Netherlands too; Spain mostly uses the conventional units.
        let country: LeafletCountry = [.ca, .au, .fr, .nl].contains(country) ? .gb : (country == .es ? .us : country)
        switch (self, country) {
        case (.tsh, .de): return "mU/l"
        case (.tsh, _): return "mIU/L"
        case (.ft4, .us): return "ng/dL"
        case (.ft3, .us): return "pg/mL"
        case (.ft4, .de), (.ft3, .de): return "ng/l"
        case (.ft4, .gb), (.ft3, .gb): return "pmol/l"
        case (.tpo, .de): return "U/ml"
        case (.tpo, _): return "IU/mL"
        case (.ferritin, .de): return "µg/l"
        case (.ferritin, _): return "ng/ml"
        case (.vitaminD, .gb): return "nmol/l"
        case (.vitaminD, _): return "ng/ml"
        case (.b12, .gb): return "pmol/l"
        case (.b12, _): return "pg/ml"
        }
    }
}

/// One result with the lab's own unit and range. The app shows them as printed and does not judge them.
public struct LabValue: Equatable, Codable, Sendable {
    public var day: String
    public var kind: LabKind
    public var value: Double
    public var unit: String
    public var low: Double?
    public var high: Double?

    public init(day: String, kind: LabKind, value: Double, unit: String, low: Double? = nil, high: Double? = nil) {
        self.day = day
        self.kind = kind
        self.value = value
        self.unit = unit
        self.low = low
        self.high = high
    }
}

/// Facts for the doctor's visit, with no advice and no scores.
public struct VisitSummary: Equatable, Sendable {
    public var from: String
    public var to: String
    public var taken: Int
    public var skipped: Int
    public var notLogged: Int
    /// Days when calcium or iron was closer to the tablet than the wait.
    public var closeMinerals: Int
    /// The period in force at the start, then every change inside the window.
    public var doses: [DosePeriod]
    /// Newest first.
    public var labs: [LabValue]

    public struct Day: Sendable {
        public var takenAt: Date?
        public var skipped: Bool
        public var mineralsAt: Date?

        public init(takenAt: Date?, skipped: Bool, mineralsAt: Date?) {
            self.takenAt = takenAt
            self.skipped = skipped
            self.mineralsAt = mineralsAt
        }
    }

    public static func make(days: [String: Day], periods: [DosePeriod], labs: [LabValue], waits: Waits, rules: LeafletRules,
                            today: String, length: Int = 90, calendar: Calendar = .current) -> VisitSummary {
        let windowStart = DayKey.adding(-(length - 1), to: today, calendar: calendar) ?? today
        // Days before the user started logging are not gaps.
        let firstLogged = days.filter { $0.value.takenAt != nil || $0.value.skipped }.keys.min() ?? today
        let from = max(windowStart, firstLogged)
        var s = VisitSummary(from: from, to: today, taken: 0, skipped: 0, notLogged: 0, closeMinerals: 0, doses: [], labs: [])
        var key = from
        while key <= today {
            let d = days[key]
            if let t = d?.takenAt {
                s.taken += 1
                if let m = d?.mineralsAt, case .tooClose = MineralSpacing.check(tablet: t, minerals: m, waits: waits, rules: rules) {
                    s.closeMinerals += 1
                }
            } else if d?.skipped == true {
                s.skipped += 1
            } else if key != today, (DoseHistory.dose(on: key, in: periods, calendar: calendar) ?? 0) > 0 {
                s.notLogged += 1
            }
            guard let next = DayKey.adding(1, to: key, calendar: calendar) else { break }
            key = next
        }
        let sorted = periods.sorted { $0.from < $1.from }
        s.doses = (DoseHistory.period(on: windowStart, in: periods).map { [$0] } ?? [])
            + sorted.filter { $0.from > windowStart && $0.from <= today }
        s.labs = labs.filter { $0.day <= today }.sorted { $0.day > $1.day }
        return s
    }
}
