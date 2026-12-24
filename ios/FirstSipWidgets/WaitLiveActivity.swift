import ActivityKit
import SwiftUI
import WidgetKit

@main
struct FirstSipWidgets: WidgetBundle {
    var body: some Widget { WaitLiveActivity() }
}

private let night = Color(red: 0.13, green: 0.17, blue: 0.31)
private let dawn = Color(red: 0.98, green: 0.76, blue: 0.52)

struct WaitLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WaitAttributes.self) { context in
            LockScreenWait(state: context.state, over: context.isStale)
                .padding(16)
                .activityBackgroundTint(night)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "cup.and.saucer.fill").font(.title2).foregroundStyle(dawn).accessibilityHidden(true)
                }
                DynamicIslandExpandedRegion(.trailing) { countdown(s).font(.title2.weight(.bold)) }
                DynamicIslandExpandedRegion(.bottom) { GateTimes(state: s) }
            } compactLeading: {
                Image(systemName: "cup.and.saucer.fill").foregroundStyle(dawn)
            } compactTrailing: {
                countdown(s).frame(maxWidth: 48)
            } minimal: {
                Image(systemName: "cup.and.saucer.fill").foregroundStyle(dawn)
            }
            .keylineTint(dawn)
        }
    }

    private func countdown(_ s: WaitAttributes.ContentState) -> some View {
        Text(timerInterval: s.takenAt...s.endsAt, countsDown: true)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
    }
}

private struct LockScreenWait: View {
    let state: WaitAttributes.ContentState
    let over: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if over {
                Text("The wait is over").font(.title2.weight(.bold))
            } else {
                Text(timerInterval: state.takenAt...state.endsAt, countsDown: true)
                    .font(.largeTitle.weight(.bold)).monospacedDigit()
                ProgressView(timerInterval: state.takenAt...state.endsAt, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(dawn)
            }
            GateTimes(state: state)
        }
        .foregroundStyle(.white)
    }
}

private struct GateTimes: View {
    let state: WaitAttributes.ContentState

    var body: some View {
        if state.foodAt == state.coffeeAt {
            Text("Breakfast and coffee from \(state.foodAt.formatted(date: .omitted, time: .shortened))").font(.subheadline)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("Breakfast from \(state.foodAt.formatted(date: .omitted, time: .shortened))")
                Text("Coffee from \(state.coffeeAt.formatted(date: .omitted, time: .shortened))")
            }
            .font(.subheadline)
        }
    }
}
