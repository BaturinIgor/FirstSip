import MorningCore
import StoreKit
import SwiftUI

/// One question: what can I have now? Two lanes fill with light while the wait runs.
struct TodayView: View {
    @Environment(Store.self) private var store
    @Environment(\.requestReview) private var requestReview
    @State private var sheet: Sheet?

    enum Sheet: String, Identifiable {
        case earlier, minerals, checkIn, spacing, lab
        var id: String { rawValue }
    }

    var body: some View {
        let waiting = store.morning(now: Date()).nextChange(after: Date()) != nil
        NavigationStack {
            TimelineView(.periodic(from: .now, by: waiting ? 1 : 30)) { context in
                content(now: context.date)
            }
            .background(Palette.page)
            .statusBarCover()
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(item: $sheet) { which in
            switch which {
            case .earlier:
                TimeSheet(title: Text("When did you take the tablet?"), initial: Date()) { store.take(at: $0) }
            case .minerals:
                TimeSheet(title: Text("When did you take calcium or iron?"), initial: Date()) { store.setMinerals(day: DayKey.of(Date()), at: $0) }
            case .checkIn: CheckInSheet(day: DayKey.of(Date()))
            case .spacing: SpacingSheet()
            case .lab: LabEditor()
            }
        }
    }

    private func content(now: Date) -> some View {
        let today = DayKey.of(now)
        let m = store.morning(now: now)
        let p = store.profile
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: now.formatted(.dateTime.weekday(.wide).day().month(.wide))).overline()
                    headline(m, evening: p.evening).headline().accessibilityIdentifier("headline").accessibilityAddTraits(.isHeader)
                }
                .padding(.top, 8)

                if store.saveFailed {
                    Note(symbol: "exclamationmark.circle") {
                        Text("The last change could not be saved. Check that the iPhone has free space.")
                    }
                }

                tablet(m, today: today)

                if !p.evening {
                    VStack(spacing: 8) {
                        if p.waits.food == p.waits.coffee {
                            Lane(title: Text("Breakfast and coffee"), symbol: "cup.and.saucer", gate: m.food, tablet: m.tablet, wait: p.waits.food, now: now)
                        } else {
                            Lane(title: Text("Breakfast"), symbol: "fork.knife", gate: m.food, tablet: m.tablet, wait: p.waits.food, now: now)
                            Lane(title: Text("Coffee"), symbol: "cup.and.saucer", gate: m.coffee, tablet: m.tablet, wait: p.waits.coffee, now: now)
                        }
                        Lane(title: Text("Calcium and iron"), symbol: "circle.hexagongrid", gate: m.minerals, tablet: m.tablet, wait: p.waits.minerals ?? 0, now: now, compact: true, clock: false)
                    }
                    minerals(today: today)
                } else {
                    Text("You take the tablet in the evening as your doctor said. The texts give no times for that, so no waits are shown.")
                        .font(.footnote).foregroundStyle(Palette.soft)
                }

                if case .due(_, true) = m.tablet {
                    Text(verbatim: Leaflet.missed(p.rules)).font(.footnote).foregroundStyle(Palette.soft)
                }

                ForEach(Array(store.cards(now: now).enumerated()), id: \.offset) { _, card in cardView(card) }

                checkIn(today: today)

                Button { sheet = .spacing } label: {
                    HStack {
                        Label("Gaps to food and medicines", systemImage: "clock.arrow.2.circlepath")
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).accessibilityHidden(true)
                    }
                    .foregroundStyle(Palette.text)
                    .frame(minHeight: 44)
                    .panel()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("spacing")

