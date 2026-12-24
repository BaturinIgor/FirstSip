import MorningCore
import SwiftUI

/// One question: what can I have now? A morning line from the tablet to calcium and iron.
struct MorningView: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var phase
    @State private var now = Date()
    @State private var editing: EditedTime?

    enum EditedTime: String, Identifiable {
        case tablet, minerals
        var id: String { rawValue }
    }

    private var day: String { DayKey.of(now) }

    var body: some View {
        let m = store.morning(now: now)
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if store.saveFailed {
                    Text("The last change could not be saved. Check that the iPhone has free space.").panel()
                }
                headline(m)
                line(m)
                actions(m)
                if let note = mineralNote { Text(note).font(.subheadline).foregroundStyle(Palette.onDawn).noteBox() }
                Text("What your doctor or pharmacist told you comes first.")
                    .font(.footnote).foregroundStyle(Palette.soft)
            }
            .padding(16)
        }
        .background(Palette.page)
        .foregroundStyle(Palette.text)
        .onChange(of: phase) { if phase == .active { now = Date() } }
        // Sleeps until the next thing that changes instead of redrawing every second.
        .task(id: refreshKey(m)) {
            let midnight = DayKey.adding(1, to: day).flatMap { DayKey.date($0) } ?? now.addingTimeInterval(3600)
            let next = min(m.nextChange(after: now) ?? midnight, midnight)
            try? await Task.sleep(for: .seconds(max(1, next.timeIntervalSinceNow + 0.2)))
            if !Task.isCancelled { now = Date() }
        }
        .sheet(item: $editing) { what in
            TimeSheet(what: what, day: day, initial: initialTime(what)) { time in
                switch what {
                case .tablet: store.take(at: time)
                case .minerals: store.setMinerals(day: day, at: time)
                }
                now = Date()
            }
        }
    }

    private struct RefreshKey: Equatable { let now: Date; let morning: Morning }
    private func refreshKey(_ m: Morning) -> RefreshKey { RefreshKey(now: now, morning: m) }

    private func initialTime(_ what: EditedTime) -> Date {
        let log = store.days[day]
        return (what == .tablet ? log?.takenAt : log?.mineralsAt) ?? Date()
    }

    // MARK: Headline

    @ViewBuilder
    private func headline(_ m: Morning) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(now, format: .dateTime.weekday(.wide).day().month(.wide))
                .font(.subheadline).foregroundStyle(Palette.soft)
            Group {
                switch m.tablet {
                case .noneToday: Text("No tablet today")
                case .skipped: Text("Today's tablet is marked as skipped")
                case .due: Text("First your tablet, with water")
                case .taken: takenHeadline(m)
                }
            }
            .font(.largeTitle.bold())
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("headline")
        }
    }

    @ViewBuilder
    private func takenHeadline(_ m: Morning) -> some View {
        switch (m.food, m.coffee) {
        case (.opens(let f), .opens(let c)):
            if f == c { Text("Breakfast and coffee from \(Fmt.time(f))") } else if f < c { Text("Breakfast from \(Fmt.time(f))") } else { Text("Coffee from \(Fmt.time(c))") }
        case (.open, .opens(let c)): Text("Breakfast now, coffee from \(Fmt.time(c))")
        case (.opens(let f), .open): Text("Coffee now, breakfast from \(Fmt.time(f))")
        default: Text("Time for breakfast and coffee")
        }
    }

    // MARK: The morning line

    private func line(_ m: Morning) -> some View {
        let dose = store.dose(on: day)
        let waits = store.profile.waits
        return VStack(alignment: .leading, spacing: 0) {
            Stop(symbol: "pills.fill", title: "Tablet", detail: tabletDetail(m.tablet, dose: dose), reached: isTaken(m), last: false)
            if waits.food == waits.coffee {
                Stop(symbol: "cup.and.saucer.fill", title: "Breakfast and coffee", detail: detail(m.food, wait: waits.food),
                     until: until(m.food), reached: isOpen(m.food), last: false)
            } else if waits.food < waits.coffee {
                foodStop(m, waits)
                coffeeStop(m, waits)
            } else {
                coffeeStop(m, waits)
                foodStop(m, waits)
            }
            Stop(symbol: "capsule.portrait.fill", title: "Calcium and iron", detail: detail(m.minerals, wait: waits.minerals),
                 until: until(m.minerals), reached: isOpen(m.minerals), last: true)
        }
        .panel()
    }

    private func foodStop(_ m: Morning, _ w: Waits) -> some View {
        Stop(symbol: "fork.knife", title: "Breakfast", detail: detail(m.food, wait: w.food), until: until(m.food), reached: isOpen(m.food), last: false)
    }

    private func coffeeStop(_ m: Morning, _ w: Waits) -> some View {
        Stop(symbol: "cup.and.saucer.fill", title: "Coffee", detail: detail(m.coffee, wait: w.coffee), until: until(m.coffee), reached: isOpen(m.coffee), last: false)
    }

    private func isTaken(_ m: Morning) -> Bool { if case .taken = m.tablet { return true } else { return false } }

    private func isOpen(_ g: Morning.Gate) -> Bool {
        switch g {
        case .open, .free: return true
        default: return false
        }
    }

    private func until(_ g: Morning.Gate) -> Date? { if case .opens(let at) = g { return at } else { return nil } }

    private func tabletDetail(_ t: Morning.Tablet, dose: Double) -> String {
        let amount = Fmt.dose(dose, store.profile.country)
        switch t {
        case .noneToday: return String(localized: "None today in your schedule")
        case .skipped: return String(localized: "Skipped")
        case .due(let at, _): return String(localized: "\(amount), usually at \(Fmt.time(at))")
        case .taken(let at): return String(localized: "\(amount) at \(Fmt.time(at))")
        }
    }

    private func detail(_ g: Morning.Gate, wait: Int?) -> String {
        switch g {
        case .free: return String(localized: "No wait today")
        case .afterTablet: return String(localized: "\(Fmt.minutes(wait ?? 0)) after the tablet")
        case .opens(let at): return String(localized: "From \(Fmt.time(at))")
        case .open(let since): return String(localized: "Fine since \(Fmt.time(since))")
        case .askPharmacist: return String(localized: "Several hours apart. Ask your pharmacist how many, then enter it in My tablet.")
        }
    }

    // MARK: Actions

    @ViewBuilder
    private func actions(_ m: Morning) -> some View {
        VStack(spacing: 8) {
            switch m.tablet {
            case .due(_, let overdue):
                if overdue { Text(missedText).font(.subheadline).foregroundStyle(Palette.onDawn).noteBox() }
                Button { store.take(); now = Date() } label: { Text("I took it now") }
                    .buttonStyle(PrimaryButton())
                    .sensoryFeedback(.success, trigger: store.days[day]?.takenAt)
                    .accessibilityIdentifier("take")
                HStack(spacing: 16) {
                    Button { editing = .tablet } label: { Text("I took it earlier") }
                    Spacer(minLength: 0)
                    Button { store.skip(day: day); now = Date() } label: { Text("Skip today") }
                }
                .buttonStyle(QuietButton())
            case .taken:
                if store.days[day]?.mineralsAt == nil {
                    Button { editing = .minerals } label: { Text("Add calcium or iron") }.buttonStyle(QuietButton())
                }
                HStack(spacing: 16) {
                    Button { editing = .tablet } label: { Text("Change time") }
                    Spacer(minLength: 0)
                    undo
                }
                .buttonStyle(QuietButton())
            case .skipped: undo.buttonStyle(QuietButton())
            case .noneToday: EmptyView()
            }
        }
    }

    private var undo: some View {
        Button { store.undo(day: day); now = Date() } label: { Text("Undo") }
    }

    private var missedText: String {
        switch store.profile.rules.missed {
        case .continueAsUsual:
            return String(localized: "Forgot it? The German patient information says to carry on with the next tablet at the usual time and never take a double amount.")
        case .takeWhenRemembered:
            return String(localized: "Forgot it? The NHS says to take it when you remember, unless your next one is nearly due. Never take 2 at once.")
        case .notStated:
            return String(localized: "Forgot it? Ask your pharmacist what to do today. Never take 2 at once.")
        }
    }

    private var mineralNote: String? {
        guard let spacing = store.mineralSpacing(day: day), let at = store.days[day]?.mineralsAt else { return nil }
        switch spacing {
        case .fine: return String(localized: "Calcium or iron at \(Fmt.time(at)).")
        case .tooClose(let gap, let wait):
            return String(localized: "Calcium or iron at \(Fmt.time(at)): \(Fmt.minutes(gap)) from the tablet, your wait is \(Fmt.minutes(wait)). It is noted for your doctor.")
        case .unknown: return String(localized: "Calcium or iron at \(Fmt.time(at)). Your leaflet gives no exact number of hours for this, so ask your pharmacist.")
        }
    }
}

