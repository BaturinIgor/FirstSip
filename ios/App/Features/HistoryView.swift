import Charts
import MorningCore
import SwiftData
import SwiftUI

/// What happened: the month, blood tests, notes, and the papers for the appointment.
struct HistoryView: View {
    @Environment(Store.self) private var store
    @State private var month = DayKey.of(Date())
    @State private var editing: DayRef?
    @State private var addLab = false
    @State private var kind: LabKind = .tsh
    @State private var share: ShareFile?
    @State private var problem = false

    struct DayRef: Identifiable { let id: String }
    struct ShareFile: Identifiable { let id = UUID(); let url: URL }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("History").headline().accessibilityAddTraits(.isHeader).padding(.top, 8)
                    MonthGrid(month: $month) { editing = DayRef(id: $0) }.panel()
                    labs
                    notes
                    papers
                }
                .padding(16)
            }
            .background(Palette.page)
            .statusBarCover()
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $editing) { DaySheet(day: $0.id) }
            .sheet(isPresented: $addLab) { LabEditor(kind: kind) }
            .sheet(item: $share) { ShareSheet(url: $0.url) }
            .alert("The file could not be written", isPresented: $problem) { Button("OK") {} }
        }
    }

    // MARK: Blood tests

    private var kindsWithValues: [LabKind] {
        let have = Set(store.labs.compactMap(\.lab).map(\.kind))
        return LabKind.allCases.filter { have.contains($0) }
    }

    @ViewBuilder private var labs: some View {
        let all = store.labs.compactMap(\.lab)
        let shown = all.filter { $0.kind == kind }
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Blood tests").font(.headline)
                Spacer()
                Button { addLab = true } label: { Label("Add a value", systemImage: "plus") }
                    .buttonStyle(QuietButton()).accessibilityIdentifier("addLab")
            }
            if all.isEmpty {
                Text("Enter values from your lab report, with the lab's own unit and range. The app shows them as printed and does not judge them.")
                    .font(.subheadline).foregroundStyle(Palette.soft)
            } else {
                if kindsWithValues.count > 1 {
                    Picker(selection: $kind) {
                        ForEach(kindsWithValues, id: \.self) { Text(verbatim: Fmt.lab($0)).tag($0) }
                    } label: { Text("Value") }
                        .pickerStyle(.segmented)
                }
                LabChart(values: shown, periods: store.periods).frame(height: 180)
                Text("The band is the range your lab printed. Dashed lines mark a new prescription.").font(.footnote).foregroundStyle(Palette.soft)
                ForEach(store.labs.filter { $0.kindRaw == kind.rawValue }.prefix(6), id: \.persistentModelID) { row in
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(verbatim: Fmt.day(row.day)).foregroundStyle(Palette.soft)
                                Spacer()
                                Text(verbatim: "\(Fmt.number(row.value)) \(row.unit)").fontWeight(.semibold).monospacedDigit()
                            }
                            if let low = row.low, let high = row.high {
                                Text("Lab range \(Fmt.number(low)) to \(Fmt.number(high))").font(.footnote).foregroundStyle(Palette.soft)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        Menu {
                            Button("Remove", role: .destructive) { store.deleteLab(row) }
                        } label: {
                            Image(systemName: "ellipsis").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Change the entry")
                    }
                    .font(.subheadline)
                }
            }
        }
        .panel()
        .onAppear { if !kindsWithValues.contains(kind), let first = kindsWithValues.first { kind = first } }
    }

    // MARK: Notes

    @ViewBuilder private var notes: some View {
        let today = DayKey.of(Date())
        let from = DayKey.adding(-13, to: today) ?? today
        let recent = store.checkIns.values.filter { $0.day >= from }.sorted { $0.day > $1.day }
        VStack(alignment: .leading, spacing: 12) {
            Text("How you felt").font(.headline)
            if recent.isEmpty {
                Text("Your notes from the last 14 days appear here.").font(.subheadline).foregroundStyle(Palette.soft)
            } else {
                ForEach(recent.prefix(5), id: \.day) { c in
                    Button { editing = DayRef(id: c.day) } label: {
                        HStack(alignment: .firstTextBaseline) {
                            Text(verbatim: Fmt.shortDay(c.day)).foregroundStyle(Palette.soft).frame(minWidth: 64, alignment: .leading)
                            Text(verbatim: CheckInSheet.summary(c)).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .font(.subheadline).foregroundStyle(Palette.text).frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                }
            }
            Divider()
            PlusGate { TimelineScreen() } label: {
                Label("Everything on one timeline", systemImage: "chart.xyaxis.line").frame(minHeight: 44)
            }
            PlusGate { WeekScreen() } label: {
                Label("Week at a glance", systemImage: "calendar").frame(minHeight: 44)
            }
        }
        .panel()
    }

    // MARK: Papers

    private var papers: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("For the appointment").font(.headline)
            let open = store.questions.filter { $0.doneAt == nil }
            if !open.isEmpty {
                ForEach(open.prefix(3), id: \.persistentModelID) { q in
                    Label { Text(verbatim: q.text) } icon: { Image(systemName: "questionmark.circle") }.font(.subheadline)
                }
            }
            NavigationLink { QuestionsScreen() } label: {
                Label("My questions", systemImage: "text.bubble").frame(minHeight: 44)
            }
            Button {
                do { share = ShareFile(url: try VisitPDF.write(store.summary(), country: store.profile.country, questions: openQuestions)) } catch { problem = true }
            } label: {
                Label("Summary as PDF", systemImage: "doc.text").frame(minHeight: 44)
            }
            .accessibilityIdentifier("report")
            PlusReportButton { url in share = ShareFile(url: url) } onProblem: { problem = true }
            Text("Facts you entered, for you to hand over. No assessment.").font(.footnote).foregroundStyle(Palette.soft)
        }
        .panel()
    }

    private var openQuestions: [String] { store.questions.filter { $0.doneAt == nil }.map(\.text) }
}

