import MorningCore
import SwiftUI

/// "Before sunrise": night blue with the first warm light. Each color has a light and a dark value.
enum Palette {
    static let page = pair(0xF6F3EE, 0x0F1320)
    static let card = pair(0xFFFFFF, 0x1A2033)
    static let text = pair(0x1B2238, 0xEEF0F7)
    static let soft = pair(0x505873, 0xB3BAD0)
    static let line = pair(0xD9D6D0, 0x39415A)
    static let action = pair(0x34488F, 0xA9B8F5)
    static let onAction = pair(0xFFFFFF, 0x141B33)
    static let dawn = pair(0xFFE3C7, 0x4A3324)
    static let onDawn = pair(0x5A3210, 0xFFD9B0)
    static let night = pair(0x222B4F, 0x232C4D)

    private static func pair(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
    }

    private static func ui(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

struct PrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(enabled ? Palette.onAction : Palette.soft)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(enabled ? Palette.action : Palette.line, in: RoundedRectangle(cornerRadius: 12))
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
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
    }
}

@MainActor
enum Fmt {
    static func time(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }

    static func day(_ key: String) -> String {
        DayKey.date(key)?.formatted(.dateTime.day().month(.abbreviated).year()) ?? key
    }

    static func number(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0...2))) }

    /// The way each country's packs print it.
    static func dose(_ v: Double, _ country: LeafletCountry) -> String {
        switch country {
        case .de: return "\(number(v)) µg"
        case .us: return "\(number(v)) mcg"
        case .gb: return String(localized: "\(number(v)) micrograms")
        }
    }

    static func minutes(_ m: Int) -> String {
        Duration.seconds(m * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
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
        }
    }

    static func country(_ c: LeafletCountry) -> String {
        switch c {
        case .de: return String(localized: "Germany")
        case .us: return String(localized: "United States")
        case .gb: return String(localized: "United Kingdom")
        }
    }
}
