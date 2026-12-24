import ActivityKit
import SwiftUI
import WidgetKit

@main
struct MorgentaktWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        LockWidget()
        WaitLiveActivity()
    }
}

private let deep = Color(red: 0.05, green: 0.08, blue: 0.11)
private let glow = Color(red: 0.95, green: 0.78, blue: 0.36)

struct WaitLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WaitAttributes.self) { context in
            LockScreenWait(state: context.state, over: context.isStale)
                .padding(16)
                .activityBackgroundTint(deep)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "cup.and.saucer.fill").font(.title2).foregroundStyle(glow).accessibilityHidden(true)
                }
                DynamicIslandExpandedRegion(.trailing) { countdown(s).font(.title2.weight(.bold)) }
                DynamicIslandExpandedRegion(.bottom) { GateTimes(state: s) }
            } compactLeading: {
                Image(systemName: "cup.and.saucer.fill").foregroundStyle(glow)
            } compactTrailing: {
                countdown(s).frame(maxWidth: 48)
            } minimal: {
                Image(systemName: "cup.and.saucer.fill").foregroundStyle(glow)
            }
            .keylineTint(glow)
        }
    }

    private func countdown(_ s: WaitAttributes.ContentState) -> some View {
        Text(timerInterval: s.takenAt...max(s.endsAt, s.takenAt), countsDown: true)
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
                Text(timerInterval: state.takenAt...max(state.endsAt, state.takenAt), countsDown: true)
                    .font(.largeTitle.weight(.bold)).monospacedDigit()
                ProgressView(timerInterval: state.takenAt...max(state.endsAt, state.takenAt), countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(glow)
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
            Text("Breakfast and coffee from \(Clock.time(state.foodAt))").font(.subheadline)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("Breakfast from \(Clock.time(state.foodAt))")
                Text("Coffee from \(Clock.time(state.coffeeAt))")
            }
            .font(.subheadline)
        }
    }
}