private extension View {
    func noteBox() -> some View {
        padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.dawn, in: RoundedRectangle(cornerRadius: 12))
    }
}

/// One stop on the morning line.
private struct Stop: View {
    let symbol: String
    let title: LocalizedStringKey
    let detail: String
    var until: Date? = nil
    let reached: Bool
    let last: Bool
    @ScaledMetric(relativeTo: .headline) private var size = 44.0

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(reached ? Palette.onDawn : Palette.soft)
                .frame(width: size, height: size)
                .background(reached ? Palette.dawn : Palette.page, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).font(.body).foregroundStyle(Palette.soft)
                if let until, until > Date() {
                    Text(timerInterval: Date()...until, countsDown: true)
                        .font(.title2.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(Palette.action)
                }
            }
            .padding(.bottom, last ? 0 : 24)
            Spacer(minLength: 0)
        }
        .background(alignment: .topLeading) {
            if !last {
                Rectangle().fill(reached ? Palette.dawn : Palette.line)
                    .frame(width: 4).padding(.leading, size / 2 - 2).padding(.top, size)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct TimeSheet: View {
    @Environment(\.dismiss) private var dismiss
    let what: MorningView.EditedTime
    let day: String
    @State var time: Date
    let save: (Date) -> Void

    init(what: MorningView.EditedTime, day: String, initial: Date, save: @escaping (Date) -> Void) {
        self.what = what
        self.day = day
        _time = State(initialValue: initial)
        self.save = save
    }

    var body: some View {
        VStack(spacing: 16) {
            Group {
                if what == .tablet { Text("When did you take the tablet?") } else { Text("When did you take calcium or iron?") }
            }
            .font(.title3.bold()).multilineTextAlignment(.center)
            // Today only, and not in the future.
            DatePicker(selection: $time, in: (DayKey.date(day) ?? .distantPast)...Date(), displayedComponents: .hourAndMinute) { Text("Time") }
                .datePickerStyle(.wheel).labelsHidden()
            Button { save(time); dismiss() } label: { Text("Save") }.buttonStyle(PrimaryButton())
            Button { dismiss() } label: { Text("Cancel") }.buttonStyle(QuietButton())
        }
        .padding(16)
        .presentationDetents([.medium, .large])
    }
}