                Text("What your doctor or pharmacist told you comes first.").font(.footnote).foregroundStyle(Palette.text)
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .onAppear { askForReview(m) }
    }

    // MARK: Parts

    private func headline(_ m: Morning, evening: Bool) -> Text {
        switch m.tablet {
        case .noneToday: return Text("No tablet today")
        case .skipped: return Text("Today's tablet is marked as skipped")
        case .due(let at, _):
            if evening { return Text("Tablet planned for \(Fmt.time(at))") }
            return Text("First the tablet, with water")
        case .taken(let at):
            if evening { return Text("Logged at \(Fmt.time(at))") }
            switch (m.food, m.coffee) {
            case (.opens(let f), .opens(let c)) where f == c: return Text("Breakfast and coffee from \(Fmt.time(f))")
            case (.opens(let f), .opens): return Text("Breakfast from \(Fmt.time(f))")
            case (.open, .opens(let c)): return Text("Breakfast wait over, coffee from \(Fmt.time(c))")
            case (.opens(let f), .open): return Text("Coffee wait over, breakfast from \(Fmt.time(f))")
            default: return Text("The waits for breakfast and coffee are over")
            }
        }
    }

    @ViewBuilder
    private func tablet(_ m: Morning, today: String) -> some View {
        let dose = Fmt.dose(store.dose(on: today), store.profile.country)
        switch m.tablet {
        case .due(let at, _):
            VStack(spacing: 4) {
                Button { store.take() } label: {
                    VStack(spacing: 2) {
                        Text("Taken now")
                        Text("\(dose), usually at \(Fmt.time(at))").font(.footnote).monospacedDigit()
                    }
                }
                .buttonStyle(PrimaryButton())
                .accessibilityIdentifier("take")
                HStack {
                    Button("Taken earlier") { sheet = .earlier }
                    Spacer()
                    Button("Skip today") { store.skip(day: today) }
                }
                .buttonStyle(QuietButton())
            }
        case .taken(let at):
            HStack {
                Label { Text("\(dose) at \(Fmt.time(at))").monospacedDigit() } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.action) }
                    .font(.body.weight(.semibold)).foregroundStyle(Palette.text)
                Spacer()
                Menu {
                    Button("Change time") { sheet = .earlier }
                    Button("Undo") { store.undo(day: today) }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Change the entry")
            }
            .padding(.leading, 16).padding(.trailing, 4)
            .frame(minHeight: 56)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 14))
        case .skipped:
            Button("Undo") { store.undo(day: today) }.buttonStyle(QuietButton())
        case .noneToday:
            EmptyView()
        }
    }

    @ViewBuilder
    private func minerals(today: String) -> some View {
        if let log = store.days[today], log.takenAt != nil {
            if let at = log.mineralsAt {
                HStack(alignment: .firstTextBaseline) {
                    mineralsText(at: at, spacing: store.mineralSpacing(day: today)).font(.footnote).foregroundStyle(Palette.soft)
                    Spacer()
                    Button("Remove") { store.setMinerals(day: today, at: nil) }.buttonStyle(QuietButton())
                }
            } else {
                Button("Log calcium or iron") { sheet = .minerals }.buttonStyle(QuietButton())
            }
        }
    }

    private func mineralsText(at: Date, spacing: MineralSpacing?) -> Text {
        switch spacing {
        case .tooClose(let minutes, let wait):
            return Text("Calcium or iron at \(Fmt.time(at)), \(Fmt.minutes(minutes)) after the tablet. Your wait is \(Fmt.minutes(wait)).")
        case .unknown:
            return Text("Calcium or iron at \(Fmt.time(at)). Your leaflet gives no exact number of hours for this, so ask your pharmacist.")
        default:
            return Text("Calcium or iron at \(Fmt.time(at)).")
        }
    }

    @ViewBuilder
    private func cardView(_ card: Card) -> some View {
        let p = store.profile
        switch card {
        case .welcomeBack:
            Note(symbol: "hand.wave") {
                Text("Good to see you.").fontWeight(.semibold)
                Text("Today is a fresh page. Nothing needs to be filled in for the days before.")
            }
        case .clockChange(let day, _):
            Note(symbol: "clock.badge") {
                Text("The clocks change on \(Fmt.shortDay(day)).").fontWeight(.semibold)
                Text("Your reminder stays at the same time by the new clock.")
            }
        case .bloodTest(_, let biotin):
            Note(symbol: "drop") {
                Text("Blood test on \(Fmt.shortDay(p.bloodTestDay ?? ""))").fontWeight(.semibold)
                Text("Ask your practice whether to take the tablet before or after the blood draw.")
                if biotin { Text(verbatim: Leaflet.biotin(p.rules)) }
                Text("Your questions and the report are in History.")
            }
        case .enterResults(let day):
            VStack(alignment: .leading, spacing: 0) {
                Note(symbol: "doc.text") {
                    Text("Your blood test was planned for \(Fmt.shortDay(day)).").fontWeight(.semibold)
                    Text("Enter the values when you have the lab report.")
                }
                HStack {
                    Button("Enter values") { sheet = .lab }
                    Spacer()
                    Button("No longer planned") { store.update { $0.bloodTestDay = nil } }
                }
                .buttonStyle(QuietButton())
            }
        case .recheckWindow(let changed, _):
            Note(symbol: "calendar.badge.clock") {
                Text("Your dose changed on \(Fmt.shortDay(changed)).").fontWeight(.semibold)
                Text("Ask your practice when the next blood test is planned.")
            }
        case .stockLow(let days, let strength):
            Note(symbol: "shippingbox") {
                Text("\(Fmt.dose(strength, p.country)): days left by your count: \(days)").fontWeight(.semibold)
                Text("Time to think of a new prescription.")
            }
        }
    }

    private func checkIn(today: String) -> some View {
        Button { sheet = .checkIn } label: {
            HStack(spacing: 12) {
                Image(systemName: "square.and.pencil").foregroundStyle(Palette.action).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    if let c = store.checkIns[today] {
                        Text("Your note for today").font(.body.weight(.semibold))
                        Text(verbatim: CheckInSheet.summary(c)).font(.footnote).foregroundStyle(Palette.soft)
                    } else {
                        Text("How is today?").font(.body.weight(.semibold))
                        Text("Four taps, for you and your doctor. Optional.").font(.footnote).foregroundStyle(Palette.soft)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(Palette.text)
            .frame(minHeight: 44)
            .panel()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("checkin")
    }

    /// Asked once per version, at a good moment: the wait is over and there is a week of entries.
    private func askForReview(_ m: Morning) {
        guard store.live, store.loggedDays.count >= 7, case .taken = m.tablet, case .open = m.food, case .open = m.coffee else { return }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        guard UserDefaults.standard.string(forKey: "reviewAskedFor") != version else { return }
        UserDefaults.standard.set(version, forKey: "reviewAskedFor")
        requestReview()
    }
}

/// One thing to wait for. Light comes in from the left and reaches the far side when the wait is over.
struct Lane: View {
    let title: Text
    let symbol: String
    let gate: Morning.Gate
    let tablet: Morning.Tablet
    let wait: Int
    let now: Date
    var compact = false
    /// False for other medicines: the lane shows the wait, never a clock time or a countdown of the app's.
    var clock = true
    @Environment(\.dynamicTypeSize) private var typeSize

    private var fraction: Double {
        switch gate {
        case .open: return 1
        case .opens(let at):
            guard case .taken(let taken) = tablet, at > taken else { return 0 }
            return min(1, max(0, now.timeIntervalSince(taken) / at.timeIntervalSince(taken)))
        default: return 0
        }
    }

    var body: some View {
        // Very large text: everything in one column, so no word is broken.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        layout {
            if !typeSize.isAccessibilitySize {
                Image(systemName: symbol).font(compact ? .body : .title3).frame(width: 28).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                title.font(compact ? .body.weight(.semibold) : .title3.weight(.semibold))
                detail.font(.subheadline).monospacedDigit()
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            if clock, case .opens(let at) = gate, at > now {
                // In words: "17:56" beside "From 19:10" reads as a second clock time.
                Text(verbatim: Fmt.minutes(max(1, Int((at.timeIntervalSince(now) / 60).rounded(.up)))))
                    .font(compact ? .body.weight(.semibold) : .title2.weight(.bold)).monospacedDigit()
                    .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                    .frame(minWidth: 64, alignment: typeSize.isAccessibilitySize ? .leading : .trailing)
            } else if case .open = gate {
                Image(systemName: "checkmark").font(.headline).accessibilityHidden(true)
            }
        }
        .foregroundStyle(Palette.text)
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: compact ? 64 : 92, alignment: .leading)
        .background {
            ZStack {
                Palette.card
                LightFill(fraction: fraction).fill(Palette.light)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Palette.outline.opacity(0.45), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var detail: some View {
        switch gate {
        case .free: Text("No wait today")
        case .afterTablet: Text("\(Fmt.minutes(wait)) after the tablet")
        case .opens(let at):
            if clock { Text("From \(Fmt.time(at))") } else { Text("\(Fmt.minutes(wait)) after the tablet") }
        case .open(let since):
            if clock { Text("Wait over since \(Fmt.time(since))") } else { Text("\(Fmt.minutes(wait)) after the tablet") }
        case .askPharmacist: Text("The leaflet gives no number. Enter your own in Plan.")
        }
    }
}

struct TimeSheet: View {
    let title: Text
    let initial: Date
    let onSave: (Date) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var time = Date()

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                title.font(.title2.bold())
                DatePicker(selection: $time, in: ...Date(), displayedComponents: .hourAndMinute) { Text("Time") }
                    .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)
                Spacer()
            }
            .padding(16)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { onSave(time); dismiss() } }
            }
            .onAppear { time = initial }
        }
        .presentationDetents([.medium])
    }
}

