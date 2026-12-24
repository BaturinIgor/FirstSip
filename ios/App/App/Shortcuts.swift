import AppIntents
import MorningCore

/// "When do my waits end?" for Siri, Spotlight and Shortcuts. Answers with times, never with a yes or no.
struct WaitStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "When do my waits end?"
    static let description = IntentDescription("Says when your waits for breakfast and coffee end today.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let text = Store.current?.waitSummary() ?? String(localized: "Open Morgentakt once to set it up.")
        return .result(dialog: IntentDialog(stringLiteral: text))
    }
}

/// The two things people do without opening the app. Phrases are translated in AppShortcuts.xcstrings.
struct MorgentaktShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TakeTabletIntent(), phrases: ["Log my tablet in \(.applicationName)"],
                    shortTitle: "Log my tablet", systemImageName: "checkmark.circle")
        AppShortcut(intent: WaitStatusIntent(), phrases: ["When do my waits end in \(.applicationName)"],
                    shortTitle: "When do my waits end?", systemImageName: "cup.and.saucer")
    }
}

extension Store {
    /// Today's waits in a sentence or two, with the user's own times.
    func waitSummary(now: Date = Date()) -> String {
        guard profile.onboarded else { return String(localized: "Open Morgentakt once to set it up.") }
        let m = morning(now: now)
        guard case .taken(let at) = m.tablet else { return String(localized: "Today's tablet has no entry yet.") }
        if profile.evening { return String(localized: "Logged at \(Fmt.time(at))") }
        func part(_ gate: Morning.Gate, opens: (String) -> String, over: (String) -> String) -> String? {
            switch gate {
            case .opens(let t): return opens(Fmt.time(t))
            case .open(let t): return over(Fmt.time(t))
            default: return nil
            }
        }
        let food = part(m.food, opens: { String(localized: "Breakfast from \($0).") }, over: { String(localized: "Breakfast: wait over since \($0).") })
        let coffee = part(m.coffee, opens: { String(localized: "Coffee from \($0).") }, over: { String(localized: "Coffee: wait over since \($0).") })
        return [food, coffee].compactMap { $0 }.joined(separator: " ")
    }
}
