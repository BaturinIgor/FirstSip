import MorningCore
import SwiftUI

/// The official text in plain words, per country. Each line belongs to a source in `LeafletRules`.
@MainActor
enum Leaflet {
    enum Topic: CaseIterable, Identifiable {
        case breakfast, coffee, calcium, iron, antacids, resin
        var id: Self { self }
    }

    static let checked = "2026-12-24"

    /// Calcium, iron and antacids share one text, so the sheet shows them once.
    static let rows: [Topic] = [.breakfast, .coffee, .calcium, .resin]

    static func title(_ t: Topic) -> String {
        switch t {
        case .breakfast: return String(localized: "Breakfast")
        case .coffee: return String(localized: "Coffee")
        case .calcium: return String(localized: "Calcium, iron, antacids")
        case .iron: return String(localized: "Iron")
        case .antacids: return String(localized: "Antacids")
        case .resin: return String(localized: "Colestyramine, colestipol")
        }
    }

    static func symbol(_ t: Topic) -> String {
        switch t {
        case .breakfast: return "fork.knife"
        case .coffee: return "cup.and.saucer"
        case .calcium, .iron: return "circle.hexagongrid"
        case .antacids, .resin: return "cross.case"
        }
    }

    static func text(_ t: Topic, _ country: LeafletCountry) -> String {
        switch (country, t) {
        case (.de, .breakfast): return String(localized: "Take it in the morning on an empty stomach, at least half an hour before breakfast.")
        case (.de, .coffee): return String(localized: "Leave half an hour to an hour between the tablet and coffee.")
        case (.de, .calcium), (.de, .iron), (.de, .antacids):
            return String(localized: "Take it at least 2 hours before calcium, iron or antacids with aluminium.")
        case (.de, .resin): return String(localized: "Colestyramine and colestipol: 4 to 5 hours after the tablet.")
        case (.us, .breakfast): return String(localized: "Take it on an empty stomach, half an hour to an hour before breakfast, with a full glass of water.")
        case (.us, .coffee): return String(localized: "The parts we read do not mention coffee, so the app treats it like breakfast.")
        case (.us, .calcium), (.us, .iron), (.us, .antacids):
            return String(localized: "Keep it at least 4 hours apart from calcium, iron and antacids, before or after.")
        case (.us, .resin): return String(localized: "Bile acid sequestrants such as colestyramine: at least 4 hours apart.")
        case (.gb, .breakfast), (.gb, .coffee): return String(localized: "Take it on an empty stomach, 30 to 60 minutes before food, tea or coffee.")
        case (.gb, .calcium), (.gb, .iron), (.gb, .antacids):
            return String(localized: "Keep calcium, iron and antacids several hours apart. No exact number is given.")
        case (.gb, .resin): return String(localized: "The texts we read give no number for colestyramine. Ask your pharmacist.")
        case (.ca, .breakfast): return String(localized: "Take it on an empty stomach, 30 minutes to one hour before breakfast.")
        case (.ca, .coffee), (.au, .coffee): return String(localized: "The parts we read do not mention coffee, so the app treats it like breakfast.")
        case (.ca, .calcium), (.ca, .iron), (.ca, .antacids), (.ca, .resin):
            return String(localized: "Take it at least 4 hours before or after medicines that can affect how it is absorbed. The text lists calcium, iron, antacids and cholestyramine among them.")
        case (.fr, .breakfast): return String(localized: "Take it preferably in the morning on an empty stomach, half an hour before breakfast.")
        case (.es, .breakfast): return String(localized: "Take it in the morning on an empty stomach, at least half an hour before breakfast.")
        case (.nl, .breakfast): return String(localized: "Take it once a day, half an hour before breakfast.")
        case (.fr, .coffee), (.es, .coffee), (.nl, .coffee): return String(localized: "The parts we read do not mention coffee, so the app treats it like breakfast.")
        case (.fr, .calcium), (.fr, .iron), (.fr, .antacids), (.fr, .resin):
            return String(localized: "Keep it apart from iron, calcium, antacids and resins, by more than 2 hours if possible.")
        case (.es, .calcium), (.es, .iron), (.es, .antacids), (.nl, .calcium), (.nl, .iron), (.nl, .antacids):
            return String(localized: "Take it at least 2 hours before calcium, iron or antacids with aluminium.")
        case (.es, .resin), (.nl, .resin): return String(localized: "Take it 4 to 5 hours before colestyramine or colestipol.")
        case (.au, .breakfast): return String(localized: "Take it first thing in the morning on an empty stomach, at least 30 and preferably 60 minutes before food.")
        case (.au, .calcium), (.au, .iron), (.au, .antacids), (.au, .resin):
            return String(localized: "Calcium, iron, antacids and cholestyramine are listed as medicines that can interfere. The consumer text gives no number of hours. Ask your pharmacist.")
        }
    }

