import Foundation
import MorningCore
import Observation
import SwiftData

/// All reads and writes go through here, so the rules for duplicates, deletes and saving live in one place.
@MainActor
@Observable
final class Store {
    @ObservationIgnored let context: ModelContext
    /// Off for tests and screenshots: no notifications and no Lock Screen timer.
    @ObservationIgnored let live: Bool
    private(set) var profile: Profile
    private(set) var periods: [DosePeriod] = []
    private(set) var labs: [LabRow] = []
    private(set) var days: [String: DayLog] = [:]
    /// Set when a save fails, so the screen can say so instead of pretending.
    private(set) var saveFailed = false

    init(context: ModelContext, live: Bool = true) {
        self.context = context
        self.live = live
        let found = (try? context.fetch(FetchDescriptor<Profile>(sortBy: [SortDescriptor(\.createdAt)])))?.first
        if let found {
            profile = found
        } else {
            let p = Profile()
            context.insert(p)
            profile = p
        }
        reload()
    }

    func reload() {
        let rows = (try? context.fetch(FetchDescriptor<DoseRow>(predicate: #Predicate { $0.deletedAt == nil },
                                                               sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        periods = rows.compactMap(\.period)
        labs = (try? context.fetch(FetchDescriptor<LabRow>(predicate: #Predicate { $0.deletedAt == nil },
                                                          sortBy: [SortDescriptor(\.day, order: .reverse)]))) ?? []
        // A sync can leave two rows for one day. The latest one wins; the other stays in the store.
        let logs = (try? context.fetch(FetchDescriptor<DayLog>(sortBy: [SortDescriptor(\.updatedAt)]))) ?? []
        days = Dictionary(logs.map { ($0.day, $0) }, uniquingKeysWith: { $1 })
    }

    // MARK: Reading

    func morning(now: Date) -> Morning {
        let day = DayKey.of(now)
        let log = days[day]
        return Morning.make(.init(day: day, dose: dose(on: day), hour: profile.doseHour, minute: profile.doseMinute,
                                  takenAt: log?.takenAt, skipped: log?.skipped ?? false, waits: profile.waits), now: now)
    }

    func dose(on day: String) -> Double { DoseHistory.dose(on: day, in: periods) ?? 0 }

    func currentPeriod(now: Date = Date()) -> DosePeriod? { DoseHistory.period(on: DayKey.of(now), in: periods) }

    func mineralSpacing(day: String) -> MineralSpacing? {
        guard let log = days[day], let t = log.takenAt, let m = log.mineralsAt else { return nil }
        return MineralSpacing.check(tablet: t, minerals: m, waits: profile.waits, rules: profile.rules)
    }

    func summary(now: Date = Date()) -> VisitSummary {
        VisitSummary.make(days: days.mapValues { .init(takenAt: $0.takenAt, skipped: $0.skipped, mineralsAt: $0.mineralsAt) },
                          periods: periods, labs: labs.compactMap(\.lab), waits: profile.waits, rules: profile.rules, today: DayKey.of(now))
    }

    // MARK: Writing

    private func change(_ day: String, _ edit: (DayLog) -> Void) {
        let log = days[day] ?? {
            let new = DayLog(day: day)
            context.insert(new)
            return new
        }()
        edit(log)
        log.updatedAt = Date()
        commit()
    }

    func take(at time: Date = Date()) {
        change(DayKey.of(time)) { $0.takenAt = time; $0.skipped = false }
        if live { WaitActivityController.start(takenAt: time, waits: profile.waits) }
    }

    func skip(day: String) { change(day) { $0.takenAt = nil; $0.skipped = true } }

    func undo(day: String) {
        change(day) { $0.takenAt = nil; $0.skipped = false }
        if live { WaitActivityController.end() }
    }

    func setMinerals(day: String, at time: Date?) { change(day) { $0.mineralsAt = time } }

    func addDose(from day: String, _ schedule: DoseSchedule) {
        guard schedule.isValid, let data = try? JSONEncoder().encode(schedule) else { return }
        context.insert(DoseRow(from: day, schedule: data))
        commit()
    }

    func addLab(_ value: LabValue) {
        context.insert(LabRow(value))
        commit()
    }

    func deleteLab(_ row: LabRow) {
        row.deletedAt = Date()
        commit()
    }

    func update(_ edit: (Profile) -> Void) {
        edit(profile)
        commit()
    }

    private func commit() {
        do {
            try context.save()
            saveFailed = false
        } catch {
            saveFailed = true
        }
        reload()
        if live { Task { await ReminderScheduler.sync(self) } }
    }
}
