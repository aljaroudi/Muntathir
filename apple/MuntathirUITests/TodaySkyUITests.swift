import XCTest

final class TodaySkyUITests: XCTestCase {
    #if DEBUG
        @MainActor func testDebugSkyMenu() {
            let app = XCUIApplication()
            app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
            app.launch()
            let menu = app.buttons["today-debug"]
            XCTAssertTrue(menu.waitForExistence(timeout: 10))
            menu.tap()
            app.buttons["Ashura"].tap()
            XCTAssertTrue(app.staticTexts["10 Muharram"].waitForExistence(timeout: 5))
            menu.tap()
            app.buttons["Sky clock"].tap()
            app.buttons["3600×"].tap()
            let fast = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "3600×")).firstMatch
            XCTAssertTrue(fast.waitForExistence(timeout: 5))
            menu.tap()
            app.buttons["Ramadan 20 · Moon"].tap()
            XCTAssertTrue(app.staticTexts["20 Ramadan"].waitForExistence(timeout: 5))
            menu.tap()
            app.buttons["Sky rain"].tap()
            app.buttons["Heavy rain"].tap()
            let paused = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Paused")).firstMatch
            XCTAssertTrue(paused.waitForExistence(timeout: 5))
            menu.tap()
            app.buttons["Reset to live"].tap()
            XCTAssertTrue(paused.waitForNonExistence(timeout: 5))
        }
    #endif

    @MainActor func testNightSkyKeepsPrayersAndSettingsUsable() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "--sky-date", "2026-10-21T21:00:00Z",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["prayer-fajr"].waitForExistence(timeout: 10))
        app.openSettingsFromTools()
        XCTAssertFalse(app.switches["Follow device tilt"].exists)
        app.leaveSettings()
        let share = app.buttons["share-daily-ayah"]
        for _ in 0 ..< 5 where !share.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(share.isHittable)
    }

    @MainActor func testArabicSkyKeepsPrayerLayout() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "--sky-date", "2026-10-21T06:00:00Z",
                               "-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["prayer-fajr"].waitForExistence(timeout: 10))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Today sky — Arabic morning"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
