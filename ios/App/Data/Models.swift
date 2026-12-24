import Foundation
import MorningCore
import SwiftData

/// Every property is optional or has a default, nothing is unique and there are no relationships.
/// Changes to a shipped model only ever add.
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [Profile.self, DayLog.self, DoseRow.self, LabRow.self, CheckInRow.self, QuestionRow.self, StockRow.self]
    }

    @Model
    final class Profile {
        var createdAt: Date = Date()
        var onboarded: Bool = false
        var countryRaw: String = "de"
        var doseHour: Int = 7
        var doseMinute: Int = 0
        /// The doctor said to take it in the evening. The leaflets give no waits for that, so the app shows none.
        var evening: Bool = false
        /// Nil: follow the leaflet.
        var foodWait: Int? = nil
        var coffeeWait: Int? = nil
        var mineralsWait: Int? = nil
        var remindTablet: Bool = false
        /// Minutes after the usual time for a second note when nothing is logged. Nil: off.
        var secondReminder: Int? = nil
        var remindWaits: Bool = false
        var remindStock: Bool = false
        /// Reminders say what they are about (amount, stock, appointment). Off: a locked phone shows none of it.
        var remindDetails: Bool = false
        var bloodTestDay: String? = nil
        var takesBiotin: Bool = false

        init() {}
    }

    @Model
    final class DayLog {
        var day: String = ""
        var takenAt: Date? = nil
        var skipped: Bool = false
        /// Calcium or iron.
        var mineralsAt: Date? = nil
        var updatedAt: Date = Date()

        init(day: String) { self.day = day }
    }

    @Model
    final class DoseRow {
        var from: String = ""
        /// JSON of `DoseSchedule`.
        var schedule: Data = Data()
        /// Product or maker as printed on the pack. Free text.
        var maker: String = ""
        var createdAt: Date = Date()
        var deletedAt: Date? = nil

        init(from: String, schedule: Data, maker: String) {
            self.from = from
            self.schedule = schedule
            self.maker = maker
        }
    }

    @Model
    final class LabRow {
        var day: String = ""
        var kindRaw: String = "tsh"
        var value: Double = 0
        var unit: String = ""
        var low: Double? = nil
        var high: Double? = nil
        var createdAt: Date = Date()
        var deletedAt: Date? = nil

        init(_ v: LabValue) {
            day = v.day
            kindRaw = v.kind.rawValue
            value = v.value
            unit = v.unit
            low = v.low
            high = v.high
        }
    }

    @Model
    final class CheckInRow {
        var day: String = ""
        var energy: Int? = nil
        var mood: Int? = nil
        var sleep: Int? = nil
        var warmth: Int? = nil
        var note: String = ""
        var updatedAt: Date = Date()

        init(day: String) { self.day = day }
    }

    @Model
    final class QuestionRow {
        var text: String = ""
        var createdAt: Date = Date()
        var doneAt: Date? = nil
        var deletedAt: Date? = nil

        init(text: String) { self.text = text }
    }

    @Model
    final class StockRow {
        var strength: Double = 0
        var count: Int = 0
        var countedAt: Date = Date()
        var deletedAt: Date? = nil

        init(strength: Double, count: Int) {
            self.strength = strength
            self.count = count
        }
    }
}

typealias Profile = SchemaV1.Profile
typealias DayLog = SchemaV1.DayLog
typealias DoseRow = SchemaV1.DoseRow
typealias LabRow = SchemaV1.LabRow
typealias CheckInRow = SchemaV1.CheckInRow
typealias QuestionRow = SchemaV1.QuestionRow
typealias StockRow = SchemaV1.StockRow

extension Profile {
    var country: LeafletCountry {
        get { LeafletCountry(rawValue: countryRaw) ?? .de }
        set { countryRaw = newValue.rawValue }
    }

    var rules: LeafletRules { .of(country) }

    var waits: Waits {
        let base = Waits(rules: rules)
        return Waits(food: foodWait ?? base.food, coffee: coffeeWait ?? base.coffee, minerals: mineralsWait ?? base.minerals)
    }
}

extension DoseRow {
    /// Nil when the row was written by a newer version this one can't read. The row itself is kept.
    var period: DosePeriod? {
        (try? JSONDecoder().decode(DoseSchedule.self, from: schedule)).map { DosePeriod(from: from, schedule: $0) }
    }
}

extension LabRow {
    var lab: LabValue? {
        LabKind(rawValue: kindRaw).map { LabValue(day: day, kind: $0, value: value, unit: unit, low: low, high: high) }
    }
}

extension CheckInRow {
    var checkIn: CheckIn {
        var v: [CheckIn.Scale: Int] = [:]
        v[.energy] = energy
        v[.mood] = mood
        v[.sleep] = sleep
        v[.warmth] = warmth
        return CheckIn(day: day, values: v, note: note)
    }

    func set(_ c: CheckIn) {
        energy = c.values[.energy]
        mood = c.values[.mood]
        sleep = c.values[.sleep]
        warmth = c.values[.warmth]
        note = c.note
        updatedAt = Date()
    }
}

extension StockRow {
    var pack: StockPack { StockPack(strength: strength, count: count, countedAt: countedAt) }
}

enum Persistence {
    static func makeContainer(inMemory: Bool) throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        return try ModelContainer(for: schema, configurations: [
            ModelConfiguration("Morgentakt", schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none),
        ])
    }
}
