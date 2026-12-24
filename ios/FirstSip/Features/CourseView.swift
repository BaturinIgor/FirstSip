import Charts
import MorningCore
import SwiftUI

/// Dose and blood tests on one time axis, so a change of dose can be seen next to what followed. No judgement.
struct CourseView: View {
    @Environment(Store.self) private var store
    @State private var kind: LabKind = .tsh
    @State private var adding = false
    @State private var report: URL?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker(selection: $kind) {
                        ForEach(LabKind.allCases, id: \.self) { Text(verbatim: Fmt.lab($0)).tag($0) }
                    } label: { Text("Blood value") }
                        .pickerStyle(.segmented)
                    charts
                    Button { adding = true } label: { Text("Add blood test") }.buttonStyle(PrimaryButton())
                    if let report {
                        ShareLink(item: report) { Label("Share report for the doctor", systemImage: "square.and.arrow.up") }
                            .buttonStyle(QuietButton())
                    }
                    results
                }
                .padding(16)
            }
            .background(Palette.page)
            .foregroundStyle(Palette.text)
            .navigationTitle(Text("Course"))
            .sheet(isPresented: $adding, onDismiss: makeReport) { LabSheet(kind: kind) }
            .task { makeReport() }
        }
    }

    private func makeReport() { report = try? VisitPDF.write(store.summary(), country: store.profile.country) }

    /// Results with a second unit can't share an axis with the first, so only the newest unit is drawn.
    private var shown: [LabValue] {
        let all = store.labs.compactMap(\.lab).filter { $0.kind == kind }
        guard let unit = all.first?.unit else { return [] }
        return all.filter { $0.unit == unit }
    }

    private var domain: ClosedRange<Date> {
        let end = DayKey.date(DayKey.of(Date())) ?? Date()
        let starts = store.periods.map(\.from) + store.labs.map(\.day)
        let first = starts.min().flatMap { DayKey.date($0) } ?? end
        return min(first, end.addingTimeInterval(-60 * 86400))...end.addingTimeInterval(86400)
    }

    private struct Step: Identifiable { let id: Int; let date: Date; let dose: Double }

    private var steps: [Step] {
        var points = store.periods.sorted { $0.from < $1.from }
            .compactMap { p in DayKey.date(p.from).map { ($0, p.schedule.dailyAverage) } }
            .filter { $0.0 <= domain.upperBound }
        if let last = points.last { points.append((domain.upperBound, last.1)) }
        return points.enumerated().map { Step(id: $0.offset, date: $0.element.0, dose: $0.element.1) }
    }

    private var charts: some View {
        VStack(alignment: .leading, spacing: 16) {
            if shown.isEmpty {
                Text("Add a result from your lab report to see it next to your dose.").foregroundStyle(Palette.soft)
            } else {
                Text(verbatim: "\(Fmt.lab(kind)), \(shown[0].unit)").font(.headline)
                Chart(shown.indices, id: \.self) { i in
                    LineMark(x: .value("Day", DayKey.date(shown[i].day) ?? Date()), y: .value("Value", shown[i].value))
                        .foregroundStyle(Palette.action)
                    PointMark(x: .value("Day", DayKey.date(shown[i].day) ?? Date()), y: .value("Value", shown[i].value))
                        .foregroundStyle(Palette.action)
                }
                .chartXScale(domain: domain)
                .chartYScale(domain: .automatic(includesZero: true))
                .frame(height: 180)
            }
            Text("Dose, daily average").font(.headline)
            Chart(steps) { s in
                LineMark(x: .value("Day", s.date), y: .value("Dose", s.dose))
                    .interpolationMethod(.stepEnd)
                    .lineStyle(StrokeStyle(lineWidth: 3))
                    .foregroundStyle(Palette.onDawn)
            }
            .chartXScale(domain: domain)
            .chartYScale(domain: .automatic(includesZero: true))
            .frame(height: 110)
        }
        .panel()
    }

    @ViewBuilder
    private var results: some View {
        let rows = store.labs.filter { $0.kindRaw == kind.rawValue }
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Results as printed by the lab").font(.headline)
                ForEach(rows) { row in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: "\(Fmt.number(row.value)) \(row.unit)").font(.body.weight(.semibold)).monospacedDigit()
                            Text(verbatim: Fmt.day(row.day)).font(.subheadline).foregroundStyle(Palette.soft)
                            if let low = row.low, let high = row.high {
                                Text("Lab range \(Fmt.number(low)) to \(Fmt.number(high))").font(.subheadline).foregroundStyle(Palette.soft)
                            }
                        }
                        Spacer(minLength: 0)
                        Button { store.deleteLab(row); makeReport() } label: { Image(systemName: "trash").frame(width: 44, height: 44) }
                            .accessibilityLabel(Text("Delete result"))
                    }
                }
            }
            .panel()
        }
    }
}

private struct LabSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var kind: LabKind
    @State private var date = Date()
    @State private var value: Double?
    @State private var unit = ""
    @State private var low: Double?
    @State private var high: Double?

    init(kind: LabKind) { _kind = State(initialValue: kind) }

    var body: some View {
        NavigationStack {
            Form {
                Picker(selection: $kind) {
                    ForEach(LabKind.allCases, id: \.self) { Text(verbatim: Fmt.lab($0)).tag($0) }
                } label: { Text("Blood value") }
                DatePicker(selection: $date, in: ...Date(), displayedComponents: .date) { Text("Date") }
                number(Text("Result"), $value)
                Picker(selection: $unit) {
                    ForEach(kind.units, id: \.self) { Text(verbatim: $0).tag($0) }
                } label: { Text("Unit") }
                Section {
                    number(Text("From"), $low)
                    number(Text("To"), $high)
                } header: { Text("Lab range, if printed") } footer: { Text("Copy the unit and range from your lab report. The app does not convert or judge them.") }
            }
            .navigationTitle(Text("Blood test"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Text("Cancel") } }
                ToolbarItem(placement: .confirmationAction) { Button(action: save) { Text("Save") }.disabled((value ?? 0) <= 0) }
            }
            .onChange(of: kind, initial: true) { unit = kind.defaultUnit(store.profile.country) }
        }
    }

    private func number(_ label: Text, _ v: Binding<Double?>) -> some View {
        LabeledContent {
            TextField(value: v, format: .number, prompt: Text(verbatim: "–")) { label }
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
        } label: { label }
    }

    private func save() {
        guard let value, value > 0 else { return }
        store.addLab(LabValue(day: DayKey.of(date), kind: kind, value: value, unit: unit, low: low, high: high))
        dismiss()
    }
}
