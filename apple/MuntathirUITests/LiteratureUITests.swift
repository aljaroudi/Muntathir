import XCTest

final class LiteratureUITests: XCTestCase {
    @MainActor func testAboutResetsWhenSubjectIsUnavailable() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "--marketing-capture", "-AppleLanguages", "(en)"]
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "bilingual-poem", withExtension: "json"))
        app.launchEnvironment["UITEST_POEM"] = try Data(contentsOf: url).base64EncodedString()
        app.launch()
        app.openTool("literature")
        let filter = app.buttons["poem-filters"]
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        filter.tap()
        XCTAssertFalse(app.buttons["The traveller"].exists)
        let option = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Ali'")).firstMatch
        let name = option.label
        option.tap()
        XCTAssertEqual(filter.label, name)
        app.buttons["Praise"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["No results"].waitForExistence(timeout: 5))
        XCTAssertEqual(filter.label, "About")
        app.buttons["Elegies"].firstMatch.tap()
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "First poet")).firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor func testBundledArabicReaderAndReadingOptions() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "--marketing-capture", "-AppleLanguages", "(en)"]
        app.launch()
        app.openTool("literature")
        let title = "مدارس آيات"
        let poem = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        for _ in 0 ..< 8 where !poem.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(poem.isHittable)
        poem.tap()
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Literature reader"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["reading-options"].tap()
        app.buttons["reading-size"].tap()
        XCTAssertTrue(app.buttons["reading-size-increase"].waitForExistence(timeout: 5))
    }

    @MainActor func testAdjacentNotesInArabicLayout() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "--marketing-capture", "-AppleLanguages", "(ar)",
                               "-AppleLocale", "ar_SA", "-showArabicDiacritics", "NO"]
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "bilingual-poem", withExtension: "json"))
        app.launchEnvironment["UITEST_POEM"] = try Data(contentsOf: url).base64EncodedString()
        app.launch()
        app.openTool("literature")
        app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Two voices")).firstMatch.tap()
        for (phrase, explanation) in [("علي", "اسم الشخص المذكور."), ("نور", "ضياء")] {
            let link = app.links[phrase].firstMatch
            XCTAssertTrue(link.waitForExistence(timeout: 5))
            link.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let body = app.staticTexts[explanation]
            XCTAssertTrue(body.waitForExistence(timeout: 5))
            XCTAssertFalse(app.scrollViews["poem-note-sheet"].exists)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.9)).tap()
        }
    }

    @MainActor func testLongNoteUsesScrollableSheet() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "--marketing-capture", "-AppleLanguages", "(en)", "-showArabicDiacritics", "NO"]
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "bilingual-poem", withExtension: "json"))
        let fixture = try String(contentsOf: url, encoding: .utf8)
            .replacingOccurrences(of: "ضياء", with: String(repeating: "ضياء ", count: 500))
        app.launchEnvironment["UITEST_POEM"] = Data(fixture.utf8).base64EncodedString()
        app.launch()
        app.openTool("literature")
        app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Two voices")).firstMatch.tap()
        app.links["نور"].firstMatch.tap()
        XCTAssertTrue(app.scrollViews["poem-note-sheet"].waitForExistence(timeout: 5))
    }

    @MainActor func testSearchOpensMatchingLineInItsEdition() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "--marketing-capture", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "bilingual-poem", withExtension: "json"))
        app.launchEnvironment["UITEST_POEM"] = try Data(contentsOf: url).base64EncodedString()
        app.launch()
        app.openTool("literature")
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("nothing like this")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "No Results")).firstMatch.waitForExistence(timeout: 5))
        field.buttons.firstMatch.tap()
        // Clearing drops keyboard focus on iPad.
        field.tap()
        field.typeText("traveller")
        let line = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Two voices · English")).firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 5), app.debugDescription)
        line.tap()
        XCTAssertTrue(app.links["Ali"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
    }

    @MainActor func testBilingualPoemNotesAndFigure() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "--marketing-capture", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                               "-showArabicDiacritics", "NO", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXL"]
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "bilingual-poem", withExtension: "json"))
        app.launchEnvironment["UITEST_POEM"] = try Data(contentsOf: url).base64EncodedString()
        app.launch()
        app.openTool("literature")
        app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Two voices")).firstMatch.tap()
        let mentionedFigure = app.descendants(matching: .any)["poem-mentioned-ali-ibn-abi-talib"].firstMatch
        for _ in 0 ..< 3 where !mentionedFigure.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(mentionedFigure.waitForExistence(timeout: 5))
        mentionedFigure.tap()
        XCTAssertTrue(app.descendants(matching: .any)["figure-profile-ali-ibn-abi-talib"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        let note = app.links["نور"].firstMatch
        for _ in 0 ..< 3 where !note.isHittable {
            app.swipeDown()
        }
        XCTAssertTrue(note.waitForExistence(timeout: 5), app.debugDescription)
        note.tap()
        XCTAssertTrue(app.staticTexts["ضياء"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["تكرار"].exists)
        XCTAssertFalse(app.staticTexts["Word meaning"].exists)
        XCTAssertFalse(app.staticTexts["General note"].exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.9)).tap()
        app.buttons["poem-edition"].firstMatch.tap()
        app.buttons["English"].firstMatch.tap()
        app.links["Ali"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Named in both editions."].waitForExistence(timeout: 5))
        app.buttons["Imam Ali"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["figure-profile-ali-ibn-abi-talib"].waitForExistence(timeout: 5))
    }
}
