import XCTest

final class PrayerGuideUITests: XCTestCase {
    /// Without the `prayer-guide` pack (removed in Settings, or not yet installed), Learn to Pray offers the download instead of lessons.
    @MainActor func testMissingPackOffersDownload() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-no-prayer-guide", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.openTool("learnPrayer")
        XCTAssertTrue(app.buttons["prayer-guide-download"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Fajr"].exists)
    }

    @MainActor func testPlaybackOpening() async throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.openTool("learnPrayer")
        app.buttons["Fajr"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["prayer-figure-ready"].firstMatch.waitForExistence(timeout: 20))
        let figure = app.descendants(matching: .any)["prayer-figure-ready"].firstMatch
        let figureFrame = figure.frame
        let nextFrame = app.buttons["Next"].frame
        XCTAssertTrue(app.staticTexts["Stand"].exists)
        let playback = app.buttons["prayer-playback"]
        playback.tap()
        XCTAssertTrue(app.staticTexts["Opening takbīr"].waitForExistence(timeout: 6))
        playback.tap()
        XCTAssertEqual(playback.label, "Play")
        XCTAssertEqual(figure.frame, figureFrame)
        XCTAssertEqual(app.buttons["Next"].frame, nextFrame)
        XCTAssertTrue(app.staticTexts["Opening takbīr"].exists)
        XCTAssertEqual(figure.frame, figureFrame)
        XCTAssertEqual(app.buttons["Next"].frame, nextFrame)
        try await Task.sleep(for: .seconds(2))
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Opening takbīr"
        capture.lifetime = .keepAlways
        add(capture)
        playback.tap()
        XCTAssertTrue(app.staticTexts["Recite al-Fātiḥah"].waitForExistence(timeout: 20))
    }

    @MainActor func testArabicLesson() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA"]
        app.launch()
        app.openTool("learnPrayer")
        app.buttons["الفجر"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["القيام"].exists)
        app.buttons["التالي"].tap()
        XCTAssertTrue(app.staticTexts["تكبيرة الإحرام"].exists)
    }
}