/// The designed report is Plus: tapping it without Plus opens the paywall.
private struct PlusReportButton: View {
    @Environment(Store.self) private var store
    @State private var plus = PlusStore.shared
    @State private var paywall = false
    let onFile: (URL) -> Void
    let onProblem: () -> Void

    var body: some View {
        Button {
            guard plus.isPlus else { paywall = true; return }
            do { onFile(try ChartReport.write(store)) } catch { onProblem() }
        } label: {
            HStack {
                Label("Report with charts", systemImage: "doc.richtext").frame(minHeight: 44)
                Spacer()
                if !plus.isPlus {
                    Text("Plus").font(.footnote.weight(.semibold)).foregroundStyle(Palette.onNote)
                        .padding(.horizontal, 8).padding(.vertical, 4).background(Palette.note, in: Capsule())
                }
            }
        }
        .sheet(isPresented: $paywall) { PaywallView() }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// A month of small marks: filled for taken, a ring for skipped, a dot for a note.
struct MonthGrid: View {
    @Environment(Store.self) private var store
    @Binding var month: String
    let onTap: (String) -> Void

    private var first: String { String(month.prefix(8)) + "01" }

    private var days: [String?] {
        guard let start = DayKey.date(first), let range = Calendar.current.range(of: .day, in: .month, for: start),
              let weekday = DayKey.weekday(first) else { return [] }
        let lead = (weekday + 5) % 7
        let blanks = [String?](repeating: nil, count: lead)
        return blanks + range.map { DayKey.adding($0 - 1, to: first) }
    }

    private func move(_ by: Int) {
        guard let d = DayKey.date(first), let moved = Calendar.current.date(byAdding: .month, value: by, to: d) else { return }
        month = DayKey.of(moved)
    }

    var body: some View {
        let today = DayKey.of(Date())
        VStack(spacing: 8) {
            HStack {
                Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                    .accessibilityLabel("Month before")
                Spacer()
                Text(verbatim: (DayKey.date(first) ?? Date()).formatted(.dateTime.month(.wide).year())).font(.headline)
                Spacer()
                Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                    .disabled(first >= String(today.prefix(8)) + "01")
                    .accessibilityLabel("Month after")
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
                ForEach(Fmt.weekdayNames, id: \.self) { Text(verbatim: $0).font(.caption).foregroundStyle(Palette.soft) }
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    if let day { cell(day, today: today) } else { Color.clear.frame(height: 44) }
                }
            }
            HStack(spacing: 16) {
                legend(Circle().fill(Palette.lightEdge).frame(width: 8, height: 8), Text("Taken"))
                legend(Circle().strokeBorder(Palette.outline, lineWidth: 1.5).frame(width: 8, height: 8), Text("Skipped"))
                legend(Circle().fill(Palette.action).frame(width: 6, height: 6), Text("Note"))
                Spacer(minLength: 0)
            }
            .font(.caption).foregroundStyle(Palette.soft)
        }
    }

    private func legend(_ mark: some View, _ text: Text) -> some View {
        HStack(spacing: 4) {
            mark.frame(width: 12, height: 12).accessibilityHidden(true)
            text
        }
    }

    private func cell(_ day: String, today: String) -> some View {
        let log = store.days[day]
        let taken = log?.takenAt != nil
        let skipped = log?.skipped == true
        let number = Int(day.suffix(2)) ?? 0
        return Button { onTap(day) } label: {
            // Plain numbers with small marks: a month of filled circles reads as a chain with holes.
            VStack(spacing: 3) {
                Text(verbatim: "\(number)").font(.subheadline.weight(day == today ? .bold : .regular)).monospacedDigit()
                    .foregroundStyle(Palette.text)
                HStack(spacing: 3) {
                    if taken { Circle().fill(Palette.lightEdge).frame(width: 7, height: 7) }
                    if skipped { Circle().strokeBorder(Palette.outline, lineWidth: 1.5).frame(width: 7, height: 7) }
                    if store.checkIns[day] != nil { Circle().fill(Palette.action).frame(width: 5, height: 5) }
                }
                .frame(height: 7)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(day > today)
        .opacity(day > today ? 0.35 : 1)
        .accessibilityLabel(Text(verbatim: Fmt.day(day)))
        .accessibilityValue(value(taken: log?.takenAt, skipped: skipped))
    }

    private func value(taken: Date?, skipped: Bool) -> Text {
        if let taken { return Text("Taken at \(Fmt.time(taken))") }
        if skipped { return Text("Skipped") }
        return Text("No entry")
    }
}

/// One past or present day: fix the entry, add a note.
struct DaySheet: View {
    let day: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var state = 0
    @State private var time = Date()
    @State private var note = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(selection: $state) {
                        Text("No entry").tag(0)
                        Text("Taken").tag(1)
                        Text("Skipped").tag(2)
                    } label: { Text("Tablet") }
                        .pickerStyle(.segmented)
                    if state == 1 {
                        DatePicker(selection: $time, displayedComponents: .hourAndMinute) { Text("Time") }
                    }
                } header: {
                    Text(verbatim: Fmt.dose(store.dose(on: day), store.profile.country))
                }
                Section {
                    Button { note = true } label: {
                        if let c = store.checkIns[day] {
                            Text(verbatim: CheckInSheet.summary(c))
                        } else {
                            Text("Add a note on how you felt")
                        }
                    }
                }
            }
            .navigationTitle(Text(verbatim: Fmt.day(day)))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save(); dismiss() } }
            }
            .sheet(isPresented: $note) { CheckInSheet(day: day) }
            .onAppear {
                let log = store.days[day]
                if let t = log?.takenAt {
                    state = 1
                    time = t
                } else {
                    state = log?.skipped == true ? 2 : 0
                    time = DayKey.time(day, hour: store.profile.doseHour, minute: store.profile.doseMinute) ?? Date()
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        switch state {
        case 1:
            let c = Calendar.current.dateComponents([.hour, .minute], from: time)
            let at = DayKey.time(day, hour: c.hour ?? 7, minute: c.minute ?? 0) ?? time
            if store.days[day]?.takenAt != at { store.take(at: min(at, Date())) }
        case 2: if store.days[day]?.skipped != true { store.skip(day: day) }
        default: if store.days[day]?.takenAt != nil || store.days[day]?.skipped == true { store.undo(day: day) }
        }
    }
}

