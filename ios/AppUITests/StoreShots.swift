import XCTest

/// The five App Store screenshots in one language. Runs only in the "Store screenshots" workflow, which sets STORE_LANG.
/// STORE_TZ is a time zone where it is morning right now, so the made-up day reads like a real one.
@MainActor
final class StoreShots: XCTestCase {
    func testStore() throws {
        let env = ProcessInfo.processInfo.environment
        guard let lang = env["STORE_LANG"], !lang.isEmpty else { throw XCTSkip("Only for the store screenshot run") }
        let locale = env["STORE_LOCALE"] ?? "de_DE"
        let shots = [("1", "waiting", "today"), ("2", "due", "today"), ("3", "open", "today"), ("4", "open", "history"), ("5", "open", "plan")]
        for (number, demo, tab) in shots {
            let app = XCUIApplication()
            app.launchArguments = ["-demo", demo, "-tab", tab, "-AppleLanguages", "(\(lang))", "-AppleLocale", locale]
            if let zone = env["STORE_TZ"], !zone.isEmpty { app.launchEnvironment["TZ"] = zone }
            app.launch()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
            _ = app.staticTexts.firstMatch.waitForExistence(timeout: 10)
            sleep(1)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "store-\(lang)-\(number)"
            shot.lifetime = .keepAlways
            add(shot)
            app.terminate()
        }
    }
}
