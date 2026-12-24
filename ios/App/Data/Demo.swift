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
        let language = Locale.current.language.languageCode?.identifier ?? "en"
        let country: LeafletCountry = switch Locale.current.region?.identifier {
        case "US": .us
        case "GB": .gb
        case "FR": .fr
        case "ES": .es
        case "NL": .nl
        default: .de
        }
        /// The made-up notes in the language of the screenshot.
        func words(_ en: String, de: String, fr: String, es: String, nl: String) -> String {
            switch language {
            case "de": return de
            case "fr": return fr
            case "es": return es
            case "nl": return nl
            default: return en
            }
        }
        store.update {
            $0.onboarded = true
            $0.country = country
            let c = Calendar.current.dateComponents([.hour, .minute], from: now)
            $0.doseHour = c.hour ?? 7
            $0.doseMinute = c.minute ?? 0
            $0.bloodTestDay = DayKey.adding(state == "cards" ? 2 : 12, to: today)
            $0.takesBiotin = state == "cards"
        }
        func ago(_ n: Int) -> String { DayKey.adding(-n, to: today) ?? today }
        store.addDose(from: ago(300), .everyDay(50))
        store.addDose(from: ago(170), .everyDay(75))
        store.addDose(from: ago(60), .weekdays([75, 75, 75, 75, 75, 88, 88]))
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
            let note = n == 2 ? words("Tired in the afternoon, early night", de: "Nachmittags müde, früh ins Bett", fr: "Fatiguée l’après-midi, couchée tôt", es: "Cansada por la tarde, a dormir pronto", nl: "’s Middags moe, vroeg naar bed") : ""
            store.save(CheckIn(day: ago(n), values: [.energy: 2 + (n * 5) % 3, .mood: 3 + n % 2, .sleep: 2 + (n * 3) % 4, .warmth: 3], note: note))
        }
        store.setStock(strength: 75, count: state == "cards" ? 6 : 38)
        store.setStock(strength: 88, count: 20)
        store.addQuestion(words("Should I take the tablet before the blood draw?", de: "Soll ich die Tablette vor der Blutabnahme nehmen?", fr: "Dois-je prendre le comprimé avant la prise de sang ?", es: "¿Tomo el comprimido antes del análisis de sangre?", nl: "Neem ik de tablet vóór het bloedprikken?"))
        store.addQuestion(words("When is the next check?", de: "Wann ist die nächste Kontrolle?", fr: "Quand a lieu le prochain contrôle ?", es: "¿Cuándo es el próximo control?", nl: "Wanneer is de volgende controle?"))
        if state == "waiting" || state == "cards" { store.take(at: now.addingTimeInterval(-12 * 60)) }
        if state == "open" { store.take(at: now.addingTimeInterval(-50 * 60)) }
    }
}
