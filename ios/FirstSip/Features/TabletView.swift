import MorningCore
import SwiftUI

/// The prescription, the waits and where they come from, reminders and the next blood test.
struct TabletView: View {
    @Environment(Store.self) private var store
    @State private var newDose = false
    @State private var denied = false

    var body: some View {
        let p = store.profile
        NavigationStack {
            Form {
                Section {
                    ForEach(Array(store.periods.sorted { $0.from > $1.from }.enumerated()), id: \.offset) { _, period in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: Fmt.schedule(period.schedule, p.country))
                            Text("From \(Fmt.day(period.from))").font(.subheadline).foregroundStyle(Palette.soft)
                        }
                    }
                    Button { newDose = true } label: { Text("Enter a new prescription") }
                } header: { Text("Dose") }

                Section {
                    DatePicker(selection: doseTime, displayedComponents: .hourAndMinute) { Text("Usual time") }
                    Toggle(isOn: reminder(\.remindTablet)) { Text("Remind me of the tablet") }
                    Toggle(isOn: reminder(\.remindWaits)) { Text("Tell me when a wait is over") }
                } header: { Text("Reminders") } footer: {
                    if denied { Text("Notifications are off for this app. You can turn them on in the iPhone's Settings.") }
                }

                Section {
                    Picker(selection: bind(\.country)) {
                        ForEach(LeafletCountry.allCases, id: \.self) { Text(verbatim: Fmt.country($0)).tag($0) }
                    } label: { Text("Leaflet") }
                    wait(Text("Breakfast"), p.waits.food, [15, 20, 30, 45, 60, 90]) { v in store.update { $0.foodWait = v } }
                    wait(Text("Coffee"), p.waits.coffee, [15, 20, 30, 45, 60, 90]) { v in store.update { $0.coffeeWait = v } }
                    wait(Text("Calcium and iron"), p.waits.minerals, [60, 120, 180, 240, 300, 360]) { v in store.update { $0.mineralsWait = v } }
                    if p.foodWait != nil || p.coffeeWait != nil || p.mineralsWait != nil {
                        Button { store.update { $0.foodWait = nil; $0.coffeeWait = nil; $0.mineralsWait = nil } } label: { Text("Back to the leaflet") }
                    }
                } header: { Text("Waits after the tablet") } footer: {
                    if p.waits.isShorter(than: p.rules) { Text("One of your waits is shorter than the leaflet says. Keep it only if your doctor or pharmacist told you so.") }
                }

                Section {
                    ForEach(leafletLines, id: \.self) { Text(verbatim: $0) }
                    ForEach(p.rules.sources, id: \.self) { url in
                        Link(destination: url) { Text(verbatim: url.host() ?? url.absoluteString) }
                    }
                } header: { Text("What the leaflet says") } footer: { Text("Checked on \(Fmt.day("2026-12-24")). Your own leaflet can differ.") }

                Section {
                    Toggle(isOn: hasTest) { Text("Blood test planned") }
                    if p.bloodTestDay != nil {
                        DatePicker(selection: testDate, displayedComponents: .date) { Text("Date") }
                    }
                    Toggle(isOn: bind(\.takesBiotin)) { Text("I take biotin") }
                } header: { Text("Next blood test") } footer: {
                    switch p.rules.biotin {
                    case .stopBefore: Text("Biotin can distort the result. The US label says to stop it at least 2 days before.")
                    case .tellTheLab: Text("Biotin can distort the result. Tell the lab or practice that you take it.")
                    }
                }
            }
            .navigationTitle(Text("My tablet"))
            .sheet(isPresented: $newDose) { NewDoseSheet() }
        }
    }

    private var leafletLines: [String] {
        switch store.profile.country {
        case .de: return [
            String(localized: "Take it in the morning on an empty stomach, at least half an hour before breakfast."),
            String(localized: "Leave half an hour to an hour between the tablet and coffee."),
            String(localized: "Take it at least 2 hours before calcium, iron or antacids with aluminium."),
        ]
        case .us: return [
            String(localized: "Take it on an empty stomach, half an hour to an hour before breakfast, with a full glass of water."),
            String(localized: "Keep it at least 4 hours apart from calcium, iron and antacids, before or after."),
            String(localized: "The parts we read do not mention coffee, so the app treats it like breakfast."),
        ]
        case .gb: return [
            String(localized: "Take it on an empty stomach, 30 to 60 minutes before food, tea or coffee."),
            String(localized: "Keep calcium, iron and antacids several hours apart. No exact number is given."),
        ]
        }
    }

    // MARK: Bindings

    private func bind<V>(_ path: ReferenceWritableKeyPath<Profile, V>) -> Binding<V> {
        Binding { store.profile[keyPath: path] } set: { v in store.update { $0[keyPath: path] = v } }
    }

    /// Permission is asked here, at the moment the user wants a reminder, and nowhere else.
    private func reminder(_ path: ReferenceWritableKeyPath<Profile, Bool>) -> Binding<Bool> {
        Binding { store.profile[keyPath: path] } set: { on in
            store.update { $0[keyPath: path] = on }
            guard on, store.live else { return }
            Task { denied = await !ReminderScheduler.askPermission(store) }
        }
    }

    private var doseTime: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: store.profile.doseHour, minute: store.profile.doseMinute, second: 0, of: Date()) ?? Date()
        } set: { d in
            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
            store.update { $0.doseHour = c.hour ?? 7; $0.doseMinute = c.minute ?? 0 }
        }
    }

    private var hasTest: Binding<Bool> {
        Binding { store.profile.bloodTestDay != nil } set: { on in
            store.update { $0.bloodTestDay = on ? DayKey.adding(14, to: DayKey.of(Date())) : nil }
        }
    }

    private var testDate: Binding<Date> {
        Binding { store.profile.bloodTestDay.flatMap { DayKey.date($0) } ?? Date() } set: { d in
            store.update { $0.bloodTestDay = DayKey.of(d) }
        }
    }

    private func wait(_ label: Text, _ value: Int?, _ options: [Int], _ set: @escaping (Int) -> Void) -> some View {
        let all = Array(Set(options + [value].compactMap { $0 })).sorted()
        return Picker(selection: Binding<Int?> { value } set: { if let v = $0 { set(v) } }) {
            if value == nil { Text("Not set").tag(Int?.none) }
            ForEach(all, id: \.self) { Text(verbatim: Fmt.minutes($0)).tag(Int?.some($0)) }
        } label: { label }
    }
}

private struct NewDoseSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var schedule: DoseSchedule?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Enter only what your doctor prescribed. Earlier doses stay in your history.").foregroundStyle(Palette.soft)
                    DatePicker(selection: $date, displayedComponents: .date) { Text("From") }.frame(minHeight: 44)
                    DoseEditor(country: store.profile.country, start: DayKey.of(date)) { schedule = $0 }
                }
                .padding(16)
            }
            .navigationTitle(Text("New prescription"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Text("Cancel") } }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        if let schedule { store.addDose(from: DayKey.of(date), schedule) }
                        dismiss()
                    } label: { Text("Save") }.disabled(schedule == nil)
                }
            }
        }
    }
}
