import ActivityKit
import Foundation
import MorningCore
import UserNotifications

/// Replaces the app's pending notifications with the current plan. Safe to call often.
@MainActor
enum ReminderScheduler {
    private static let prefix = "firstsip."
    private static var running = false
    private static var again = false

    static func askPermission(_ store: Store) async -> Bool {
        let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        if ok { await sync(store) }
        return ok
    }

    /// Never asks for permission. Overlapping calls run one after another, so an old plan can't land on a new one.
    static func sync(_ store: Store) async {
        if running { again = true; return }
        running = true
        defer { running = false }
        repeat {
            again = false
            await replace(plan(store))
        } while again
    }

    private static func plan(_ store: Store) -> ReminderPlan {
        let p = store.profile, now = Date(), today = DayKey.of(now)
        return ReminderPlan.make(.init(
            today: today, hour: p.doseHour, minute: p.doseMinute, periods: store.periods,
            loggedDays: Set(store.days.filter { $0.value.takenAt != nil || $0.value.skipped }.keys),
            takenAtToday: store.days[today]?.takenAt, waits: p.waits, rules: p.rules,
            // The blood test reminder belongs to the tablet reminder switch.
            bloodTest: p.remindTablet ? p.bloodTestDay : nil, takesBiotin: p.takesBiotin,
            remindTablet: p.remindTablet, remindWaits: p.remindWaits), now: now)
    }

    private static func replace(_ plan: ReminderPlan) async {
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .authorized else { return }
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        for item in plan.items {
            let (title, body) = words(item.kind)
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: item.at)
            try? await center.add(UNNotificationRequest(identifier: prefix + item.id, content: content,
                                                        trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
    }

    /// No medicine name: a locked phone is not private.
    static func words(_ kind: ReminderPlan.Kind) -> (title: String, body: String) {
        switch kind {
        case .tablet(let dose):
            let body = dose.map { String(localized: "Today: \(Fmt.number($0)). With water, before breakfast.") }
                ?? String(localized: "With water, before breakfast.")
            return (String(localized: "Your morning tablet"), body)
        case .breakfast: return (String(localized: "Time for breakfast"), String(localized: "Your wait after the tablet is over."))
        case .coffee: return (String(localized: "Time for coffee"), String(localized: "Your wait after the tablet is over."))
        case .minerals: return (String(localized: "Calcium and iron are fine now"), String(localized: "Your wait after the tablet is over."))
        case .bloodTestTomorrow(let biotin):
            return (String(localized: "Blood test tomorrow"),
                    biotin ? String(localized: "Tell the lab or practice that you take biotin.")
                           : String(localized: "Ask your practice whether to take the tablet before or after the blood draw."))
        case .stopBiotin(let days):
            return (String(localized: "Blood test soon"), String(localized: "The US label says to stop biotin at least \(days) days before the test."))
        }
    }
}

/// The Lock Screen timer. Does nothing where Live Activities are off.
@MainActor
enum WaitActivityController {
    static func start(takenAt: Date, waits: Waits, now: Date = Date()) {
        end()
        let state = WaitAttributes.ContentState(takenAt: takenAt, foodAt: takenAt.addingTimeInterval(Double(waits.food) * 60),
                                                coffeeAt: takenAt.addingTimeInterval(Double(waits.coffee) * 60))
        guard state.endsAt > now, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        _ = try? Activity.request(attributes: WaitAttributes(), content: ActivityContent(state: state, staleDate: state.endsAt), pushType: nil)
    }

    static func end() {
        for activity in Activity<WaitAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
