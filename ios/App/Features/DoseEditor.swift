import MorningCore
import SwiftUI

/// The dose exactly as prescribed. Used in setup and for a new prescription.
struct DoseEditor: View {
    enum Mode: Hashable { case same, weekdays, alternating }

    let country: LeafletCountry
    let start: String
    /// Nil while the entry is incomplete.
    let onChange: (DoseSchedule?) -> Void
    @State private var mode: Mode = .same
    @State private var single: Double?
    @State private var first: Double?
    @State private var second: Double?
    @State private var week: [Double?] = Array(repeating: nil, count: 7)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker(selection: $mode) {
                Text("Same every day").tag(Mode.same)
                Text("By weekday").tag(Mode.weekdays)
                Text("Two in turn").tag(Mode.alternating)
            } label: { Text("Schedule") }
                .pickerStyle(.inline).labelsHidden()
            switch mode {
            case .same: field(Text("Dose"), $single)
            case .alternating:
                field(Text("First day"), $first)
                field(Text("Next day"), $second)
            case .weekdays:
                Text("Enter 0 for a day without a tablet.").font(.footnote).foregroundStyle(Palette.soft)
                ForEach(0..<7, id: \.self) { i in field(Text(verbatim: Fmt.weekdayNames[i]), $week[i]) }
            }
        }
        .onChange(of: result, initial: true) { onChange(result) }
        .onChange(of: start) { onChange(result) }
    }

    private var result: DoseSchedule? {
        let s: DoseSchedule?
        switch mode {
        case .same: s = single.map { .everyDay($0) }
        case .weekdays: s = week.contains { $0 == nil } ? nil : .weekdays(week.compactMap { $0 })
        case .alternating:
            if let first, let second { s = .alternating(first: first, second: second, start: start) } else { s = nil }
        }
        return s.flatMap { $0.isValid ? $0 : nil }
    }

    private func field(_ label: Text, _ value: Binding<Double?>) -> some View {
        HStack(spacing: 12) {
            label.font(.body)
            Spacer(minLength: 0)
            TextField(value: value, format: .number, prompt: Text(verbatim: "–")) { label }
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.title3.weight(.semibold)).monospacedDigit()
                .frame(width: 96)
                .accessibilityIdentifier("dose")
            Text(verbatim: country == .de ? "µg" : "mcg").foregroundStyle(Palette.soft)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 48)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.outline.opacity(0.5)))
    }
}