/// Lab values over time with the lab's own range as a band. No target line of the app's own.
struct LabChart: View {
    let values: [LabValue]
    let periods: [DosePeriod]

    var body: some View {
        let points = values.compactMap { v in DayKey.date(v.day).map { (date: $0, value: v) } }.sorted { $0.date < $1.date }
        let first = points.first?.date ?? Date()
        let changes = periods.sorted { $0.from < $1.from }.dropFirst().compactMap { DayKey.date($0.from) }.filter { $0 >= first }
        Chart {
            if let last = points.last, let low = last.value.low, let high = last.value.high, let start = points.first?.date {
                RectangleMark(xStart: .value("From", start), xEnd: .value("To", last.date), yStart: .value("Low", low), yEnd: .value("High", high))
                    .foregroundStyle(Palette.action.opacity(0.12))
            }
            ForEach(Array(changes.enumerated()), id: \.offset) { _, d in
                RuleMark(x: .value("Change", d)).foregroundStyle(Palette.outline).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                LineMark(x: .value("Day", p.date), y: .value("Value", p.value.value)).foregroundStyle(Palette.action)
                PointMark(x: .value("Day", p.date), y: .value("Value", p.value.value)).foregroundStyle(Palette.action)
            }
        }
        .chartXAxis { AxisMarks(preset: .aligned, values: .automatic(desiredCount: 3)) }
        .chartXScale(range: .plotDimension(padding: 16))
        .accessibilityLabel("Chart of your lab values")
    }
}

