import Foundation

/// How the day felt, each on 1 (low) to 5 (high). The user's own words for their own doctor; the app draws no conclusion.
public struct CheckIn: Equatable, Codable, Sendable {
    public enum Scale: String, CaseIterable, Codable, Sendable { case energy, mood, sleep, warmth }

    public var day: String
    public var values: [Scale: Int]
    public var note: String

    public init(day: String, values: [Scale: Int] = [:], note: String = "") {
        self.day = day
        self.values = values.filter { (1...5).contains($0.value) }
        self.note = note
    }

    public var isEmpty: Bool { values.isEmpty && note.isEmpty }
}

/// The last seven full days as plain counts. No score and no link between the lines.
public struct WeekReview: Equatable, Sendable {
    public var from: String
    public var to: String
    public var taken: Int
    public var skipped: Int
    public var notLogged: Int
    /// Minutes after midnight, the middle one of the week's tablet times.
    public var usualMinute: Int?
    /// Earliest and latest tablet time that week.
    public var spreadMinutes: Int?
    public var checkIns: Int
    public var averages: [CheckIn.Scale: Double]

    public static func make(days: [String: VisitSummary.Day], periods: [DosePeriod], checkIns: [CheckIn], today: String,
                            calendar: Calendar = .current) -> WeekReview? {
        guard let to = DayKey.adding(-1, to: today, calendar: calendar), let from = DayKey.adding(-7, to: today, calendar: calendar) else { return nil }
        var r = WeekReview(from: from, to: to, taken: 0, skipped: 0, notLogged: 0, usualMinute: nil, spreadMinutes: nil, checkIns: 0, averages: [:])
        var minutes: [Int] = []
        for n in 1...7 {
            guard let key = DayKey.adding(-n, to: today, calendar: calendar) else { continue }
            if let t = days[key]?.takenAt {
                r.taken += 1
                let c = DayKey.gregorian(calendar).dateComponents([.hour, .minute], from: t)
                minutes.append((c.hour ?? 0) * 60 + (c.minute ?? 0))
            } else if days[key]?.skipped == true {
                r.skipped += 1
            } else if (DoseHistory.dose(on: key, in: periods, calendar: calendar) ?? 0) > 0 {
                r.notLogged += 1
            }
        }
        minutes.sort()
        if let lo = minutes.first, let hi = minutes.last {
            r.usualMinute = minutes[minutes.count / 2]
            r.spreadMinutes = hi - lo
        }
        let week = checkIns.filter { $0.day >= from && $0.day <= to }
        r.checkIns = week.count
        for scale in CheckIn.Scale.allCases {
            let v = week.compactMap { $0.values[scale] }
            if !v.isEmpty { r.averages[scale] = Double(v.reduce(0, +)) / Double(v.count) }
        }
        return r.taken + r.skipped + r.checkIns == 0 ? nil : r
    }
}
