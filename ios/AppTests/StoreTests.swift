import MorningCore
import PDFKit
import SwiftData
import XCTest
@testable import Morgentakt

@MainActor
final class StoreTests: XCTestCase {
    private var container: ModelContainer!

    private func makeStore() throws -> Store {
        container = try Persistence.makeContainer(inMemory: true)
        return Store(container: container, live: false)
    }

    func testTakeUndoAndChangeTimeKeepOneRow() throws {
        let s = try makeStore()
        let day = DayKey.of(Date())
        let t = try XCTUnwrap(DayKey.date(day)).addingTimeInterval(60)
        s.take(at: t)
        s.take(at: t.addingTimeInterval(60))
        XCTAssertEqual(s.days[day]?.takenAt, t.addingTimeInterval(60))
        s.setMinerals(day: day, at: t.addingTimeInterval(3600))
        s.undo(day: day)
        XCTAssertNil(s.days[day]?.takenAt)
        XCTAssertNotNil(s.days[day]?.mineralsAt, "Undoing the tablet must not drop what else was logged")
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<DayLog>()), 1)
    }

    func testQuickTakeNeverMovesAnEntry() throws {
        let s = try makeStore()
        let now = Date()
        s.quickTake(now: now)
        XCTAssertTrue(s.days.isEmpty, "Nothing is logged before setup")
        s.update { $0.onboarded = true }
        s.addDose(from: "2026-01-01", .everyDay(75))
        s.quickTake(now: now)
        s.quickTake(now: now.addingTimeInterval(600))
        XCTAssertEqual(s.days[DayKey.of(now)]?.takenAt, now)
    }

    func testDeletedLabStaysInTheStore() throws {
        let s = try makeStore()
        s.addLab(LabValue(day: "2026-12-01", kind: .tsh, value: 2, unit: "mU/l"))
        s.deleteLab(try XCTUnwrap(s.labs.first))
        XCTAssertTrue(s.labs.isEmpty)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<LabRow>()), 1)
    }

    func testReopeningKeepsEverything() throws {
        let s = try makeStore()
        s.update { $0.country = .gb; $0.onboarded = true }
        s.addDose(from: "2026-01-01", .weekdays([50, 75, 50, 75, 50, 75, 50]))
        let again = Store(container: container, live: false)
        XCTAssertEqual(again.profile.country, .gb)
        XCTAssertEqual(again.periods, s.periods)
        XCTAssertNil(again.profile.waits.minerals)
    }

    func testStockCountsDownAndRecountReplaces() throws {
        let s = try makeStore()
        s.addDose(from: "2026-01-01", .everyDay(75))
        s.setStock(strength: 75, count: 10)
        s.take(at: Date().addingTimeInterval(1))
        XCTAssertEqual(s.left(try XCTUnwrap(s.stock.first)), 9)
        s.setStock(strength: 75, count: 30)
        XCTAssertEqual(s.stock.count, 1)
        XCTAssertEqual(s.stock.first?.count, 30)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<StockRow>()), 2, "The old count is kept as deleted")
    }

    func testCheckInIsOnePerDay() throws {
        let s = try makeStore()
        s.save(CheckIn(day: "2026-12-01", values: [.energy: 2]))
        s.save(CheckIn(day: "2026-12-01", values: [.energy: 4], note: "better"))
        XCTAssertEqual(s.checkIns["2026-12-01"]?.values[.energy], 4)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<CheckInRow>()), 1)
    }

    func testBackupRoundTrip() throws {
        let s = try makeStore()
        Demo.fill(s, state: "open")
        let file = s.backup()
        let read = try BackupFile.read(try file.data())
        let other = Store(container: try Persistence.makeContainer(inMemory: true), live: false)
        try other.restore(read)
        XCTAssertEqual(other.periods, s.periods)
        XCTAssertEqual(other.days.count, s.days.count)
        XCTAssertEqual(other.labs.count, s.labs.count)
        XCTAssertEqual(other.checkIns.count, s.checkIns.count)
        XCTAssertEqual(other.questions.count, s.questions.count)
        XCTAssertEqual(other.stock.map(\.count), s.stock.map(\.count))
        XCTAssertEqual(other.profile.country, s.profile.country)
        XCTAssertTrue(other.profile.onboarded)
    }

    func testReportIsReadable() throws {
        let s = try makeStore()
        Demo.fill(s, state: "due")
        let doc = try XCTUnwrap(PDFDocument(data: VisitPDF.render(s.summary(), country: .de, questions: ["Frage eins"])))
        XCTAssertGreaterThanOrEqual(doc.pageCount, 1)
        let text = try XCTUnwrap(doc.string)
        XCTAssertTrue(text.contains("TSH"))
        XCTAssertTrue(text.contains("75"))
        XCTAssertTrue(text.contains("Frage eins"))
    }

    func testChartReportHasTwoPages() throws {
        let s = try makeStore()
        Demo.fill(s, state: "due")
        let doc = try XCTUnwrap(PDFDocument(data: try ChartReport.render(s)))
        XCTAssertEqual(doc.pageCount, 2)
        XCTAssertTrue(try XCTUnwrap(doc.string).contains("TSH"))
    }

    func testWidgetCopyMatchesTheStore() throws {
        let s = try makeStore()
        Demo.fill(s, state: "waiting")
        let now = Date()
        XCTAssertEqual(s.widgetSnapshot(now: now).morning(now: now), s.morning(now: now))
    }

    func testReminderWordsNeverNameTheMedicine() {
        let kinds: [ReminderPlan.Kind] = [.tablet(dose: 75), .tablet(dose: nil), .notLogged, .stockLow(daysLeft: 7), .breakfast, .coffee, .minerals,
                                          .bloodTestTomorrow(biotin: true), .stopBiotin(days: 2)]
        for kind in kinds {
            for details in [false, true] {
                let w = ReminderScheduler.words(kind, details: details)
                for word in ["thyrox", "Thyrox", "Schilddrüse", "thyroid", "µg", "mcg"] {
                    XCTAssertFalse((w.title + w.body).contains(word), "\(kind)")
                }
            }
            // Without details: no amount, no stock, no appointment kind.
            let quiet = ReminderScheduler.words(kind)
            for word in ["75", "7", "Blood", "Blut", "biotin", "Biotin", "calcium", "Calcium"] {
                XCTAssertFalse((quiet.title + quiet.body).contains(word), "\(kind)")
            }
        }
    }

    func testGermanIsThere() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "de", ofType: "lproj"))
        let de = try XCTUnwrap(Bundle(path: path))
        XCTAssertEqual(de.localizedString(forKey: "Taken now", value: nil, table: nil), "Jetzt genommen")
    }
}
