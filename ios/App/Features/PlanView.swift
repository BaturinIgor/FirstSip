import MorningCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Everything the user set up: prescription, time, waits, reminders, stock, blood test, backup.
struct PlanView: View {
    @Environment(Store.self) private var store
    @State private var plus = PlusStore.shared
    @State private var sheet: Sheet?
    @State private var share: HistoryView.ShareFile?
    @State private var importing = false
    @State private var pending: BackupFile?
    @State private var message: Message?

    enum Sheet: String, Identifiable {
        case dose, paywall
        var id: String { rawValue }
    }

    enum Message: String, Identifiable {
        case denied, notABackup, newer, failed, restored
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Plan").headline().accessibilityAddTraits(.isHeader)
                        .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 0, trailing: 0))
                }
                prescription
                timing
                waits
                reminders
                stock
                bloodTest
                backup
                about
            }
            .page()
            .headerProminence(.increased)
            .statusBarCover()
            .navigationTitle("Plan")
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $sheet) { which in
                switch which {
                case .dose: NewDoseSheet()
                case .paywall: PaywallView()
                }
            }
            .sheet(item: $share) { ShareSheet(url: $0.url) }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in read(result) }
            .confirmationDialog("Replace what is in the app with this backup?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                                titleVisibility: .visible) {
                Button("Replace", role: .destructive) { restore() }
                Button("Cancel", role: .cancel) { pending = nil }
            } message: {
                Text("A copy of the current data is kept on this iPhone first.")
            }
            .alert(item: $message) { m in Alert(title: text(m)) }
        }
    }

    private func text(_ m: Message) -> Text {
        switch m {
        case .denied: return Text("Notifications are off for this app. You can turn them on in the iPhone's Settings.")
        case .notABackup: return Text("This file is not a Morgentakt backup.")
        case .newer: return Text("This backup comes from a newer version of the app. Update the app first.")
        case .failed: return Text("That did not work. Nothing was changed.")
        case .restored: return Text("The backup is restored.")
        }
    }

    // MARK: Prescription

    private var prescription: some View {
        let p = store.profile
        let today = DayKey.of(Date())
        return Section {
            if let current = DoseHistory.period(on: today, in: store.periods) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: Fmt.schedule(current.schedule, p.country)).font(.body.weight(.semibold))
                    Text("Since \(Fmt.day(current.from))").font(.footnote).foregroundStyle(Palette.soft)
                    if let maker = store.doses.last(where: { $0.from == current.from })?.maker, !maker.isEmpty {
                        Text("Product: \(maker)").font(.footnote).foregroundStyle(Palette.soft)
                    }
                }
            }
            Button("New prescription") { sheet = .dose }.accessibilityIdentifier("newDose")
            if store.doses.count > 1 {
                NavigationLink { DoseHistoryScreen() } label: { Text("Earlier prescriptions") }
            }
        } header: {
            Text("Prescription")
        } footer: {
            Text("Enter only what your doctor prescribed. The app never works out or suggests a dose.")
        }
    }

    // MARK: Time

    private var timing: some View {
        let p = store.profile
        let time = Binding<Date>(
            get: { Calendar.current.date(bySettingHour: p.doseHour, minute: p.doseMinute, second: 0, of: Date()) ?? Date() },
            set: { new in
                let c = Calendar.current.dateComponents([.hour, .minute], from: new)
                store.update { $0.doseHour = c.hour ?? 7; $0.doseMinute = c.minute ?? 0 }
            })
        return Section {
            DatePicker(selection: time, displayedComponents: .hourAndMinute) { Text("Usual time") }
            Toggle(isOn: Binding(get: { p.evening }, set: { on in store.update { $0.evening = on } })) {
                Text("My doctor told me to take it in the evening")
            }
        } footer: {
            if p.evening {
                Text("The official texts describe taking it in the morning and give no times for the evening. The app shows the tablet only, without waits.")
            }
        }
    }

    // MARK: Waits

    private var waits: some View {
        let p = store.profile
        return Section {
            Picker(selection: Binding(get: { p.country }, set: { c in
                // Own waits belong to the old text: start again from the new one.
                store.update { $0.country = c; $0.foodWait = nil; $0.coffeeWait = nil; $0.mineralsWait = nil }
            })) {
                ForEach(LeafletCountry.allCases, id: \.self) { Text(verbatim: Fmt.country($0)).tag($0) }
            } label: { Text("Official text of") }
            ForEach(Leaflet.summary(p.country), id: \.self) { Text(verbatim: $0).font(.subheadline) }
            if !p.evening {
                wait(Text("Breakfast"), p.waits.food, 0...240) { v in store.update { $0.foodWait = v } }
                wait(Text("Coffee"), p.waits.coffee, 0...240) { v in store.update { $0.coffeeWait = v } }
                wait(Text("Calcium and iron"), p.waits.minerals ?? 0, 0...480, unset: p.waits.minerals == nil) { v in store.update { $0.mineralsWait = v } }
                if p.foodWait != nil || p.coffeeWait != nil || p.mineralsWait != nil {
                    Button("Back to the official text") { store.update { $0.foodWait = nil; $0.coffeeWait = nil; $0.mineralsWait = nil } }
                }
            }
            NavigationLink { SourcesScreen() } label: { Text("Sources") }
        } header: {
            Text("Waits after the tablet")
        } footer: {
            if p.waits.isShorter(than: p.rules) {
                Text("One of your waits is shorter than the number in the source. What your doctor or pharmacist told you comes first.")
            } else {
                Text("Change a wait if your doctor or pharmacist told you a different one.")
            }
        }
    }

    private func wait(_ label: Text, _ value: Int, _ range: ClosedRange<Int>, unset: Bool = false, set: @escaping (Int) -> Void) -> some View {
        Stepper(value: Binding(get: { value }, set: { set($0) }), in: range, step: 15) {
            HStack {
                label
                Spacer()
                if unset { Text("Not set").foregroundStyle(Palette.soft) } else { Text(verbatim: Fmt.minutes(value)).monospacedDigit().foregroundStyle(Palette.soft) }
            }
        }
    }

    // MARK: Reminders

    private func reminder(_ label: Text, _ get: @escaping (Profile) -> Bool, _ set: @escaping (Profile, Bool) -> Void) -> some View {
        Toggle(isOn: Binding(get: { get(store.profile) }, set: { on in
            guard on else { store.update { set($0, false) }; return }
            // Permission is asked here, when a reminder is turned on, and nowhere else.
            Task {
                if await ReminderScheduler.askPermission(store) { store.update { set($0, true) } } else { message = .denied }
            }
        })) { label }
    }

    private var reminders: some View {
        let p = store.profile
        return Section {
            reminder(Text("At the usual time"), { $0.remindTablet }, { $0.remindTablet = $1 })
            if p.remindTablet {
                Picker(selection: Binding(get: { p.secondReminder ?? 0 }, set: { v in store.update { $0.secondReminder = v == 0 ? nil : v } })) {
                    Text("Off").tag(0)
                    ForEach([30, 60, 120], id: \.self) { Text(verbatim: Fmt.minutes($0)).tag($0) }
                } label: { Text("Second note if nothing is logged") }
            }
            if !p.evening {
                reminder(Text("When a wait is over"), { $0.remindWaits }, { $0.remindWaits = $1 })
            }
            reminder(Text("A week before the tablets run out"), { $0.remindStock }, { $0.remindStock = $1 })
            if p.remindTablet || p.remindWaits || p.remindStock {
                Toggle(isOn: Binding(get: { p.remindDetails }, set: { on in store.update { $0.remindDetails = on } })) { Text("Show details in reminders") }
            }
        } header: {
            Text("Reminders")
        } footer: {
            Text("Reminders never show the name of the medicine. Without details they also show no amount, no stock and no appointment, because a locked phone is not private. The reminder has a Taken button, so you can log without opening the app.")
        }
    }

    // MARK: Stock

    private var stock: some View {
        let p = store.profile
        return Section {
            ForEach(store.strengthsInUse(), id: \.self) { strength in
                let row = store.stock.first { $0.strength == strength }
                StockRowView(label: Fmt.dose(strength, p.country), left: row.map { store.left($0) }) { store.setStock(strength: strength, count: $0) }
            }
            if let out = store.runOut() {
                Text("By your count the tablets last until \(Fmt.day(DayKey.adding(-1, to: out.day) ?? out.day)).").font(.subheadline)
            }
        } header: {
            Text("Tablets at home")
        } footer: {
            Text("Count the tablets once. Each logged day takes one off.")
        }
    }

    // MARK: Blood test

    private var bloodTest: some View {
        let p = store.profile
        let planned = Binding(get: { p.bloodTestDay != nil }, set: { on in
            store.update { $0.bloodTestDay = on ? DayKey.adding(14, to: DayKey.of(Date())) : nil }
        })
        let date = Binding<Date>(get: { p.bloodTestDay.flatMap { DayKey.date($0) } ?? Date() },
                                 set: { d in store.update { $0.bloodTestDay = DayKey.of(d) } })
        return Section {
            Toggle(isOn: planned) { Text("Blood test planned") }
            if p.bloodTestDay != nil {
                DatePicker(selection: date, in: Date()..., displayedComponents: .date) { Text("Day") }
                Toggle(isOn: Binding(get: { p.takesBiotin }, set: { on in store.update { $0.takesBiotin = on } })) { Text("I take biotin") }
                if p.takesBiotin { Text(verbatim: Leaflet.biotin(p.rules)).font(.footnote).foregroundStyle(Palette.soft) }
            }
        } header: {
            Text("Next blood test")
        } footer: {
            Text("With the reminder at the usual time on, you get a note the day before.")
        }
    }

    // MARK: Backup

    private var backup: some View {
        Section {
            Button("Save a backup file") {
                do {
                    let file = store.backup()
                    share = HistoryView.ShareFile(url: try Backups.export(file))
                    UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "lastBackup")
                } catch { message = .failed }
            }
            .accessibilityIdentifier("backup")
            Button("Restore from a file") { importing = true }
        } header: {
            Text("Backup")
        } footer: {
            Text("The app sends nothing and uses no iCloud. Your entries are on this iPhone and, if iCloud Backup is on for the device, in that backup. Save a backup file now and then, for example to Files. The file is not encrypted.")
        }
    }

    private func read(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            pending = try BackupFile.read(try Data(contentsOf: url))
        } catch BackupFile.Problem.newerVersion {
            message = .newer
        } catch {
            message = .notABackup
        }
    }

    private func restore() {
        guard let file = pending else { return }
        pending = nil
        do {
            try store.restore(file)
            message = .restored
        } catch {
            message = .failed
        }
    }

    // MARK: About

    private var about: some View {
        Section {
            Button {
                sheet = .paywall
            } label: {
                HStack {
                    Text("Morgentakt Plus")
                    Spacer()
                    if plus.isPlus { Text("Active").foregroundStyle(Palette.soft) }
                }
            }
            NavigationLink { AboutScreen() } label: { Text("About this app") }
            Link(destination: Links.support) { Text("Help and contact") }
            Link(destination: Links.privacy) { Text("Privacy Policy") }
        } footer: {
            Text("Morgentakt reminds and records. It is not medical advice, does not suggest doses and does not assess lab values.")
        }
    }
}

