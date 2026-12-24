import MorningCore
import SwiftUI

struct OnboardingView: View {
    @Environment(Store.self) private var store
    @State private var country = Self.guess
    @State private var schedule: DoseSchedule?
    @State private var time = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: Date()) ?? Date()

    /// Austria and Switzerland start from the German leaflet; anywhere else the user sees the choice first anyway.
    static var guess: LeafletCountry {
        switch Locale.current.region?.identifier {
        case "GB", "IE": return .gb
        case "US": return .us
        case "DE", "AT", "CH": return .de
        default: return Locale.current.language.languageCode?.identifier == "de" ? .de : .us
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Tablet first, coffee next").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Text("See when breakfast, coffee, calcium and iron are fine after your levothyroxine tablet.")
                        .font(.title3).foregroundStyle(Palette.soft)
                }
                section(Text("Whose leaflet do you follow?")) {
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
                }
                Text("This app reminds and records. It is not medical advice and never changes your dose.")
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
    }
}