struct LabEditor: View {
    var kind: LabKind = .tsh
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: LabKind = .tsh
    @State private var date = Date()
    @State private var value = ""
    @State private var unit = ""
    @State private var low = ""
    @State private var high = ""

    private var parsed: LabValue? {
        guard let v = Fmt.parse(value), v >= 0, !unit.isEmpty else { return nil }
        let l = Fmt.parse(low), h = Fmt.parse(high)
        if !low.isEmpty || !high.isEmpty {
            guard let l, let h, l < h else { return nil }
        }
        return LabValue(day: DayKey.of(date), kind: chosen, value: v, unit: unit, low: l, high: h)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(selection: $chosen) {
                        ForEach(LabKind.allCases, id: \.self) { Text(verbatim: Fmt.lab($0)).tag($0) }
                    } label: { Text("Value") }
                    DatePicker(selection: $date, in: ...Date(), displayedComponents: .date) { Text("Day of the blood draw") }
                }
                Section {
                    TextField(text: $value) { Text("Result") }.keyboardType(.decimalPad).accessibilityIdentifier("labValue")
                    Picker(selection: $unit) {
                        ForEach(chosen.units, id: \.self) { Text(verbatim: $0).tag($0) }
                    } label: { Text("Unit") }
                } footer: {
                    Text("Copy the unit from your report. The app never converts units.")
                }
                Section {
                    TextField(text: $low) { Text("From") }.keyboardType(.decimalPad)
                    TextField(text: $high) { Text("To") }.keyboardType(.decimalPad)
                } header: {
                    Text("Range printed by your lab")
                } footer: {
                    Text("Optional. Ranges differ between labs, so the app has none of its own.")
                }
            }
            .navigationTitle("New lab value")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let parsed { store.addLab(parsed) }
                        dismiss()
                    }
                    .disabled(parsed == nil)
                }
            }
            .onAppear {
                chosen = kind
                unit = kind.defaultUnit(store.profile.country)
            }
            .onChange(of: chosen) { _, new in
                if !new.units.contains(unit) { unit = new.defaultUnit(store.profile.country) }
            }
        }
    }
}

struct QuestionsScreen: View {
    @Environment(Store.self) private var store
    @State private var text = ""

    var body: some View {
        List {
            Section {
                HStack {
                    TextField(text: $text, axis: .vertical) { Text("A question for your doctor") }.accessibilityIdentifier("question")
                    Button { store.addQuestion(text); text = "" } label: { Image(systemName: "plus.circle.fill").font(.title2).frame(width: 44, height: 44) }
                        .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel("Add")
                }
            } footer: {
                Text("Open questions are printed on the summary for your appointment.")
            }
            Section {
                ForEach(store.questions, id: \.persistentModelID) { q in
                    Button { store.toggle(q) } label: {
                        HStack(alignment: .firstTextBaseline) {
                            Image(systemName: q.doneAt == nil ? "circle" : "checkmark.circle.fill").foregroundStyle(Palette.action)
                            Text(verbatim: q.text).foregroundStyle(q.doneAt == nil ? Palette.text : Palette.soft).strikethrough(q.doneAt != nil)
                        }
                    }
                    .swipeActions { Button("Remove", role: .destructive) { store.delete(q) } }
                    .accessibilityValue(q.doneAt == nil ? Text("Open") : Text("Asked"))
                }
            }
        }
        .navigationTitle("My questions")
    }
}

