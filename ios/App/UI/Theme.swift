import MorningCore
import SwiftUI

struct PrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(enabled ? Palette.onAction : Palette.soft)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(enabled ? Palette.action : Palette.outline.opacity(0.3), in: RoundedRectangle(cornerRadius: 14))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct QuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Palette.action)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

extension View {
    func panel() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 14))
    }

    /// The wide, calm headline face used once per screen.
    func headline() -> some View {
        font(.title.weight(.semibold)).fontWidth(.expanded).foregroundStyle(Palette.text)
    }

    /// Small capitals over a group.
    func overline() -> some View {
        font(.footnote.weight(.semibold)).foregroundStyle(Palette.soft).textCase(.uppercase)
    }

    /// Screens without a navigation bar: keeps scrolled content from showing behind the clock and battery.
    func statusBarCover() -> some View {
        overlay(alignment: .top) { Palette.page.ignoresSafeArea(edges: .top).frame(height: 0) }
    }

    func page() -> some View {
        // The same 16 pt margins as the card screens, so Plan and the sheets line up with Today.
        scrollContentBackground(.hidden).background(Palette.page).contentMargins(.horizontal, 16, for: .scrollContent)
    }
}

/// A quiet note with an icon. Used for the event cards and hints.
struct Note<Content: View>: View {
    let symbol: String
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(Palette.onNote).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) { content }
                .font(.subheadline).foregroundStyle(Palette.text)
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Palette.note, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

@MainActor
enum Fmt {
    static func time(_ d: Date) -> String { Clock.time(d) }

    static func day(_ key: String) -> String {
        DayKey.date(key)?.formatted(.dateTime.day().month(.abbreviated).year()) ?? key
    }

    static func shortDay(_ key: String) -> String {
        DayKey.date(key)?.formatted(.dateTime.day().month(.abbreviated)) ?? key
    }

    static func number(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0...2))) }

    /// Reads "62,5" and "62.5".
    static func parse(_ text: String) -> Double? {
        let t = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let v = Double(t), v.isFinite else { return nil }
        return v
    }

    static func unit(_ country: LeafletCountry) -> String {
        switch country {
        case .de, .fr, .es, .nl: return "µg"
        default: return "mcg"
        }
    }

    /// The way each country's packs print it.
    static func dose(_ v: Double, _ country: LeafletCountry) -> String {
        switch country {
        case .de, .fr, .es, .nl: return "\(number(v)) µg"
        case .us, .ca: return "\(number(v)) mcg"
        case .gb, .au: return String(localized: "\(number(v)) micrograms")
        }
    }

    static func minutes(_ m: Int) -> String {
        // "1 Std., 48 Min." reads oddly: no comma between the parts.
        Duration.seconds(m * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)).replacingOccurrences(of: ",", with: "")
    }

    /// Monday first, matching `DoseSchedule.weekdays`.
    static var weekdayNames: [String] {
        let s = Calendar.current.shortStandaloneWeekdaySymbols
        return (0..<7).map { s[($0 + 1) % 7] }
    }

    static func schedule(_ s: DoseSchedule, _ country: LeafletCountry) -> String {
        switch s {
        case .everyDay(let d): return String(localized: "\(dose(d, country)) every day")
        case .alternating(let a, let b, _): return String(localized: "\(dose(a, country)) and \(dose(b, country)) in turn")
        case .weekdays(let week):
            // Days in a row with the same dose are written once: "Mon–Fri 75 µg, Sat–Sun 88 µg".
            var parts: [String] = []
            var i = 0
            while i < week.count {
                var j = i
                while j + 1 < week.count, week[j + 1] == week[i] { j += 1 }
                let names = i == j ? weekdayNames[i] : "\(weekdayNames[i])–\(weekdayNames[j])"
                parts.append(week[i] > 0 ? "\(names) \(dose(week[i], country))" : String(localized: "\(names) no tablet"))
                i = j + 1
            }
            return parts.joined(separator: ", ")
        }
    }

    static func lab(_ k: LabKind) -> String {
        switch k {
        case .tsh: return "TSH"
        case .ft4: return String(localized: "Free T4")
        case .ft3: return String(localized: "Free T3")
        case .tpo: return String(localized: "TPO antibodies")
        case .ferritin: return String(localized: "Ferritin")
        case .vitaminD: return String(localized: "Vitamin D")
        case .b12: return String(localized: "Vitamin B12")
        }
    }

    static func scale(_ s: CheckIn.Scale) -> String {
        switch s {
        case .energy: return String(localized: "Energy")
        case .mood: return String(localized: "Mood")
        case .sleep: return String(localized: "Sleep")
        case .warmth: return String(localized: "Feeling warm")
        }
    }

    /// What 1 and 5 mean, per scale: "much mood" means nothing.
    static func scaleEnds(_ s: CheckIn.Scale) -> String {
        switch s {
        case .energy: return String(localized: "1 = worn out, 5 = full of energy")
        case .mood: return String(localized: "1 = low, 5 = very good")
        case .sleep: return String(localized: "1 = poor, 5 = very good")
        case .warmth: return String(localized: "1 = very cold, 5 = very warm")
        }
    }

    static func country(_ c: LeafletCountry) -> String {
        switch c {
        case .de: return String(localized: "Germany")
        case .us: return String(localized: "United States")
        case .gb: return String(localized: "United Kingdom")
        case .ca: return String(localized: "Canada")
        case .au: return String(localized: "Australia")
        case .fr: return String(localized: "France")
        case .es: return String(localized: "Spain")
        case .nl: return String(localized: "Netherlands")
        }
    }
}

/// Addresses the app links to.
enum Links {
    static let privacy = URL(string: "https://baturinigor.github.io/FirstSip/privacy.html")!
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let support = URL(string: "https://baturinigor.github.io/FirstSip/support.html")!
}
