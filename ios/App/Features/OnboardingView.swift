import MorningCore
import SwiftUI

/// One page: whose text, which dose, what time. No account, no paywall.
struct OnboardingView: View {
    @Environment(Store.self) private var store
    @State private var country = Self.guess
    @State private var schedule: DoseSchedule?
    @State private var time = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var remind = false

    /// Austria and Switzerland start from the German text; anywhere else the user sees the choice first anyway.
    static var guess: LeafletCountry {
        switch Locale.current.region?.identifier {
        case "GB", "IE": return .gb
        case "US": return .us
        case "DE", "AT", "CH": return .de
        default: return Locale.current.language.languageCode?.identifier == "de" ? .de : .us
        }
    }

    /// Fixed when the screen opens, so the example lane stands still.
    @State private var opened = Date()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        LightFill(fraction: 0.7).fill(Palette.light).frame(width: 44, height: 14).background(Palette.card).clipShape(Capsule())
                        Text(verbatim: "Morgentakt").overline()
                    }
                    .accessibilityHidden(true)
                    Text("Tablet first. Then you see when breakfast and coffee come.").headline().accessibilityAddTraits(.isHeader)
                    Text("For people who take a thyroid tablet every morning.").font(.body).foregroundStyle(Palette.soft)
                    // The idea in one picture, before any question: a lane filling with light.
                    Lane(title: Text("Breakfast and coffee"), symbol: "cup.and.saucer", gate: .opens(at: opened.addingTimeInterval(18 * 60)),
                         tablet: .taken(at: opened.addingTimeInterval(-12 * 60)), wait: 30, now: opened)
                        .accessibilityHidden(true)
                        .padding(.top, 8)
                }
                section(Text("In which country do you get your tablets?")) {
                    Picker(selection: $country) {
                        ForEach(LeafletCountry.allCases, id: \.self) { Text(verbatim: Fmt.country($0)).tag($0) }
                    } label: { Text("Country") }
                        .pickerStyle(.menu).labelsHidden().frame(minHeight: 44)
                    Text("The waiting times differ from country to country.").font(.footnote).foregroundStyle(Palette.soft)
                }
                section(Text("Your dose, as on the prescription")) {
                    DoseEditor(country: country, start: DayKey.of(Date())) { schedule = $0 }
                }
                section(Text("Usual time")) {
                    DatePicker(selection: $time, displayedComponents: .hourAndMinute) { Text("Tablet at") }.frame(minHeight: 44)
                    Toggle(isOn: $remind) { Text("Remind me at this time") }.frame(minHeight: 44)
                }
                Text("Morgentakt reminds and records. It is not medical advice, does not suggest doses and does not assess lab values.")
                    .font(.footnote).foregroundStyle(Palette.soft)
                Button(action: finish) { Text("Start") }
                    .buttonStyle(PrimaryButton()).disabled(schedule == nil)
                    .accessibilityIdentifier("start")
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.page)
        .foregroundStyle(Palette.text)
    }

    private func section<C: View>(_ title: Text, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            title.font(.headline)
            content()
        }
        .panel()
    }

    private func finish() {
        guard let schedule else { return }
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        store.addDose(from: DayKey.of(Date()), schedule)
        store.update {
            $0.country = country
            $0.doseHour = c.hour ?? 7
            $0.doseMinute = c.minute ?? 0
            $0.onboarded = true
        }
        guard remind, store.live else { return }
        // The switch above is the user turning a reminder on, so this is the moment to ask.
        Task {
            if await ReminderScheduler.askPermission(store) { store.update { $0.remindTablet = true } }
        }
    }
}
