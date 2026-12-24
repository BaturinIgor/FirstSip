import Foundation
import SwiftUI
import MorningCore

/// Made-up data for screenshots. Launch with `-demo <state>`; it lives in memory and the real store is not opened.
enum Demo {
    static var state: String? { UserDefaults.standard.string(forKey: "demo") }

    /// Screenshots ask for dark with `-appearance dark`.
    static var dark: Bool { state != nil && UserDefaults.standard.string(forKey: "appearance") == "dark" }

    @MainActor
    static func fill(_ store: Store, state: String, now: Date = Date()) {
        guard state != "onboarding" else { return }
        let today = DayKey.of(now)
        let german = Locale.current.language.languageCode?.identifier == "de"
        store.update {
            $0.onboarded = true
            $0.country = Locale.current.region?.identifier == "US" ? .us : .de
            let c = Calendar.current.dateComponents([.hour, .minute], from: now)
            $0.doseHour = c.hour ?? 7
            $0.doseMinute = c.minute ?? 0
            $0.bloodTestDay = DayKey.adding(state == "cards" ? 2 : 12, to: today)
            $0.takesBiotin = state == "cards"
        }
        func ago(_ n: Int) -> String { DayKey.adding(-n, to: today) ?? today }
        store.addDose(from: ago(300), .everyDay(50), maker: "Henning")
        store.addDose(from: ago(170), .everyDay(75), maker: "Henning")
        store.addDose(from: ago(60), .weekdays([75, 75, 75, 75, 75, 88, 88]), maker: "Henning")
        let unit = LabKind.tsh.defaultUnit(store.profile.country)
        for (n, v) in [(300, 6.8), (240, 4.9), (170, 4.4), (110, 2.9), (60, 2.7), (8, 1.9)] {
            store.addLab(LabValue(day: ago(n), kind: .tsh, value: v, unit: unit, low: 0.4, high: 4.0))
        }
        store.addLab(LabValue(day: ago(8), kind: .ferritin, value: 41, unit: LabKind.ferritin.defaultUnit(store.profile.country), low: 15, high: 150))
        for n in 1...40 where n != 11 {
            guard let t = DayKey.time(ago(n), hour: 7, minute: (n * 7) % 25) else { continue }
            store.take(at: t)
        }
        store.skip(day: ago(19))
        for n in 1...30 where n % 3 != 0 {
            let note = n == 2 ? (german ? "Nachmittags müde, früh ins Bett" : "Tired in the afternoon, early night") : ""
            store.save(CheckIn(day: ago(n), values: [.energy: 2 + (n * 5) % 3, .mood: 3 + n % 2, .sleep: 2 + (n * 3) % 4, .warmth: 3], note: note))
        }
        store.setStock(strength: 75, count: state == "cards" ? 6 : 38)
        store.setStock(strength: 88, count: 20)
        store.addQuestion(german ? "Soll ich die Tablette vor der Blutabnahme nehmen?" : "Should I take the tablet before the blood draw?")
        store.addQuestion(german ? "Wann ist die nächste Kontrolle?" : "When is the next check?")
        if state == "waiting" || state == "cards" { store.take(at: now.addingTimeInterval(-12 * 60)) }
        if state == "open" { store.take(at: now.addingTimeInterval(-50 * 60)) }
    }
}
