import Foundation
import MorningCore

/// Made-up data for screenshots. Launch with `-demo <state>`; it lives in memory and the real store is not opened.
enum Demo {
    static var state: String? { UserDefaults.standard.string(forKey: "demo") }

    @MainActor
    static func fill(_ store: Store, state: String, now: Date = Date()) {
        guard state != "onboarding" else { return }
        let today = DayKey.of(now)
        store.update {
            $0.onboarded = true
            $0.country = Locale.current.region?.identifier == "US" ? .us : .de
            let c = Calendar.current.dateComponents([.hour, .minute], from: now)
            $0.doseHour = c.hour ?? 7
            $0.doseMinute = c.minute ?? 0
            $0.bloodTestDay = DayKey.adding(12, to: today)
        }
        func ago(_ n: Int) -> String { DayKey.adding(-n, to: today) ?? today }
        store.addDose(from: ago(300), .everyDay(50))
        store.addDose(from: ago(170), .everyDay(75))
        store.addDose(from: ago(60), .weekdays([75, 75, 75, 75, 75, 88, 88]))
        let unit = LabKind.tsh.defaultUnit(store.profile.country)
        for (n, v) in [(300, 6.8), (240, 4.9), (170, 4.4), (110, 2.9), (60, 2.7), (8, 1.9)] {
            store.addLab(LabValue(day: ago(n), kind: .tsh, value: v, unit: unit, low: 0.4, high: 4.0))
        }
        for n in 1...40 where n != 11 {
            guard let t = DayKey.time(ago(n), hour: 7, minute: (n * 7) % 25) else { continue }
            store.take(at: t)
        }
        store.skip(day: ago(19))
        if state == "waiting" { store.take(at: now.addingTimeInterval(-12 * 60)) }
        if state == "open" { store.take(at: now.addingTimeInterval(-50 * 60)) }
    }
}
