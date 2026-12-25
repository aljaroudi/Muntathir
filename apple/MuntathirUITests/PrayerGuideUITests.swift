import XCTest

final class PrayerGuideUITests: XCTestCase {
    @MainActor func testBundledLessons() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.openTool("learnPrayer")
        XCTAssertTrue(app.buttons["Fajr"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["prayer-guide-download"].exists)
    }

    @MainActor func testWudhu() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.openTool("learnPrayer")
        let guide = app.buttons["wudhu-guide"].firstMatch
        XCTAssertTrue(guide.waitForExistence(timeout: 10))
        guide.tap()
        XCTAssertTrue(app.staticTexts["Before you begin"].waitForExistence(timeout: 5))
        app.swipeLeft()
        XCTAssertTrue(app.staticTexts["Wash the face"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["wudhu-replay"].exists)
        app.swipeRight()
        for step in ["Wash the face", "Wash the right arm", "Wash the left arm", "Wipe the head", "Wipe the right foot", "Wipe the left foot"] {
            app.swipeLeft()
            XCTAssertTrue(app.staticTexts[step].waitForExistence(timeout: 5))
        }
        XCTAssertFalse(app.buttons["Finish"].exists)
        app.swipeRight()
        XCTAssertTrue(app.staticTexts["Wipe the right foot"].waitForExistence(timeout: 5))
    }

    @MainActor func testPlaybackOpening() async throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.openTool("learnPrayer")
        app.buttons["Fajr"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["prayer-figure-ready"].firstMatch.waitForExistence(timeout: 20))
        let figure = app.descendants(matching: .any)["prayer-figure-ready"].firstMatch
        let figureFrame = figure.frame.size
        XCTAssertTrue(app.staticTexts["Stand"].exists)
        let playback = app.buttons["prayer-playback"]
        playback.tap()
        XCTAssertTrue(app.staticTexts["Opening takbīr"].waitForExistence(timeout: 6))
        playback.tap()
        XCTAssertEqual(playback.label, "Play")
        XCTAssertEqual(figure.frame.size, figureFrame)
        XCTAssertTrue(app.staticTexts["Opening takbīr"].exists)
        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(figure.frame.size, figureFrame)
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Opening takbīr"
        capture.lifetime = .keepAlways
        add(capture)
        playback.tap()
        XCTAssertTrue(app.staticTexts["Recite al-Fātiḥah"].waitForExistence(timeout: 20))
        playback.tap()
        let back = app.buttons["prayer-back"]
        let forward = app.buttons["prayer-forward"]
        back.tap()
        XCTAssertTrue(app.staticTexts["Stand"].exists)
        XCTAssertEqual(playback.label, "Play")
        for _ in 0 ..< 60 {
            if !forward.isEnabled { break }
            forward.tap()
        }
        XCTAssertFalse(forward.isEnabled)
        XCTAssertTrue(app.staticTexts["Salām"].waitForExistence(timeout: 3))
        playback.tap()
        XCTAssertTrue(app.staticTexts["Opening takbīr"].waitForExistence(timeout: 6))
    }

    @MainActor func testArabicWudhu() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA"]
        app.launch()
        app.openTool("learnPrayer")
        app.buttons["wudhu-guide"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["قبل البدء"].waitForExistence(timeout: 5))
        app.swipeRight()
        XCTAssertTrue(app.staticTexts["غسل الوجه"].waitForExistence(timeout: 5))
        app.swipeRight()
        XCTAssertTrue(app.staticTexts["غسل الذراع اليمنى"].waitForExistence(timeout: 5))
    }

    @MainActor func testArabicLesson() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA"]
        app.launch()
        app.openTool("learnPrayer")
        app.buttons["الفجر"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["القيام"].waitForExistence(timeout: 6))
        let playback = app.buttons["prayer-playback"]
        XCTAssertLessThan(app.buttons["prayer-back"].frame.midX, playback.frame.midX)
        XCTAssertGreaterThan(app.buttons["prayer-forward"].frame.midX, playback.frame.midX)
        playback.tap()
        XCTAssertTrue(app.staticTexts["تكبيرة الإحرام"].waitForExistence(timeout: 6))
    }
}
