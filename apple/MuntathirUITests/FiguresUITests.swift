import XCTest

final class FiguresUITests: XCTestCase {
    @MainActor func testLaqabDisclosureInArabic() throws {
        try checkLaqabDisclosure(language: "ar", locale: "ar_SA",
                                 more: "عرض المزيد من الألقاب", fewer: "عرض ألقاب أقل")
    }

    @MainActor private func checkLaqabDisclosure(language: String, locale: String,
                                                 more: String, fewer: String) throws
    {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        try launchWithFigures(app)
        app.openTool("figures")
        let hasan = app.buttons["figure-hasan-ibn-ali"]
        XCTAssertTrue(hasan.waitForExistence(timeout: 10))
        hasan.tap()

        let showMore = app.buttons[more]
        let showFewer = app.buttons[fewer]
        let fourthLaqab = app.staticTexts["كَريم أهل البيت"]
        for _ in 0 ..< 10 where !showMore.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(showMore.waitForExistence(timeout: 5))
        XCTAssertFalse(fourthLaqab.exists)
        showMore.tap()
        XCTAssertTrue(showFewer.waitForExistence(timeout: 5))
        XCTAssertTrue(fourthLaqab.exists)
        showFewer.tap()
        for _ in 0 ..< 10 where !showMore.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(showMore.waitForExistence(timeout: 5))
        XCTAssertFalse(fourthLaqab.exists)

        showMore.tap()
        XCTAssertTrue(showFewer.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["figure-husayn-ibn-ali"].tap()
        for _ in 0 ..< 10 where !showMore.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(showMore.waitForExistence(timeout: 5))
    }

    @MainActor func testArabicSiblingSectionAtAccessibilitySize() throws {
        try checkSiblingSection(language: "ar", locale: "ar_SA", siblings: "الإخوة والأخوات",
                                textSize: "UICTContentSizeCategoryAccessibilityXXXL")
    }

    @MainActor private func checkSiblingSection(language: String, locale: String, siblings: String,
                                                textSize: String = "UICTContentSizeCategoryL") throws
    {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(\(language))", "-AppleLocale", locale,
                               "-UIPreferredContentSizeCategoryName", textSize]
        try launchWithFigures(app)
        app.openTool("figures")
        let prophet = app.buttons["figure-prophet-muhammad"]
        XCTAssertTrue(prophet.waitForExistence(timeout: 10))
        prophet.tap()
        XCTAssertTrue(app.descendants(matching: .any)["figure-profile-prophet-muhammad"].firstMatch.waitForExistence(timeout: 5))
        let tree = app.buttons["figure-family-tree"]
        for _ in 0 ..< 12 where !tree.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(tree.isHittable)
        tree.tap()
        let treeFather = app.buttons["family-node-abdullah-ibn-abd-al-muttalib"]
        XCTAssertTrue(treeFather.waitForExistence(timeout: 5))
        treeFather.tap()
        app.navigationBars.buttons.firstMatch.tap()
        let father = app.buttons["figure-relative-abdullah-ibn-abd-al-muttalib"]
        for _ in 0 ..< 15 where !father.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(father.isHittable)
        father.tap()
        XCTAssertTrue(app.descendants(matching: .any)["figure-profile-abdullah-ibn-abd-al-muttalib"].firstMatch.waitForExistence(timeout: 5))
        let header = app.staticTexts[siblings]
        for _ in 0 ..< 10 where !header.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(header.isHittable)
        XCTAssertTrue(app.buttons["figure-relative-abu-talib"].exists)
    }

    @MainActor func testExpandGenerationsAndOpenProfile() throws {
        let app = XCUIApplication()
        let originalOrientation = XCUIDevice.shared.orientation
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = originalOrientation.isLandscape ? originalOrientation : .portrait }
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        try launchWithFigures(app)
        app.openTool("figures")
        let person = app.buttons["figure-ali-zayn-al-abidin"]
        for _ in 0 ..< 4 where !person.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(person.waitForExistence(timeout: 10))
        person.tap()
        let tree = app.buttons["figure-family-tree"]
        for _ in 0 ..< 4 where !tree.isHittable {
            app.swipeUp()
        }
        tree.tap()
        let father = app.buttons["family-node-husayn-ibn-ali"]
        XCTAssertTrue(father.waitForExistence(timeout: 5))
        for id in ["fatima-al-zahra", "ali-zayn-al-abidin", "muhammad-al-baqir", "jafar-al-sadiq"] {
            XCTAssertTrue(app.buttons["family-node-\(id)"].exists)
        }
        let preview = XCTAttachment(screenshot: app.screenshot())
        preview.name = "Five generations"
        preview.lifetime = .keepAlways
        add(preview)
        let grandmother = app.buttons["family-node-fatima-al-zahra"]
        grandmother.tap()
        app.buttons["Parents"].tap()
        XCTAssertTrue(app.buttons["family-node-prophet-muhammad"].waitForExistence(timeout: 5))
        XCUIDevice.shared.orientation = .landscapeRight
        let children = app.buttons["Children"]
        XCTAssertTrue(children.wait(for: \.isHittable, toEqual: true, timeout: 5))
        children.tap()
        XCTAssertTrue(app.buttons["family-node-hasan-ibn-ali"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["family-node-jafar-al-sadiq"].exists)
        let expanded = XCTAttachment(screenshot: app.screenshot())
        expanded.name = "Expanded family branches"
        expanded.lifetime = .keepAlways
        add(expanded)
        app.buttons["Back to original figure"].tap()
        XCUIDevice.shared.orientation = .portrait
        father.tap()
        app.buttons["View profile"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["figure-profile-husayn-ibn-ali"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor func testCalendarProfileAndMarriagePicker() throws {
        var calendar = Calendar(identifier: .islamicUmmAlQura)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Riyadh"))
        let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 1448, month: 3, day: 10, hour: 12)))
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "--sky-date", date.ISO8601Format(),
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        try launchWithFigures(app)
        app.buttons["Calendar"].firstMatch.tap()
        let jump = app.buttons["calendar-jump"]
        XCTAssertTrue(jump.waitForExistence(timeout: 10))
        jump.tap()
        app.buttons["calendar-day-1448-3-10"].tap()
        let marriage = app.buttons["observance-prophet-khadija-marriage"]
        XCTAssertTrue(marriage.waitForExistence(timeout: 5))
        marriage.tap()
        let prophet = app.buttons["figure-prophet-muhammad"]
        let khadija = app.buttons["figure-khadija-bint-khuwaylid"]
        XCTAssertTrue(prophet.waitForExistence(timeout: 5))
        XCTAssertTrue(khadija.exists)
        prophet.tap()
        XCTAssertTrue(app.descendants(matching: .any)["figure-profile-prophet-muhammad"].firstMatch.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        jump.tap()
        app.buttons["calendar-day-1448-3-17"].tap()
        app.buttons["observance-prophet-birth"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["figure-profile-prophet-muhammad"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
    }

    @MainActor private func launchWithFigures(_ app: XCUIApplication) throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "figures", withExtension: "json"))
        app.launchEnvironment["UITEST_FIGURES"] = try Data(contentsOf: url).base64EncodedString()
        app.launchArguments += ["--ui-testing-hadith-fixture", "--ui-testing-supplications-fixture"]
        app.launch()
    }
}
