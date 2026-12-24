import XCTest

final class TodayInfoCardsUITests: XCTestCase {
    @MainActor func testUpcomingEventCardInEnglishAndArabic() {
        let app = XCUIApplication()
        for (language, timing, first, second) in [
            ("en", "Tonight", "Birth of Imam Husayn", "Imam Husayn enters Mecca"),
            ("ar", "الليلة", "ولادة الإمام الحسين", "دخول الإمام الحسين مكة"),
        ] {
            app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "--ui-testing-weather",
                                   "--sky-date", "2027-01-10T16:00:00Z", "-AppleLanguages", "(\(language))"]
            if language == "ar" {
                app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            }
            app.launch()
            let card = app.buttons["upcoming-event-card"]
            for _ in 0 ..< 18 where !card.isHittable {
                app.swipeUp()
            }
            XCTAssertTrue(card.isHittable)
            XCTAssertTrue(card.label.contains(timing))
            XCTAssertTrue(card.label.contains(first))
            XCTAssertTrue(card.label.contains(second))
            XCTAssertGreaterThanOrEqual(card.frame.minX, app.frame.minX)
            XCTAssertLessThanOrEqual(card.frame.maxX, app.frame.maxX)
            card.tap()
            XCTAssertTrue(app.navigationBars[language == "ar" ? "التقويم" : "Calendar"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    @MainActor func testWideHomeColumnsAndSettings() throws {
        let app = XCUIApplication()
        defer { XCUIDevice.shared.orientation = .portrait }
        for language in ["en", "ar"] {
            app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "--ui-testing-weather",
                                   "-AppleLanguages", "(\(language))"]
            app.launch()
            try XCTSkipIf(app.frame.width < 700, "Run on a regular-width display to verify two columns.")
            let prayers = app.descendants(matching: .any)["prayer-fajr"].firstMatch
            let ayah = app.descendants(matching: .any)["daily-ayah-text"].firstMatch
            XCTAssertTrue(prayers.waitForExistence(timeout: 10))
            XCTAssertTrue(ayah.waitForExistence(timeout: 10))
            XCTAssertTrue(prayers.isHittable)
            XCTAssertTrue(ayah.isHittable)
            if language == "ar" {
                XCTAssertLessThan(ayah.frame.maxX, prayers.frame.minX)
            } else {
                XCTAssertLessThan(prayers.frame.maxX, ayah.frame.minX)
            }
            if language == "en" {
                app.openSettingsFromTools()
                XCUIDevice.shared.orientation = .landscapeLeft
                XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
                app.leaveSettings()
                XCTAssertTrue(app.buttons["share-daily-ayah"].isHittable)
            }
            app.terminate()
            XCUIDevice.shared.orientation = .portrait
        }
    }

    @MainActor func testCardsAndFeelsLikeSetting() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "--ui-testing-weather", "--sky-date", "2026-10-21T21:30:00Z",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_GB"]
        app.launch()
        let date = navigationSubtitle("Thu 22 Oct", in: app)
        let fajr = app.descendants(matching: .any)["prayer-fajr"].firstMatch
        XCTAssertTrue(date.waitForExistence(timeout: 10))
        XCTAssertTrue(fajr.exists)
        XCTAssertLessThan(date.frame.maxY, fajr.frame.minY)

        let weather = app.otherElements["weather-card"]
        for _ in 0 ..< 8 where !weather.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(weather.isHittable)
        XCTAssertTrue(app.descendants(matching: .any)["weather-attribution"].firstMatch.exists)
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Today weather card"
        capture.lifetime = .keepAlways
        add(capture)
        let temperature = app.staticTexts["weather-temperature"]
        let originalTemperature = temperature.label
        app.openSettingsPage("settings-general")
        let toggle = app.switches["Show feels-like temperature"]
        for _ in 0 ..< 6 where !toggle.isHittable || toggle.frame.maxY > app.frame.maxY - 100 {
            app.swipeUp()
        }
        XCTAssertTrue(toggle.isHittable)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: -25, dy: 0)).tap()
        XCTAssertEqual(toggle.value as? String, "1")
        app.leaveSettings()
        for _ in 0 ..< 8 where !temperature.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(temperature.isHittable)
        XCTAssertNotEqual(temperature.label, originalTemperature)
        XCTAssertFalse(app.staticTexts["Feels like"].exists)
    }

    @MainActor func testAccessibilityCardsFitScreen() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "--ui-testing-weather",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let card = app.otherElements["weather-card"]
        for _ in 0 ..< 18 where !card.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(card.isHittable)
        XCTAssertLessThanOrEqual(card.frame.maxX, app.frame.maxX)
        XCTAssertGreaterThanOrEqual(card.frame.minX, app.frame.minX)
        XCTAssertTrue(app.descendants(matching: .any)["weather-attribution"].firstMatch.exists)
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Accessibility weather card"
        capture.lifetime = .keepAlways
        add(capture)
    }

    @MainActor func testLandscapeCards() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "--ui-testing-weather"]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        try XCTSkipIf(app.frame.width <= app.frame.height, "Landscape is supported on iPad only.")
        let card = app.otherElements["weather-card"]
        for _ in 0 ..< 12 where !card.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(card.isHittable)
        XCTAssertLessThanOrEqual(card.frame.maxX, app.frame.maxX)
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Landscape cards"
        capture.lifetime = .keepAlways
        add(capture)
    }

    @MainActor func testArabicCards() throws {
        let app = XCUIApplication()
        let referenceDate = "2026-10-21T21:30:00Z"
        app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "--ui-testing-weather", "--sky-date", referenceDate,
                               "-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA"]
        app.launch()
        let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: referenceDate))
        let zone = try XCTUnwrap(TimeZone(identifier: "Asia/Riyadh"))
        let style = Date.FormatStyle(locale: Locale(identifier: "ar_SA"), calendar: Calendar(identifier: .gregorian), timeZone: zone)
            .weekday(.abbreviated).month(.abbreviated).day()
        let date = navigationSubtitle(instant.formatted(style), in: app)
        XCTAssertTrue(date.waitForExistence(timeout: 10))
        let weather = app.otherElements["weather-card"]
        for _ in 0 ..< 8 where !weather.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(weather.isHittable)
        XCTAssertTrue(app.descendants(matching: .any)["weather-attribution"].firstMatch.exists)
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Arabic weather card"
        capture.lifetime = .keepAlways
        add(capture)
    }

    @MainActor private func navigationSubtitle(_ label: String, in app: XCUIApplication) -> XCUIElement {
        app.navigationBars.firstMatch.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
    }
}
