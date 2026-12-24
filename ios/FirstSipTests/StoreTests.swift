import MorningCore
import PDFKit
import SwiftData
import XCTest
@testable import FirstSip

@MainActor
final class StoreTests: XCTestCase {
    private var container: ModelContainer!

    private func makeStore() throws -> Store {
        container = try Persistence.makeContainer(inMemory: true)
        return Store(context: container.mainContext, live: false)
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
        let again = Store(context: ModelContext(container), live: false)
        XCTAssertEqual(again.profile.country, .gb)
        XCTAssertEqual(again.periods, s.periods)
        XCTAssertNil(again.profile.waits.minerals)
    }

    func testReportIsReadable() throws {
        let s = try makeStore()
        Demo.fill(s, state: "due")
        let doc = try XCTUnwrap(PDFDocument(data: VisitPDF.render(s.summary(), country: .de)))
        XCTAssertGreaterThanOrEqual(doc.pageCount, 1)
        let text = try XCTUnwrap(doc.string)
        XCTAssertTrue(text.contains("TSH"))
        XCTAssertTrue(text.contains("75"))
    }

    func testGermanIsThere() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "de", ofType: "lproj"))
        let de = try XCTUnwrap(Bundle(path: path))
        XCTAssertEqual(de.localizedString(forKey: "I took it now", value: nil, table: nil), "Jetzt genommen")
    }
}
