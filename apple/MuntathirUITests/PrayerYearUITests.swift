import XCTest

final class PrayerYearUITests: XCTestCase {
    @MainActor func testSelectionSurvivesCalendarChange() {
        for language in ["en", "ar"] {
            verifySelection(language: language)
        }
    }

    @MainActor private func verifySelection(language: String) {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "-AppleLanguages", "(\(language))", "--sky-date", "2026-12-25T12:00:00Z"]
        app.launch()
        defer { app.terminate() }
        let preview = app.buttons["prayerYear"]
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        for _ in 0 ..< 12 where !preview.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(preview.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        preview.tap()
        let chart = app.descendants(matching: .any)["prayerYearSelection"]
        XCTAssertTrue(chart.waitForExistence(timeout: 5))
        let original = chart.value as? String
        let start = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        let end = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5))
        start.press(forDuration: 0.2, thenDragTo: end)
        let selected = chart.value as? String
        XCTAssertNotNil(selected)
        XCTAssertNotEqual(original, selected)
        let segments = app.segmentedControls.firstMatch.buttons
        for _ in 0 ..< 2 {
            let other = segments.matching(NSPredicate(format: "selected == false")).firstMatch
            other.tap()
            XCTAssertTrue(chart.waitForExistence(timeout: 5))
            XCTAssertEqual(chart.value as? String, selected)
        }
    }
}
