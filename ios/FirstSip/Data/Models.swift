import Foundation
import MorningCore
import SwiftData

/// Every property is optional or has a default, nothing is unique and there are no relationships,
/// so the store can sync through iCloud later without a migration that drops data.
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [Profile.self, DayLog.self, DoseRow.self, LabRow.self] }

    @Model
    final class Profile {
        var createdAt: Date = Date()
        var onboarded: Bool = false
        var countryRaw: String = "de"
        var doseHour: Int = 7
        var doseMinute: Int = 0
        /// Nil: follow the leaflet.
        var foodWait: Int? = nil
        var coffeeWait: Int? = nil
        var mineralsWait: Int? = nil
        var remindTablet: Bool = false
        var remindWaits: Bool = false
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
        var createdAt: Date = Date()
        var deletedAt: Date? = nil

        init(from: String, schedule: Data) {
            self.from = from
            self.schedule = schedule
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
}

typealias Profile = SchemaV1.Profile
typealias DayLog = SchemaV1.DayLog
typealias DoseRow = SchemaV1.DoseRow
typealias LabRow = SchemaV1.LabRow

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

enum Persistence {
    static func makeContainer(inMemory: Bool) throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        return try ModelContainer(for: schema, configurations: [
            ModelConfiguration("FirstSip", schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none),
        ])
    }
}