    /// The lines shown under "What the sources say": one per distinct text.
    static func summary(_ country: LeafletCountry) -> [String] {
        var seen: [String] = []
        for t in Topic.allCases {
            let s = text(t, country)
            if !seen.contains(s) { seen.append(s) }
        }
        return seen
    }

    /// The user's wait for a topic in minutes. Nil: no number.
    static func wait(_ t: Topic, waits: Waits) -> Int? {
        switch t {
        case .breakfast: return waits.food
        case .coffee: return waits.coffee
        case .calcium, .iron, .antacids: return waits.minerals
        // No own setting for these, so no number of the app's: the quote stands alone.
        case .resin: return nil
        }
    }

    static func missed(_ rules: LeafletRules) -> String {
        switch rules.missed {
        case .continueAsUsual:
            switch rules.country {
            case .es: return String(localized: "Forgot it? The Spanish leaflet says not to take a double dose and to take the normal dose the next day.")
            case .nl: return String(localized: "Forgot it? The Dutch leaflet says not to take a double dose and to take the next one at the next breakfast.")
            case .de: return String(localized: "Forgot it? The German patient information says not to make up for the missed tablet and to carry on at the usual time.")
            default: return nobody
            }
        case .takeWhenRemembered:
            switch rules.country {
            case .ca: return String(localized: "Forgot it? The Canadian patient information says to take it as soon as you remember and never a double amount.")
            case .au: return String(localized: "Forgot it? The Australian leaflet says to skip it if the next tablet is almost due, otherwise to take it when you remember, and never a double amount.")
            case .gb: return String(localized: "Forgot it? The NHS says to take it when you remember, unless your next one is nearly due. Never take 2 at once.")
            default: return nobody
            }
        case .notStated:
            switch rules.country {
            case .fr: return String(localized: "Forgot it? The French leaflet only says to contact your doctor when several doses were missed. Ask your pharmacist about a single one.")
            case .us: return String(localized: "Forgot it? The US text we read says nothing about this. Ask your pharmacist or doctor.")
            default: return nobody
            }
        }
    }

    /// A country whose text was not read for this: no rule is borrowed from another one.
    private static var nobody: String { String(localized: "Forgot it? Ask your pharmacist or doctor.") }

    static func biotin(_ rules: LeafletRules) -> String {
        // The same words for every country: what to do about it is for the practice to say.
        String(localized: "Biotin can distort the result. Tell the lab or practice that you take it.")
    }
}

/// "Abstände": what the text says about a food or medicine, with the user's own time. Never a yes or no.
struct SpacingSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Leaflet.rows) { topic in row(topic) }
                } footer: {
                    Text("This is what the official text says, with your own times. It is not advice for your case. Other medicines and foods can matter too: ask your pharmacist.")
                }
            }
            .navigationTitle("Gaps")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func row(_ topic: Leaflet.Topic) -> some View {
        let p = store.profile
        let taken = store.days[DayKey.of(Date())]?.takenAt
        let wait = Leaflet.wait(topic, waits: p.waits)
        // A clock time only for breakfast and coffee. For other medicines the app quotes and shows the user's own wait.
        let clock = topic == .breakfast || topic == .coffee
        return VStack(alignment: .leading, spacing: 6) {
            Label { Text(verbatim: Leaflet.title(topic)).font(.headline) } icon: { Image(systemName: Leaflet.symbol(topic)) }
            Text(verbatim: Leaflet.text(topic, p.country)).font(.subheadline)
            if p.evening {
                Text("You take the tablet in the evening as your doctor said. The texts give no times for that.").font(.footnote).foregroundStyle(Palette.soft)
            } else if clock, let wait, let taken {
                let until = Fmt.time(taken.addingTimeInterval(Double(wait) * 60))
                Text("With today's tablet at \(Fmt.time(taken)): from \(until).")
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
            } else if let wait {
                Text("Your wait: \(Fmt.minutes(wait)) after the tablet.").font(.subheadline.weight(.semibold))
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
