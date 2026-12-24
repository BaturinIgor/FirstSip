import Foundation
import MorningCore
import Security

/// What the widgets show, written by the app after every change.
///
/// The store stays in the app's own container. Widgets read this small copy from a keychain group the app and
/// the widget extension share (an App Group has to be registered by hand and broke TestFlight signing before).
/// It holds times and amounts only: no medicine name, no lab values.
struct WidgetSnapshot: Codable, Equatable {
    static let keychainGroup = "46V47ZSX5V.com.morgentakt.app.shared"
    private static let account = "widget-snapshot.v1"

    var onboarded: Bool
    var evening: Bool
    var hour: Int
    var minute: Int
    var waits: Waits
    /// Dose for today and the next days, by day key. 0: no tablet that day.
    var doses: [String: Double]
    var unit: String
    /// The log of `day`. After midnight it no longer applies.
    var day: String
    var takenAt: Date?
    var skipped: Bool

    static let placeholder = WidgetSnapshot(onboarded: true, evening: false, hour: 7, minute: 0, waits: Waits(food: 30, coffee: 30, minerals: 120),
                                            doses: [:], unit: "µg", day: "", takenAt: nil, skipped: false)

    func morning(now: Date, calendar: Calendar = .current) -> Morning {
        let today = DayKey.of(now, calendar: calendar)
        let same = today == day
        return Morning.make(.init(day: today, dose: doses[today] ?? (doses.isEmpty ? 1 : 0), hour: hour, minute: minute,
                                  takenAt: same ? takenAt : nil, skipped: same && skipped, waits: waits), now: now, calendar: calendar)
    }

    /// When the widget should look again.
    func nextChange(after now: Date, calendar: Calendar = .current) -> Date {
        let midnight = DayKey.adding(1, to: DayKey.of(now, calendar: calendar), calendar: calendar).flatMap { DayKey.date($0, calendar: calendar) }
            ?? now.addingTimeInterval(3600)
        return min(morning(now: now, calendar: calendar).nextChange(after: now) ?? midnight, midnight)
    }

    // MARK: Storage

    static func load() -> WidgetSnapshot? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// True when something changed, so widgets reload only when needed.
    @discardableResult
    func save() -> Bool {
        guard Self.load() != self, let data = try? JSONEncoder().encode(self) else { return false }
        let attrs: [String: Any] = [kSecValueData as String: data,
                                    kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(Self.query as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound {
            return SecItemAdd(Self.query.merging(attrs) { $1 } as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.morgentakt.app.widgets",
         kSecAttrAccount as String: account,
         kSecAttrAccessGroup as String: keychainGroup]
    }
}