private struct StockRowView: View {
    let label: String
    let left: Int?
    let onSet: (Int?) -> Void
    @State private var editing = false
    @State private var text = ""

    var body: some View {
        Button { text = left.map { "\($0)" } ?? ""; editing = true } label: {
            HStack {
                Text(verbatim: label).foregroundStyle(Palette.text)
                Spacer()
                if let left { Text("\(left) left").monospacedDigit().foregroundStyle(Palette.soft) } else { Text("Count them").foregroundStyle(Palette.action) }
            }
        }
        .alert("How many tablets do you have?", isPresented: $editing) {
            TextField(text: $text) { Text("Number") }.keyboardType(.numberPad)
            Button("Save") { onSet(Int(text.trimmingCharacters(in: .whitespaces))) }
            Button("Stop counting", role: .destructive) { onSet(nil) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(verbatim: label)
        }
    }
}

/// A new prescription, with the maker as printed on the pack and, if known, the day of the next blood test.
struct NewDoseSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var schedule: DoseSchedule?
    @State private var from = Date()
    @State private var maker = ""
    @State private var testPlanned = false
    @State private var test = Calendar.current.date(byAdding: .day, value: 42, to: Date()) ?? Date()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Enter only what your doctor prescribed. Earlier doses stay in your history.").font(.footnote).foregroundStyle(Palette.soft)
                    VStack(alignment: .leading, spacing: 12) {
                        DatePicker(selection: $from, displayedComponents: .date) { Text("From") }.frame(minHeight: 44)
                        DoseEditor(country: store.profile.country, start: DayKey.of(from)) { schedule = $0 }
                    }
                    .panel()
                    VStack(alignment: .leading, spacing: 8) {
                        TextField(text: $maker) { Text("Product or maker, as on the pack") }.frame(minHeight: 44)
                        Text("Optional. Useful for your doctor if the pharmacy gives you a different product.").font(.footnote).foregroundStyle(Palette.soft)
                    }
                    .panel()
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(isOn: $testPlanned) { Text("My practice gave me a date for the next blood test") }
                        if testPlanned {
                            DatePicker(selection: $test, in: Date()..., displayedComponents: .date) { Text("Day") }.frame(minHeight: 44)
                        }
                    }
                    .panel()
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.page)
            .navigationTitle("New prescription")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let schedule { store.addDose(from: DayKey.of(from), schedule, maker: maker) }
                        if testPlanned { store.update { $0.bloodTestDay = DayKey.of(test) } }
                        dismiss()
                    }
                    .disabled(schedule == nil)
                    .accessibilityIdentifier("saveDose")
                }
            }
        }
    }
}

