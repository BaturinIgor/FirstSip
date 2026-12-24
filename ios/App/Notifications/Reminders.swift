import ActivityKit
import Foundation
import MorningCore
import UserNotifications

/// Replaces the app's pending notifications with the current plan. Safe to call often.
@MainActor
enum ReminderScheduler {
    private static let prefix = "morgentakt."
    static let tabletCategory = "tablet"
    static let takenAction = "taken"
    private static var running = false
    private static var again = false

    static func askPermission(_ store: Store) async -> Bool {
        let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        if ok { await sync(store) }
        return ok
    }

    /// The reminder's own button, so logging needs no visit to the app.
    static func registerActions() {
        let taken = UNNotificationAction(identifier: takenAction, title: String(localized: "Taken"), options: [])
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: tabletCategory, actions: [taken], intentIdentifiers: [], options: []),
        ])
    }

    /// Never asks for permission. Overlapping calls run one after another, so an old plan can't land on a new one.
    static func sync(_ store: Store) async {
        if running { again = true; return }
        running = true
        defer { running = false }
        repeat {
            again = false
            await replace(plan(store), evening: store.profile.evening, details: store.profile.remindDetails)
        } while again
    }

    private static func plan(_ store: Store) -> ReminderPlan {
        let p = store.profile, now = Date(), today = DayKey.of(now)
        return ReminderPlan.make(.init(
            today: today, hour: p.doseHour, minute: p.doseMinute, periods: store.periods,
            loggedDays: store.loggedDays, takenAtToday: store.days[today]?.takenAt, waits: p.waits, rules: p.rules,
            // The blood test reminder belongs to the tablet reminder switch.
            bloodTest: p.remindTablet ? p.bloodTestDay : nil, takesBiotin: p.takesBiotin,
            remindTablet: p.remindTablet, remindWaits: p.remindWaits && !p.evening,
            secondAfter: p.remindTablet ? p.secondReminder : nil,
            stockRunsOut: p.remindStock ? store.runOut(now: now)?.day : nil), now: now)
    }

    private static func replace(_ plan: ReminderPlan, evening: Bool, details: Bool) async {
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .authorized else { return }
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        for item in plan.items {
            let (title, body) = words(item.kind, evening: evening, details: details)
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            switch item.kind {
            case .tablet, .notLogged: content.categoryIdentifier = tabletCategory
            default: break
            }
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: item.at)
            try? await center.add(UNNotificationRequest(identifier: prefix + item.id, content: content,
                                                        trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
    }

    /// No medicine name, ever. Without `details` also no amount, stock or appointment: a locked phone is not private.
    static func words(_ kind: ReminderPlan.Kind, evening: Bool = false, details: Bool = false) -> (title: String, body: String) {
        let app = "Morgentakt"
        switch kind {
        case .tablet(let dose):
            guard details else { return (app, evening ? String(localized: "Your reminder.") : String(localized: "Your morning reminder.")) }
            let title = evening ? String(localized: "Your tablet") : String(localized: "Your morning tablet")
            if let dose { return (title, String(localized: "Today: \(Fmt.number(dose)).")) }
            return (title, evening ? String(localized: "As your doctor told you.") : String(localized: "With water, before breakfast."))
        case .notLogged:
            // Says what the app knows, never what to do: the tablet may be taken and simply not logged.
            guard details else { return (app, String(localized: "Nothing is logged for today yet.")) }
            return (String(localized: "Not logged yet"), String(localized: "Today's tablet has no entry yet."))
        case .stockLow(let days):
            guard details else { return (app, String(localized: "A note about your stock is in the app.")) }
            return (String(localized: "Tablets for about \(days) more days"), String(localized: "By your own count. Time to think of a new prescription."))
        case .breakfast: return (String(localized: "The wait for breakfast is over"), String(localized: "By your own times."))
        case .coffee: return (String(localized: "The wait for coffee is over"), String(localized: "By your own times."))
        case .minerals:
            guard details else { return (app, String(localized: "Your wait is over.")) }
            return (String(localized: "The wait for calcium and iron is over"), String(localized: "By your own times."))
        case .bloodTestTomorrow(let biotin):
            guard details else { return (app, String(localized: "You have an appointment tomorrow.")) }
            return (String(localized: "Blood test tomorrow"),
                    biotin ? String(localized: "You noted that you take biotin. Ask your practice or lab about it before the test.")
                           : String(localized: "Ask your practice whether to take the tablet before or after the blood draw."))
        case .stopBiotin:
            guard details else { return (app, String(localized: "A note about your appointment is in the app.")) }
            return (String(localized: "Blood test soon"), String(localized: "You noted that you take biotin. Ask your practice or lab about it before the test."))
        }
    }
}

/// Handles the "Taken" button on a reminder. Set as the delegate before the app finishes launching.
final class NotificationActions: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationActions()

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == ReminderScheduler.takenAction else { return }
        await MainActor.run { Store.current?.quickTake() }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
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
