import AppKit
import XCTest

final class PrayerGuideMacTests: XCTestCase {
    @MainActor func testOpenLessonFromSidebar() {
        _ = NSScreen.screens
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "-ApplePersistenceIgnoreState", "YES", "-NSQuitAlwaysKeepsWindows", "NO", "-AppleLanguages", "(en)", "-NSTreatUnknownArgumentsAsOpen", "NO"]
        app.launch()
        app.activate()
        if !app.windows.firstMatch.waitForExistence(timeout: 3) {
            app.typeKey("n", modifierFlags: .command)
        }
        let row = app.outlines.firstMatch.cells.containing(NSPredicate(format: "value == %@ OR label == %@", "Learn to Pray", "Learn to Pray")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        row.click()
        let fajr = app.buttons["Fajr"].firstMatch
        XCTAssertTrue(fajr.waitForExistence(timeout: 5))
        fajr.click()
        XCTAssertTrue(app.descendants(matching: .any)["prayer-figure-ready"].firstMatch.waitForExistence(timeout: 20))
        app.buttons["prayer-playback"].click()
        XCTAssertTrue(app.staticTexts["Opening takbīr"].waitForExistence(timeout: 6))
    }
}