/// How the day felt: four scales and a line of text. Entirely optional.
struct CheckInSheet: View {
    let day: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var values: [CheckIn.Scale: Int] = [:]
    @State private var note = ""

    static func summary(_ c: CheckIn) -> String {
        let parts = CheckIn.Scale.allCases.compactMap { s in c.values[s].map { "\(Fmt.scale(s)) \($0)" } }
        return (parts + (c.note.isEmpty ? [] : [c.note])).joined(separator: " · ")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Leave out what you like.").font(.footnote).foregroundStyle(Palette.soft)
                    ForEach(CheckIn.Scale.allCases, id: \.self) { scale in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(verbatim: Fmt.scale(scale)).font(.headline)
                            Text(verbatim: Fmt.scaleEnds(scale)).font(.footnote).foregroundStyle(Palette.soft)
                            HStack(spacing: 8) {
                                ForEach(1...5, id: \.self) { n in
                                    let on = values[scale] == n
                                    Button {
                                        if on { values[scale] = nil } else { values[scale] = n }
                                    } label: {
                                        Text(verbatim: "\(n)").font(.headline).monospacedDigit()
                                            .frame(maxWidth: .infinity, minHeight: 48)
                                            .foregroundStyle(on ? Palette.onAction : Palette.text)
                                            .background(on ? Palette.action : Palette.page, in: RoundedRectangle(cornerRadius: 12))
                                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.outline.opacity(0.45)))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("\(Fmt.scale(scale)): \(n) of 5")
                                    .accessibilityAddTraits(on ? .isSelected : [])
                                }
                            }
                        }
                        .panel()
                    }
                    TextField(text: $note, axis: .vertical) { Text("A few words, if you like") }
                        .lineLimit(2...5)
                        .panel()
                    Text("The app only keeps this for you. It draws no conclusions from it.").font(.footnote).foregroundStyle(Palette.soft)
                }
                .padding(16)
            }
            .background(Palette.page)
            .navigationTitle(Text(verbatim: day == DayKey.of(Date()) ? String(localized: "Today") : Fmt.shortDay(day)))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.save(CheckIn(day: day, values: values, note: note.trimmingCharacters(in: .whitespacesAndNewlines)))
                        dismiss()
                    }
                }
            }
            .onAppear {
                if let c = store.checkIns[day] {
                    values = c.values
                    note = c.note
                }
            }
        }
    }
}
