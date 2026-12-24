import AppIntents
import MorningCore
import SwiftUI
import WidgetKit

struct TodayEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry { TodayEntry(date: Date(), snapshot: .placeholder) }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        completion(TodayEntry(date: Date(), snapshot: context.isPreview ? .placeholder : WidgetSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let now = Date()
        let snapshot = WidgetSnapshot.load()
        var entries = [TodayEntry(date: now, snapshot: snapshot)]
        if let snapshot {
            // One entry per moment the answer changes: a wait ends, a new day starts.
            var t = now
            for _ in 0..<6 {
                let next = snapshot.nextChange(after: t)
                guard next > t else { break }
                entries.append(TodayEntry(date: next, snapshot: snapshot))
                t = next
            }
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

/// Home Screen: what is possible now, and the Taken button.
struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "today", provider: TodayProvider()) { entry in
            TodaySmall(entry: entry).containerBackground(for: .widget) { Palette.page }
        }
        .configurationDisplayName("Today")
        .description("Shows when breakfast and coffee come, and logs the tablet with one tap.")
        .supportedFamilies([.systemSmall])
    }
}

/// Lock Screen: the next time, without a dose.
struct LockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "lock", provider: TodayProvider()) { entry in
            LockLine(entry: entry).containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Next time")
        .description("Shows on the Lock Screen when your wait ends.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline])
    }
}

private struct TodaySmall: View {
    let entry: TodayEntry

    var body: some View {
        if let s = entry.snapshot, s.onboarded {
            content(s, s.morning(now: entry.date))
        } else {
            Text("Open the app to set it up").font(.subheadline).foregroundStyle(Palette.text)
        }
    }

    @ViewBuilder
    private func content(_ s: WidgetSnapshot, _ m: Morning) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            switch m.tablet {
            case .due(let at, _):
                Text("Tablet").font(.headline).foregroundStyle(Palette.text)
                Text(verbatim: Clock.time(at)).font(.subheadline).monospacedDigit().foregroundStyle(Palette.soft)
                Spacer(minLength: 0)
                Button(intent: TakeTabletIntent()) {
                    Text("Taken").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.borderedProminent).tint(Palette.action)
            case .taken(let at):
                if s.evening {
                    Label { Text("Logged at \(Clock.time(at))") } icon: { Image(systemName: "checkmark.circle.fill") }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.text)
                } else {
                    gate(Text("Breakfast"), m.food, now: entry.date)
                    if s.waits.coffee != s.waits.food { gate(Text("Coffee"), m.coffee, now: entry.date) }
                }
                Spacer(minLength: 0)
            case .skipped:
                Text("Skipped").font(.headline).foregroundStyle(Palette.text)
                Spacer(minLength: 0)
            case .noneToday:
                Text("No tablet today").font(.headline).foregroundStyle(Palette.text)
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func gate(_ title: Text, _ g: Morning.Gate, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            title.font(.caption).foregroundStyle(Palette.soft)
            switch g {
            case .opens(let at):
                Text("From \(Clock.time(at))").font(.headline).monospacedDigit().foregroundStyle(Palette.text)
            case .open:
                Label { Text("Wait over") } icon: { Image(systemName: "checkmark") }.font(.headline).foregroundStyle(Palette.text)
            default:
                EmptyView()
            }
        }
    }
}

private struct LockLine: View {
    let entry: TodayEntry

    var body: some View {
        if let s = entry.snapshot, s.onboarded {
            line(s.morning(now: entry.date), evening: s.evening)
        } else {
            Text(verbatim: "Morgentakt")
        }
    }

    private func line(_ m: Morning, evening: Bool) -> Text {
        switch m.tablet {
        case .due(let at, _): return Text("Tablet at \(Clock.time(at))")
        case .skipped, .noneToday: return Text("No wait today")
        case .taken(let at):
            if evening { return Text("Logged at \(Clock.time(at))") }
            switch (m.food, m.coffee) {
            case (.opens(let f), _): return Text("Breakfast from \(Clock.time(f))")
            case (_, .opens(let c)): return Text("Coffee from \(Clock.time(c))")
            default: return Text("The wait is over")
            }
        }
    }
}
