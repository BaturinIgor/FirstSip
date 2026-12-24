import Foundation
import MorningCore
import Observation
import SwiftData
import WidgetKit

/// All reads and writes go through here, so the rules for duplicates, deletes and saving live in one place.
@MainActor
@Observable
final class Store {
    /// The store the app opened, for the reminder's button, widgets and Shortcuts.
    @ObservationIgnored static var current: Store?

    /// Kept so the container lives as long as the store.
    @ObservationIgnored let container: ModelContainer
    @ObservationIgnored var context: ModelContext { container.mainContext }
    /// Off for tests and screenshots: no notifications, no Lock Screen timer, no widget copy.
    @ObservationIgnored let live: Bool
    private(set) var profile: Profile
    private(set) var doses: [DoseRow] = []
    private(set) var periods: [DosePeriod] = []
    private(set) var labs: [LabRow] = []
    private(set) var days: [String: DayLog] = [:]
    private(set) var checkIns: [String: CheckIn] = [:]
    private(set) var questions: [QuestionRow] = []
    private(set) var stock: [StockRow] = []
    /// Set when a save fails, so the screen can say so instead of pretending.
    private(set) var saveFailed = false

    init(container: ModelContainer, live: Bool = true) {
        self.container = container
        self.live = live
        let context = container.mainContext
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

    private func fetch<T: PersistentModel>(_ d: FetchDescriptor<T>) -> [T] { (try? context.fetch(d)) ?? [] }

    func reload() {
        doses = fetch(FetchDescriptor<DoseRow>(predicate: #Predicate { $0.deletedAt == nil }, sortBy: [SortDescriptor(\.createdAt)]))
        periods = doses.compactMap(\.period)
        labs = fetch(FetchDescriptor<LabRow>(predicate: #Predicate { $0.deletedAt == nil }, sortBy: [SortDescriptor(\.day, order: .reverse)]))
        // Two rows for one day should not happen; if they do, the latest one wins and the other stays in the store.
        days = Dictionary(fetch(FetchDescriptor<DayLog>(sortBy: [SortDescriptor(\.updatedAt)])).map { ($0.day, $0) }, uniquingKeysWith: { $1 })
        checkIns = Dictionary(fetch(FetchDescriptor<CheckInRow>(sortBy: [SortDescriptor(\.updatedAt)])).map { ($0.day, $0.checkIn) },
                              uniquingKeysWith: { $1 }).filter { !$0.value.isEmpty }
        questions = fetch(FetchDescriptor<QuestionRow>(predicate: #Predicate { $0.deletedAt == nil }, sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))
        // The newest count of each strength.
        let rows = fetch(FetchDescriptor<StockRow>(predicate: #Predicate { $0.deletedAt == nil }, sortBy: [SortDescriptor(\.countedAt)]))
        stock = Dictionary(rows.map { ($0.strength, $0) }, uniquingKeysWith: { $1 }).values.sorted { $0.strength < $1.strength }
    }

    // MARK: Reading

    func morning(now: Date) -> Morning {
        let day = DayKey.of(now)
        let log = days[day]
        return Morning.make(.init(day: day, dose: dose(on: day), hour: profile.doseHour, minute: profile.doseMinute,
                                  takenAt: log?.takenAt, skipped: log?.skipped ?? false, waits: profile.waits), now: now)
    }

    func dose(on day: String) -> Double { DoseHistory.dose(on: day, in: periods) ?? 0 }

    var taken: [String: Date] { days.compactMapValues(\.takenAt) }

    var loggedDays: Set<String> { Set(days.filter { $0.value.takenAt != nil || $0.value.skipped }.keys) }

    func mineralSpacing(day: String) -> MineralSpacing? {
        guard let log = days[day], let t = log.takenAt, let m = log.mineralsAt else { return nil }
        return MineralSpacing.check(tablet: t, minerals: m, waits: profile.waits, rules: profile.rules)
    }

    private var summaryDays: [String: VisitSummary.Day] {
        days.mapValues { .init(takenAt: $0.takenAt, skipped: $0.skipped, mineralsAt: $0.mineralsAt) }
    }

    func summary(now: Date = Date(), length: Int = 90) -> VisitSummary {
        VisitSummary.make(days: summaryDays, periods: periods, labs: labs.compactMap(\.lab), waits: profile.waits, rules: profile.rules,
                          today: DayKey.of(now), length: length)
    }

    func week(now: Date = Date()) -> WeekReview? {
        WeekReview.make(days: summaryDays, periods: periods, checkIns: Array(checkIns.values), today: DayKey.of(now))
    }

    func runOut(now: Date = Date()) -> Stock.RunOut? {
        Stock.runsOut(packs: stock.map(\.pack), taken: taken, periods: periods, today: DayKey.of(now))
    }

    func left(_ row: StockRow) -> Int { Stock.left(row.pack, taken: taken, periods: periods) }

    func cards(now: Date = Date()) -> [Card] {
        let today = DayKey.of(now)
        return Card.make(.init(today: today, loggedDays: loggedDays, doseToday: dose(on: today), periods: periods, rules: profile.rules,
                               bloodTest: profile.bloodTestDay, takesBiotin: profile.takesBiotin, latestLabDay: labs.map(\.day).max(),
                               runOut: runOut(now: now)))
    }

    /// Strengths in the schedules from today on, for the stock list.
    func strengthsInUse(now: Date = Date()) -> [Double] {
        let today = DayKey.of(now)
        var found = Set<Double>()
        for n in 0..<14 {
            if let d = DayKey.adding(n, to: today) { found.insert(dose(on: d)) }
        }
        return found.filter { $0 > 0 }.sorted()
    }

    // MARK: Day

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
        if live, !profile.evening, DayKey.of(time) == DayKey.of(Date()) { WaitActivityController.start(takenAt: time, waits: profile.waits) }
    }

    /// From a button outside the app. Logging twice never moves the first time.
    func quickTake(now: Date = Date()) {
        let day = DayKey.of(now)
        guard profile.onboarded, days[day]?.takenAt == nil, dose(on: day) > 0 else { return }
        take(at: now)
    }

    func skip(day: String) { change(day) { $0.takenAt = nil; $0.skipped = true } }

    func undo(day: String) {
        change(day) { $0.takenAt = nil; $0.skipped = false }
        if live { WaitActivityController.end() }
    }

    func setMinerals(day: String, at time: Date?) { change(day) { $0.mineralsAt = time } }

    // MARK: Everything else

    func addDose(from day: String, _ schedule: DoseSchedule, maker: String = "") {
        guard schedule.isValid, let data = try? JSONEncoder().encode(schedule) else { return }
        context.insert(DoseRow(from: day, schedule: data, maker: maker.trimmingCharacters(in: .whitespacesAndNewlines)))
        commit()
    }

    /// The first prescription can't be removed: the app needs one.
    func deleteDose(_ row: DoseRow) {
        guard doses.count > 1 else { return }
        row.deletedAt = Date()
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

    func save(_ checkIn: CheckIn) {
        let day = checkIn.day
        let row = fetch(FetchDescriptor<CheckInRow>(predicate: #Predicate { $0.day == day }, sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])).first ?? {
            let new = CheckInRow(day: day)
            context.insert(new)
            return new
        }()
        row.set(checkIn)
        commit()
    }

    func addQuestion(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        context.insert(QuestionRow(text: t))
        commit()
    }

    func toggle(_ q: QuestionRow) {
        q.doneAt = q.doneAt == nil ? Date() : nil
        commit()
    }

    func delete(_ q: QuestionRow) {
        q.deletedAt = Date()
        commit()
    }

    /// A new count replaces the old one for that strength; the old row is kept as deleted.
    func setStock(strength: Double, count: Int?) {
        for row in stock where row.strength == strength { row.deletedAt = Date() }
        if let count, count >= 0 { context.insert(StockRow(strength: strength, count: count)) }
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
        refreshOutside()
    }

    /// Brings reminders and widgets in line with the store, for example when the app comes to the front.
    func refreshOutside() {
        guard live else { return }
        Task { await ReminderScheduler.sync(self) }
        if widgetSnapshot().save() { WidgetCenter.shared.reloadAllTimelines() }
    }

    func widgetSnapshot(now: Date = Date()) -> WidgetSnapshot {
        let today = DayKey.of(now)
        var ahead: [String: Double] = [:]
        for n in 0..<21 {
            if let d = DayKey.adding(n, to: today) { ahead[d] = dose(on: d) }
        }
        let log = days[today]
        return WidgetSnapshot(onboarded: profile.onboarded, evening: profile.evening, hour: profile.doseHour, minute: profile.doseMinute,
                              waits: profile.waits, doses: ahead, unit: profile.country == .de ? "µg" : "mcg",
                              day: today, takenAt: log?.takenAt, skipped: log?.skipped ?? false)
    }

    // MARK: Backup

    func backup(now: Date = Date()) -> BackupFile {
        let p = profile
        return BackupFile(
            exportedAt: now,
            settings: .init(country: p.countryRaw, doseHour: p.doseHour, doseMinute: p.doseMinute, evening: p.evening, foodWait: p.foodWait,
                            coffeeWait: p.coffeeWait, mineralsWait: p.mineralsWait, bloodTestDay: p.bloodTestDay, takesBiotin: p.takesBiotin),
            days: days.values.sorted { $0.day < $1.day }.map { .init(day: $0.day, takenAt: $0.takenAt, skipped: $0.skipped, mineralsAt: $0.mineralsAt) },
            doses: doses.compactMap { row in row.period.map { .init(period: $0, maker: row.maker) } },
            labs: labs.compactMap(\.lab),
            checkIns: checkIns.values.sorted { $0.day < $1.day },
            questions: questions.map { .init(text: $0.text, createdAt: $0.createdAt, done: $0.doneAt != nil) },
            stock: stock.map(\.pack))
    }

    /// Replaces what is in the app with the file. A copy of the current data is written first; a failed save is rolled back.
    func restore(_ file: BackupFile) throws {
        guard !file.doses.isEmpty else { throw BackupFile.Problem.notABackup }
        try Backups.keepCopy(backup(), name: "before-restore")
        for d in fetch(FetchDescriptor<DayLog>()) { context.delete(d) }
        for d in fetch(FetchDescriptor<DoseRow>()) { context.delete(d) }
        for d in fetch(FetchDescriptor<LabRow>()) { context.delete(d) }
        for d in fetch(FetchDescriptor<CheckInRow>()) { context.delete(d) }
        for d in fetch(FetchDescriptor<QuestionRow>()) { context.delete(d) }
        for d in fetch(FetchDescriptor<StockRow>()) { context.delete(d) }
        for d in file.days {
            let row = DayLog(day: d.day)
            row.takenAt = d.takenAt
            row.skipped = d.skipped
            row.mineralsAt = d.mineralsAt
            context.insert(row)
        }
        for (i, d) in file.doses.enumerated() {
            let row = DoseRow(from: d.period.from, schedule: (try? JSONEncoder().encode(d.period.schedule)) ?? Data(), maker: d.maker)
            row.createdAt = Date().addingTimeInterval(Double(i))
            context.insert(row)
        }
        for l in file.labs { context.insert(LabRow(l)) }
        for c in file.checkIns {
            let row = CheckInRow(day: c.day)
            row.set(c)
            context.insert(row)
        }
        for q in file.questions {
            let row = QuestionRow(text: q.text)
            row.createdAt = q.createdAt
            row.doneAt = q.done ? q.createdAt : nil
            context.insert(row)
        }
        for s in file.stock {
            let row = StockRow(strength: s.strength, count: s.count)
            row.countedAt = s.countedAt
            context.insert(row)
        }
        let s = file.settings
        profile.countryRaw = s.country
        profile.doseHour = s.doseHour
        profile.doseMinute = s.doseMinute
        profile.evening = s.evening
        profile.foodWait = s.foodWait
        profile.coffeeWait = s.coffeeWait
        profile.mineralsWait = s.mineralsWait
        profile.bloodTestDay = s.bloodTestDay
        profile.takesBiotin = s.takesBiotin
        profile.onboarded = true
        do {
            try context.save()
        } catch {
            context.rollback()
            reload()
            throw error
        }
        commit()
    }
}

/// Backup files on the phone. The user's own copies go wherever they choose through the share sheet.
enum Backups {
    static var folder: URL {
        URL.applicationSupportDirectory.appendingPathComponent("Backups", isDirectory: true)
    }

    @discardableResult
    static func keepCopy(_ file: BackupFile, name: String) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(name)-\(Int(file.exportedAt.timeIntervalSince1970)).json")
        try file.data().write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    /// A file for the share sheet.
    static func export(_ file: BackupFile) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Export", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("Morgentakt-\(DayKey.of(file.exportedAt)).json")
        try file.data().write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}
