import XCTest
@testable import MorningCore

final class CoreTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }()

    func at(_ day: String, _ h: Int, _ m: Int = 0) -> Date { DayKey.time(day, hour: h, minute: m, calendar: cal)! }

    // MARK: Leaflets

    func testCountriesDiffer() {
        let de = LeafletRules.of(.de), us = LeafletRules.of(.us), gb = LeafletRules.of(.gb)
        XCTAssertEqual(de.mineralsAfterMinutes, 120)
        XCTAssertNil(de.mineralsBeforeMinutes)
        XCTAssertEqual(us.mineralsAfterMinutes, 240)
        XCTAssertEqual(us.mineralsBeforeMinutes, 240)
        XCTAssertNil(gb.mineralsAfterMinutes, "The UK text says 'several hours'; no number may be invented")
        XCTAssertNil(us.coffeeMinutes)
        XCTAssertEqual(us.biotin, .stopBefore(days: 2))
        for c in LeafletCountry.allCases {
            XCTAssertEqual(LeafletRules.of(c).foodMinutes, 30)
            XCTAssertFalse(LeafletRules.of(c).sources.isEmpty)
        }
    }

    func testDefaultWaitsNeverShorterThanLeaflet() {
        for c in LeafletCountry.allCases {
            let r = LeafletRules.of(c)
            XCTAssertFalse(Waits(rules: r).isShorter(than: r))
        }
        XCTAssertTrue(Waits(food: 20, coffee: 30, minerals: 120).isShorter(than: .of(.de)))
        XCTAssertTrue(Waits(food: 30, coffee: 30, minerals: 60).isShorter(than: .of(.de)))
        XCTAssertFalse(Waits(food: 30, coffee: 30, minerals: 60).isShorter(than: .of(.gb)))
    }

    // MARK: Doses

    func testWeekdaysStartOnMonday() {
        let s = DoseSchedule.weekdays([1, 2, 3, 4, 5, 6, 0])
        XCTAssertEqual(s.dose(on: "2026-12-21", calendar: cal), 1) // Monday
        XCTAssertEqual(s.dose(on: "2026-12-26", calendar: cal), 6) // Saturday
        XCTAssertEqual(s.dose(on: "2026-12-27", calendar: cal), 0) // Sunday
        XCTAssertEqual(s.dailyAverage, 3)
    }

    func testAlternatingAcrossClockChangeAndBeforeStart() {
        let s = DoseSchedule.alternating(first: 50, second: 75, start: "2026-10-24")
        XCTAssertEqual(s.dose(on: "2026-10-25", calendar: cal), 75) // the 25-hour day
        XCTAssertEqual(s.dose(on: "2026-10-26", calendar: cal), 50)
        XCTAssertEqual(s.dose(on: "2026-10-23", calendar: cal), 75)
    }

    func testHistoryPicksLatestPeriodStarted() {
        let p = [DosePeriod(from: "2026-11-01", schedule: .everyDay(75)), DosePeriod(from: "2026-01-01", schedule: .everyDay(50))]
        XCTAssertNil(DoseHistory.dose(on: "2025-12-31", in: p, calendar: cal))
        XCTAssertEqual(DoseHistory.dose(on: "2026-10-31", in: p, calendar: cal), 50)
        XCTAssertEqual(DoseHistory.dose(on: "2026-11-01", in: p, calendar: cal), 75)
    }

    func testValidation() {
        XCTAssertFalse(DoseSchedule.everyDay(0).isValid)
        XCTAssertFalse(DoseSchedule.weekdays([0, 0, 0, 0, 0, 0, 0]).isValid)
        XCTAssertFalse(DoseSchedule.weekdays([50]).isValid)
        XCTAssertTrue(DoseSchedule.everyDay(62.5).isValid)
    }

    // MARK: Morning

    func morning(taken: Date?, now: Date, country: LeafletCountry = .de, dose: Double = 75, skipped: Bool = false) -> Morning {
        Morning.make(.init(day: "2026-12-24", dose: dose, hour: 7, minute: 0, takenAt: taken, skipped: skipped,
                           waits: Waits(rules: .of(country))), now: now, calendar: cal)
    }

    func testGermanMorning() {
        let t = at("2026-12-24", 7)
        let early = morning(taken: t, now: at("2026-12-24", 7, 29))
        XCTAssertEqual(early.food, .opens(at: at("2026-12-24", 7, 30)))
        XCTAssertEqual(early.minerals, .opens(at: at("2026-12-24", 9)))
        XCTAssertEqual(early.nextChange(after: at("2026-12-24", 7, 29)), at("2026-12-24", 7, 30))
        let later = morning(taken: t, now: at("2026-12-24", 7, 30))
        XCTAssertEqual(later.coffee, .open(since: at("2026-12-24", 7, 30)))
        XCTAssertEqual(later.minerals, .opens(at: at("2026-12-24", 9)))
    }

    func testBritishMineralsHaveNoTime() {
        XCTAssertEqual(morning(taken: at("2026-12-24", 7), now: at("2026-12-24", 12), country: .gb).minerals, .askPharmacist)
    }

    func testDueOverdueSkippedAndFreeDay() {
        XCTAssertEqual(morning(taken: nil, now: at("2026-12-24", 8)).tablet, .due(at: at("2026-12-24", 7), overdue: false))
        XCTAssertEqual(morning(taken: nil, now: at("2026-12-24", 9, 1)).tablet, .due(at: at("2026-12-24", 7), overdue: true))
        XCTAssertEqual(morning(taken: nil, now: at("2026-12-24", 8), skipped: true).food, .free)
        XCTAssertEqual(morning(taken: nil, now: at("2026-12-24", 8), dose: 0).tablet, .noneToday)
    }

    func testMineralSpacing() {
        let t = at("2026-12-24", 7)
        let de = LeafletRules.of(.de), us = LeafletRules.of(.us)
        XCTAssertEqual(MineralSpacing.check(tablet: t, minerals: at("2026-12-24", 9), waits: Waits(rules: de), rules: de), .fine)
        XCTAssertEqual(MineralSpacing.check(tablet: t, minerals: at("2026-12-24", 9), waits: Waits(rules: us), rules: us), .tooClose(minutes: 120, wait: 240))
        XCTAssertEqual(MineralSpacing.check(tablet: t, minerals: at("2026-12-24", 5), waits: Waits(rules: us), rules: us), .tooClose(minutes: 120, wait: 240))
        XCTAssertEqual(MineralSpacing.check(tablet: t, minerals: at("2026-12-24", 5), waits: Waits(rules: de), rules: de), .unknown)
    }

    // MARK: Reminders

    func plan(_ change: (inout ReminderPlan.Input) -> Void = { _ in }, now: Date) -> ReminderPlan {
        let r = LeafletRules.of(.de)
        var i = ReminderPlan.Input(today: "2026-12-24", hour: 7, minute: 0,
                                   periods: [DosePeriod(from: "2026-01-01", schedule: .everyDay(75))], loggedDays: [], takenAtToday: nil,
                                   waits: Waits(rules: r), rules: r, bloodTest: nil, takesBiotin: false, remindTablet: true, remindWaits: true)
        change(&i)
        return ReminderPlan.make(i, now: now, calendar: cal)
    }

    func testLoggedAndFreeDaysAreQuiet() {
        let p = plan({ $0.loggedDays = ["2026-12-24"]; $0.periods = [DosePeriod(from: "2026-01-01", schedule: .weekdays([75, 75, 75, 75, 75, 75, 0]))] },
                     now: at("2026-12-24", 6))
        XCTAssertFalse(p.items.contains { $0.id == "tablet-2026-12-24" || $0.id == "tablet-2026-12-27" })
        XCTAssertEqual(p.items.first?.kind, .tablet(dose: 75))
        XCTAssertLessThan(p.items.count, 60)
    }

    func testDoseChangeAheadIsUsed() {
        let p = plan({ $0.periods.append(DosePeriod(from: "2026-12-26", schedule: .alternating(first: 50, second: 75, start: "2026-12-26"))) },
                     now: at("2026-12-24", 6))
        XCTAssertEqual(p.items.map(\.kind).prefix(4), [.tablet(dose: nil), .tablet(dose: nil), .tablet(dose: 50), .tablet(dose: 75)])
    }

    func testWaitsAfterTablet() {
        let p = plan({ $0.remindTablet = false; $0.takenAtToday = self.at("2026-12-24", 7) }, now: at("2026-12-24", 7, 1))
        XCTAssertEqual(p.items.map(\.kind), [.breakfast, .minerals])
        XCTAssertEqual(p.items.last?.at, at("2026-12-24", 9))
    }

    func testBiotinFollowsCountry() {
        let de = plan({ $0.remindTablet = false; $0.takesBiotin = true; $0.bloodTest = "2027-01-10" }, now: at("2026-12-24", 6))
        XCTAssertEqual(de.items.map(\.kind), [.bloodTestTomorrow(biotin: true)])
        let us = plan({ $0.remindTablet = false; $0.takesBiotin = true; $0.bloodTest = "2027-01-10"; $0.rules = .of(.us) }, now: at("2026-12-24", 6))
        XCTAssertEqual(us.items.map(\.kind), [.stopBiotin(days: 2), .bloodTestTomorrow(biotin: false)])
        XCTAssertEqual(us.items.first?.at, at("2027-01-07", 10))
    }

    // MARK: Visit

    func testVisitSummary() {
        let r = LeafletRules.of(.de)
        let days: [String: VisitSummary.Day] = [
            "2026-12-20": .init(takenAt: at("2026-12-20", 7), skipped: false, mineralsAt: at("2026-12-20", 8)),
            "2026-12-21": .init(takenAt: nil, skipped: true, mineralsAt: nil),
            "2026-12-23": .init(takenAt: at("2026-12-23", 7), skipped: false, mineralsAt: nil),
        ]
        let s = VisitSummary.make(days: days, periods: [DosePeriod(from: "2026-12-22", schedule: .everyDay(75)), DosePeriod(from: "2026-01-01", schedule: .everyDay(50))],
                                  labs: [LabValue(day: "2026-01-02", kind: .tsh, value: 4, unit: "mU/l"), LabValue(day: "2026-12-01", kind: .tsh, value: 2, unit: "mU/l")],
                                  waits: Waits(rules: r), rules: r, today: "2026-12-24", calendar: cal)
        XCTAssertEqual([s.taken, s.skipped, s.notLogged, s.closeMinerals], [2, 1, 1, 1]) // today is not a gap yet
        XCTAssertEqual(s.from, "2026-12-20")
        XCTAssertEqual(s.doses.map(\.from), ["2026-01-01", "2026-12-22"])
        XCTAssertEqual(s.labs.first?.value, 2)
    }

    func testDayKeysAreGregorianOnABuddhistPhone() {
        var b = Calendar(identifier: .buddhist)
        b.timeZone = cal.timeZone
        XCTAssertEqual(DayKey.of(at("2026-12-24", 7), calendar: b), "2026-12-24")
        XCTAssertNil(DayKey.date("2026-02-30", calendar: cal))
    }
}