/// Plus: notes, dose and lab values one above the other on one time axis. Shown as entered, with no link drawn between them.
struct TimelineScreen: View {
    @Environment(Store.self) private var store
    @State private var kind: LabKind = .tsh
    /// Months shown. 0: from the first entry.
    @State private var months = 3

    private var from: Date? {
        months == 0 ? nil : Calendar.current.date(byAdding: .month, value: -months, to: Date())
    }

    var body: some View {
        ScrollView {
            Picker(selection: $months) {
                Text("3 months").tag(3)
                Text("1 year").tag(12)
                Text("Everything").tag(0)
            } label: { Text("Period") }
                .pickerStyle(.segmented).padding(.horizontal, 16).padding(.top, 8)
            TimelineCharts(store: store, kind: kind, from: from).padding(16)
            Text("The charts show what you entered. They do not say that one thing caused another.")
                .font(.footnote).foregroundStyle(Palette.soft).padding(.horizontal, 16)
        }
        .background(Palette.page)
        .navigationTitle("Timeline")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The three stacked charts. Also printed in the Plus report.
struct TimelineCharts: View {
    let store: Store
    let kind: LabKind
    /// Nil: from the first entry.
    let from: Date?
    var ink = Ink.screen
    /// Height of each chart. Smaller for the preview on the Plus screen.
    var height: CGFloat = 150
    /// The Plus screen shows the lab chart alone, as a taste of the timeline.
    var preview = false

    /// Colors for the screen, or fixed ones for paper.
    struct Ink {
        var main: Color, second: Color, third: Color, text: Color
        static let screen = Ink(main: Palette.action, second: Palette.lightEdge, third: Palette.outline, text: Palette.text)
        static let paper = Ink(main: Color(red: 0.04, green: 0.36, blue: 0.48), second: Color(red: 0.73, green: 0.54, blue: 0), third: Color(white: 0.5), text: .black)
    }

    private struct DosePoint: Identifiable { let id: Int; let date: Date; let dose: Double }

    var body: some View {
        let today = Date()
        let changes = store.periods.sorted { $0.from < $1.from }
        let checkIns = store.checkIns.values.sorted { $0.day < $1.day }
        let labs = store.labs.compactMap(\.lab).filter { $0.kind == kind }.sorted { $0.day < $1.day }
        let earliest = [changes.first?.from, checkIns.first?.day, labs.first?.day].compactMap { $0 }.min().flatMap { DayKey.date($0) } ?? today
        let start = max(from ?? earliest, earliest)
        let marks = changes.dropFirst().compactMap { DayKey.date($0.from) }.filter { $0 >= start }
        VStack(alignment: .leading, spacing: 20) {
            if !preview {
                block(Text("How you felt, weekly average (1 to 5)")) {
                    Chart {
                        ForEach(weekly(checkIns, start: start)) { p in
                            LineMark(x: .value("Day", p.date), y: .value("Value", p.value)).foregroundStyle(by: .value("Scale", p.scale))
                        }
                        ForEach(Array(marks.enumerated()), id: \.offset) { _, d in rule(d) }
                    }
                    .chartYScale(domain: 1...5)
                    .chartXScale(domain: start...today)
                    .chartForegroundStyleScale(domain: CheckIn.Scale.allCases.map { Fmt.scale($0) }, range: [ink.main, ink.second, ink.third, ink.text])
                }
                block(Text("Dose per day")) {
                    Chart {
                        ForEach(dosePoints(changes, start: start, today: today)) { p in
                            LineMark(x: .value("Day", p.date), y: .value("Dose", p.dose)).interpolationMethod(.stepEnd).foregroundStyle(ink.main)
                        }
                        ForEach(Array(marks.enumerated()), id: \.offset) { _, d in rule(d) }
                    }
                    .chartXScale(domain: start...today)
                }
            }
            block(Text(verbatim: Fmt.lab(kind) + (labs.last.map { " (\($0.unit))" } ?? ""))) {
                Chart {
                    if let last = labs.last, let low = last.low, let high = last.high {
                        RectangleMark(xStart: .value("From", start), xEnd: .value("To", today), yStart: .value("Low", low), yEnd: .value("High", high))
                            .foregroundStyle(ink.main.opacity(0.12))
                    }
                    ForEach(Array(labs.enumerated()), id: \.offset) { _, l in
                        if let d = DayKey.date(l.day), d >= start {
                            LineMark(x: .value("Day", d), y: .value("Value", l.value)).foregroundStyle(ink.main)
                            PointMark(x: .value("Day", d), y: .value("Value", l.value)).foregroundStyle(ink.main)
                        }
                    }
                    ForEach(Array(marks.enumerated()), id: \.offset) { _, d in rule(d) }
                }
                .chartXScale(domain: start...today)
            }
        }
    }

    private struct WeekPoint: Identifiable { let id: String; let date: Date; let scale: String; let value: Double }

    /// One point per scale and week, so months of daily notes stay readable.
    private func weekly(_ checkIns: [CheckIn], start: Date) -> [WeekPoint] {
        var sums: [String: (date: Date, scale: CheckIn.Scale, total: Int, count: Int)] = [:]
        for c in checkIns {
            guard let d = DayKey.date(c.day), d >= start, let week = Calendar.current.dateInterval(of: .weekOfYear, for: d)?.start else { continue }
            for (scale, v) in c.values {
                let key = "\(scale.rawValue)-\(week.timeIntervalSince1970)"
                let old = sums[key]
                sums[key] = (week, scale, (old?.total ?? 0) + v, (old?.count ?? 0) + 1)
            }
        }
        return sums.map { WeekPoint(id: $0.key, date: $0.value.date, scale: Fmt.scale($0.value.scale), value: Double($0.value.total) / Double($0.value.count)) }
            .sorted { ($0.scale, $0.date) < ($1.scale, $1.date) }
    }

    private func rule(_ d: Date) -> some ChartContent {
        RuleMark(x: .value("Change", d)).foregroundStyle(ink.third).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
    }

    private func dosePoints(_ changes: [DosePeriod], start: Date, today: Date) -> [DosePoint] {
        // The dose of each day exactly as prescribed, never an average: a point wherever it changes.
        var out: [DosePoint] = []
        let cal = Calendar.current
        var day = cal.startOfDay(for: start)
        var last: Double?
        while day <= today {
            let key = DayKey.of(day)
            if let period = changes.last(where: { $0.from <= key }) {
                let dose = period.schedule.dose(on: key)
                if dose != last { out.append(DosePoint(id: out.count, date: day, dose: dose)); last = dose }
            }
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        if let last { out.append(DosePoint(id: out.count, date: today, dose: last)) }
        return out
    }

    private func block<C: View>(_ title: Text, @ViewBuilder _ chart: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            title.font(.headline).foregroundStyle(ink.text)
            chart().frame(height: height)
        }
    }
}

/// Plus: the last seven days as plain counts.
struct WeekScreen: View {
    @Environment(Store.self) private var store

    var body: some View {
        List {
            if let w = store.week() {
                Section {
                    LabeledContent { Text(verbatim: "\(w.taken)") } label: { Text("Days taken") }
                    LabeledContent { Text(verbatim: "\(w.skipped)") } label: { Text("Days skipped") }
                    LabeledContent { Text(verbatim: "\(w.notLogged)") } label: { Text("Days without an entry") }
                    if let m = w.usualMinute, let t = Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) {
                        LabeledContent { Text(verbatim: Fmt.time(t)) } label: { Text("Middle tablet time") }
                    }
                    if let s = w.spreadMinutes {
                        LabeledContent { Text(verbatim: Fmt.minutes(s)) } label: { Text("Earliest to latest") }
                    }
                } header: {
                    Text(verbatim: "\(Fmt.shortDay(w.from)) – \(Fmt.shortDay(w.to))")
                }
                if !w.averages.isEmpty {
                    Section {
                        ForEach(CheckIn.Scale.allCases, id: \.self) { s in
                            if let a = w.averages[s] {
                                LabeledContent { Text(verbatim: a.formatted(.number.precision(.fractionLength(1)))) } label: { Text(verbatim: Fmt.scale(s)) }
                            }
                        }
                    } header: {
                        Text("Your notes, average of \(w.checkIns) days")
                    } footer: {
                        Text("Plain averages of what you entered. The app draws no conclusions from them.")
                    }
                }
            } else {
                Text("Nothing was entered in the last seven days.")
            }
        }
        .navigationTitle("Week at a glance")
        .navigationBarTitleDisplayMode(.inline)
    }
}
