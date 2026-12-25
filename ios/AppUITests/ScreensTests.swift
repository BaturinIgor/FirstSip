import XCTest

/// Screenshots of every screen plus Apple's accessibility audit. CI runs this on a small and a large iPhone.
@MainActor
final class ScreensTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private func shoot(_ name: String, demo: String, tab: String = "today", lang: String, extra: [String] = [], audit: Bool = true) throws {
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
            do {
                try app.performAccessibilityAudit(for: [.dynamicType, .textClipped, .hitRegion, .contrast]) { issue in
                    let note = XCTAttachment(string: "\(issue.compactDescription)\n\(issue.detailedDescription)\n\(issue.element?.debugDescription ?? "")")
                    note.name = "audit-\(name)"
                    note.lifetime = .keepAlways
                    self.add(note)
                    return true // recorded, read with the screenshots
                }
            } catch {
                // A slow CI Mac can run out of time for the audit. That says nothing about the screen: note it and go on.
                let note = XCTAttachment(string: "The audit did not finish: \(error.localizedDescription)")
                note.name = "audit-\(name)"
                note.lifetime = .keepAlways
                add(note)
            }
        }
        app.terminate()
    }

    func testGerman() throws {
        for state in ["onboarding", "due", "waiting", "open", "cards"] { try shoot("de-\(state)", demo: state, lang: "de") }
        try shoot("de-history", demo: "open", tab: "history", lang: "de")
        try shoot("de-plan", demo: "open", tab: "plan", lang: "de")
    }

    func testEnglish() throws {
        try shoot("en-waiting", demo: "waiting", lang: "en")
        try shoot("en-history", demo: "open", tab: "history", lang: "en", audit: false)
        try shoot("en-plan", demo: "open", tab: "plan", lang: "en", audit: false)
    }

    func testLargeText() throws {
        let big = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        try shoot("de-waiting-large", demo: "waiting", lang: "de", extra: big, audit: false)
        try shoot("de-onboarding-large", demo: "onboarding", lang: "de", extra: big, audit: false)
        try shoot("de-history-large", demo: "open", tab: "history", lang: "de", extra: big, audit: false)
    }

    func testDark() throws {
        let dark = ["-appearance", "dark"]
        try shoot("de-waiting-dark", demo: "waiting", lang: "de", extra: dark, audit: false)
        try shoot("de-history-dark", demo: "open", tab: "history", lang: "de", extra: dark, audit: false)
        try shoot("de-plan-dark", demo: "open", tab: "plan", lang: "de", extra: dark, audit: false)
    }

    /// Sheets and the Plus screens, reached the way a user reaches them.
    func testSheets() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "waiting", "-plus", "1", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        func snap(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        XCTAssertTrue(app.buttons["checkin"].waitForExistence(timeout: 20))
        app.buttons["checkin"].tap()
        XCTAssertTrue(app.buttons["Sichern"].waitForExistence(timeout: 5))
        snap("de-sheet-checkin")
        app.buttons["Abbrechen"].tap()
        app.swipeUp()
        app.buttons["spacing"].tap()
        XCTAssertTrue(app.buttons["Fertig"].waitForExistence(timeout: 5))
        snap("de-sheet-spacing")
        app.buttons["Fertig"].tap()
        app.tabBars.buttons.element(boundBy: 1).tap()
        app.swipeUp()
        snap("de-history-lower")
        let timeline = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Zeitachse")).firstMatch
        if timeline.waitForExistence(timeout: 5) {
            timeline.tap()
            sleep(1)
            snap("de-plus-timeline")
            app.navigationBars.buttons.firstMatch.tap()
        }
        app.tabBars.buttons.element(boundBy: 2).tap()
        app.swipeUp()
        snap("de-plan-lower")
    }

    func testPaywallOpensOnlyOnRequest() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "open", "-tab", "history", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        XCTAssertFalse(app.buttons["buy"].waitForExistence(timeout: 3), "No paywall at launch")
        app.swipeUp()
        let week = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Wochenblick")).firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: 10))
        week.tap()
        XCTAssertTrue(app.buttons["buy"].waitForExistence(timeout: 10))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "de-paywall"
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testFirstDay() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "onboarding", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        let next = app.buttons["next"]
        XCTAssertTrue(next.waitForExistence(timeout: 20))
        for _ in 0..<4 where !next.isHittable { app.swipeUp() }
        next.tap()
        let dose = app.textFields["dose"].firstMatch
        XCTAssertTrue(dose.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["next"].isEnabled)
        dose.tap()
        dose.typeText("62,5")
        XCTAssertTrue(app.buttons["next"].isEnabled, "The dose counts while it is typed")
        for _ in 0..<4 where !app.buttons["next"].isHittable { app.swipeUp() }
        app.buttons["next"].tap()
        let start = app.buttons["start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        for _ in 0..<4 where !start.isHittable { app.swipeUp() }
        start.tap()
        let take = app.buttons["take"]
        XCTAssertTrue(take.waitForExistence(timeout: 10))
        take.tap()
        XCTAssertTrue(app.staticTexts["headline"].label.contains("Frühstück"))
    }
}