struct DoseHistoryScreen: View {
    @Environment(Store.self) private var store

    var body: some View {
        List {
            Section {
                ForEach(store.doses.sorted { ($0.from, $0.createdAt) > ($1.from, $1.createdAt) }, id: \.persistentModelID) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        if let period = row.period {
                            Text(verbatim: Fmt.schedule(period.schedule, store.profile.country))
                        } else {
                            Text("Written by a newer version of the app")
                        }
                        Text("Since \(Fmt.day(row.from))").font(.footnote).foregroundStyle(Palette.soft)
                        if !row.maker.isEmpty { Text(verbatim: row.maker).font(.footnote).foregroundStyle(Palette.soft) }
                    }
                    .swipeActions {
                        if store.doses.count > 1 { Button("Remove", role: .destructive) { store.deleteDose(row) } }
                    }
                }
            } footer: {
                Text("Swipe to remove an entry made by mistake.")
            }
        }
        .navigationTitle("Earlier prescriptions")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct SourcesScreen: View {
    @Environment(Store.self) private var store

    /// What kind of document it is, in the words of the country it comes from.
    static func kind(_ url: URL) -> String {
        switch url.host() ?? "" {
        case let h where h.hasSuffix("fachinfo.de"): return "Fachinformation (Text für Fachkreise)"
        case let h where h.hasSuffix("patienteninfo-service.de"): return "Gebrauchsinformation (Packungsbeilage)"
        case let h where h.hasSuffix("fda.gov"): return "FDA prescribing information"
        case let h where h.hasSuffix("medicaments.gouv.fr"): return "Notice (Base de données publique des médicaments)"
        case let h where h.hasSuffix("aemps.es"): return "Prospecto (AEMPS CIMA)"
        case let h where h.hasSuffix("geneesmiddeleninformatiebank.nl"): return "Bijsluiter (CBG Geneesmiddeleninformatiebank)"
        case let h where h.hasSuffix("hres.ca"): return "Health Canada product monograph, patient information"
        case let h where h.hasSuffix("nps.org.au"): return "Consumer Medicine Information (NPS MedicineWise)"
        case let h where h.hasSuffix("nhs.uk"): return "NHS medicines information"
        case let h where h.hasSuffix("medicines.org.uk"): return "Summary of product characteristics (emc)"
        default: return url.absoluteString
        }
    }

    var body: some View {
        List {
            Section {
                ForEach(store.profile.rules.sources, id: \.self) { url in
                    Link(destination: url) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: Self.kind(url)).foregroundStyle(Palette.text)
                            Text(verbatim: url.host() ?? url.absoluteString).font(.footnote)
                        }
                    }
                }
            } header: {
                Text(verbatim: Fmt.country(store.profile.country))
            } footer: {
                Text("Checked on \(Fmt.day(Leaflet.checked)). Your own leaflet can differ: products and their texts change. What is printed in your pack and what your doctor or pharmacist says comes first.")
            }
        }
        .navigationTitle("Sources")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AboutScreen: View {
    var body: some View {
        List {
            Section {
                Text("Morgentakt is a reminder and a diary for people who take a thyroid tablet every day. It shows what the official product information says about the time between the tablet and food, and what you entered yourself.")
                Text("It is not a medical device. It gives no diagnosis and no advice on treatment, never suggests or works out a dose, and does not say whether a lab value is good or bad.")
                Text("Do not change how you take your medicine because of this app. Talk to your doctor or pharmacist. In an emergency call the emergency number.")
            } header: {
                Text("What this app is for")
            }
            Section {
                Text("Everything you enter stays on this iPhone. There is no account, no analytics and no advertising. Nothing is sent to us.")
            } header: {
                Text("Your data")
            }
            Section {
                LabeledContent { Text(verbatim: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") } label: { Text("Version") }
                Link(destination: Links.terms) { Text("Terms of Use") }
            }
        }
        .navigationTitle("About this app")
        .navigationBarTitleDisplayMode(.inline)
    }
}
