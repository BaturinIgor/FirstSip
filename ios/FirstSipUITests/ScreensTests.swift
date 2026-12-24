import XCTest

/// Screenshots of every screen plus Apple's accessibility audit. CI runs this on a small and a large iPhone.
@MainActor
final class ScreensTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private func shoot(_ name: String, demo: String, tab: String = "morning", lang: String, extra: [String] = [], audit: Bool = true) throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", demo, "-tab", tab, "-AppleLanguages", "(\(lang))", "-AppleLocale", lang == "de" ? "de_DE" : "en_US"] + extra
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        _ = app.staticTexts.firstMatch.waitForExistence(timeout: 10)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
        if audit {
            try app.performAccessibilityAudit(for: [.dynamicType, .textClipped, .hitRegion, .contrast]) { issue in
                let note = XCTAttachment(string: "\(issue.compactDescription)\n\(issue.detailedDescription)\n\(issue.element?.debugDescription ?? "")")
                note.name = "audit-\(name)"
                note.lifetime = .keepAlways
                self.add(note)
                return true // recorded, read with the screenshots
            }
        }
        app.terminate()
    }

    func testGerman() throws {
        for state in ["onboarding", "due", "waiting", "open"] { try shoot("de-\(state)", demo: state, lang: "de") }
        try shoot("de-course", demo: "open", tab: "course", lang: "de")
        try shoot("de-tablet", demo: "open", tab: "tablet", lang: "de")
    }

    func testEnglish() throws {
        try shoot("en-waiting", demo: "waiting", lang: "en")
        try shoot("en-tablet", demo: "open", tab: "tablet", lang: "en", audit: false)
    }

    func testLargeText() throws {
        let big = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        try shoot("de-waiting-large", demo: "waiting", lang: "de", extra: big, audit: false)
        try shoot("de-onboarding-large", demo: "onboarding", lang: "de", extra: big, audit: false)
    }

    func testDark() throws {
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        try shoot("de-waiting-dark", demo: "waiting", lang: "de", audit: false)
        try shoot("de-course-dark", demo: "open", tab: "course", lang: "de", audit: false)
    }

    func testFirstDay() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "onboarding", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        let dose = app.textFields["dose"].firstMatch
        XCTAssertTrue(dose.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["start"].isEnabled)
        dose.tap()
        dose.typeText("62,5")
        app.swipeUp()
        app.buttons["start"].tap()
        let take = app.buttons["take"]
        XCTAssertTrue(take.waitForExistence(timeout: 10))
        take.tap()
        XCTAssertTrue(app.staticTexts["headline"].label.contains("Frühstück"))
    }
}
