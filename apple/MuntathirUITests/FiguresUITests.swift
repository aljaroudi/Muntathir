import XCTest

final class FiguresUITests: XCTestCase {
    @MainActor func testBrowserCardsBecomeCompactSearchResults() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        launchWithFigures(app)
        app.openTool("figures")
        let prophet = app.buttons["figure-prophet-muhammad"]
        XCTAssertTrue(prophet.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(prophet.frame.height, 150)
        let field = app.searchFields.firstMatch
        if !field.isHittable { app.buttons["Search"].firstMatch.tap() }
        field.tap()
        field.typeText("Hasan\n")
        let hasan = app.buttons["figure-hasan-ibn-ali"]
        XCTAssertTrue(hasan.waitForExistence(timeout: 5))
        XCTAssertLessThan(hasan.frame.height, 120)
        field.tap()
        field.buttons["Clear text"].tap()
        XCTAssertTrue(prophet.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(prophet.frame.height, 150)
    }

    @MainActor func testLaqabDisclosureInArabic() throws {
        try checkLaqabDisclosure(language: "ar", locale: "ar_SA",
                                 more: "عرض المزيد", fewer: "عرض أقل")
    }

    @MainActor private func checkLaqabDisclosure(language: String, locale: String,
                                                 more: String, fewer: String) throws
    {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        launchWithFigures(app)
        app.openTool("figures")
        // Split view exposes the row's text, while compact navigation exposes a button.
        let rows = app.descendants(matching: .any).matching(NSPredicate(
            format: "elementType IN %@", [XCUIElement.ElementType.button.rawValue, XCUIElement.ElementType.staticText.rawValue]
        ))
        let hasan = rows["figure-hasan-ibn-ali"].firstMatch
        XCTAssertTrue(rows["figure-prophet-muhammad"].firstMatch.waitForExistence(timeout: 10))
        for _ in 0 ..< 4 where !hasan.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(hasan.isHittable)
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
        let husayn = rows["figure-husayn-ibn-ali"].firstMatch
        if !husayn.exists || !husayn.isHittable {
            app.navigationBars.buttons.firstMatch.tap()
        }
        for _ in 0 ..< 4 where !husayn.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(husayn.isHittable)
        husayn.tap()
        XCTAssertTrue(app.descendants(matching: .any)["figure-profile-husayn-ibn-ali"].firstMatch.waitForExistence(timeout: 5))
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
        launchWithFigures(app)
        app.openTool("figures")
        let prophet = app.buttons["figure-prophet-muhammad"]
        XCTAssertTrue(prophet.waitForExistence(timeout: 10))
        prophet.tap()
        XCTAssertTrue(app.descendants(matching: .any)["figure-profile-prophet-muhammad"].firstMatch.waitForExistence(timeout: 5))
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

    @MainActor func testViewAncestorsAndOpenProfile() {
        let app = XCUIApplication()
        let originalOrientation = XCUIDevice.shared.orientation
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = originalOrientation.isLandscape ? originalOrientation : .portrait }
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        launchWithFigures(app)
        app.openTool("figures")
        let person = app.buttons["figure-ali-zayn-al-abidin"]
        for _ in 0 ..< 4 where !person.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(person.waitForExistence(timeout: 10))
        person.tap()
        let ancestors = app.buttons["figure-ancestors"]
        for _ in 0 ..< 10 where !ancestors.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(ancestors.label.contains("Ali ibn Husayn ibn Ali ibn Abi Talib ibn Abd al-Muttalib"), ancestors.label)
        let lineage = XCTAttachment(screenshot: app.screenshot())
        lineage.name = "Lineage"
        lineage.lifetime = .keepAlways
        add(lineage)
        ancestors.tap()
        let father = app.buttons["ancestor-husayn-ibn-ali"]
        XCTAssertTrue(father.waitForExistence(timeout: 5))
        let grandfather = app.buttons["ancestor-ali-ibn-abi-talib"]
        let grandmother = app.buttons["ancestor-fatima-al-zahra"]
        XCTAssertTrue(grandfather.exists && grandmother.exists)
        XCTAssertEqual(grandfather.frame.midY, grandmother.frame.midY, accuracy: 1)
        XCTAssertLessThan(father.frame.maxY, grandfather.frame.minY)
        let maternal = app.buttons["ancestor-prophet-muhammad"]
        let paternal = app.buttons["ancestor-abu-talib"]
        XCTAssertEqual(maternal.frame.midX, grandmother.frame.midX, accuracy: 1)
        XCTAssertEqual(paternal.frame.midX, grandfather.frame.midX, accuracy: 1)
        XCTAssertEqual(maternal.frame.midY, paternal.frame.midY, accuracy: 1)
        let preview = XCTAttachment(screenshot: app.screenshot())
        preview.name = "Ancestor branches"
        preview.lifetime = .keepAlways
        add(preview)
        maternal.swipeLeft()
        XCTAssertTrue(app.buttons["ancestor-khadija-bint-khuwaylid"].isHittable)
        maternal.swipeRight()
        father.tap()
        XCTAssertTrue(app.descendants(matching: .any)["figure-profile-husayn-ibn-ali"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor private func openCalendar(month: Int, day: Int) throws -> XCUIApplication {
        // Use local assets so the simulator never requests managed packs without a team ID.
        var calendar = Calendar(identifier: .islamicUmmAlQura)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Riyadh"))
        let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 1448, month: month, day: day, hour: 12)))
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-mecca", "--marketing-capture", "--sky-date", date.ISO8601Format(),
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.buttons["Calendar"].firstMatch.tap()
        return app
    }

    @MainActor func testCalendarMultipleEventsOpenOnlyTheirOwnProfile() throws {
        continueAfterFailure = false
        let app = try openCalendar(month: 7, day: 15)
        let heading = app.otherElements["calendar-events-1448-7-15"].staticTexts.firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        heading.tap()
        XCTAssertTrue(heading.isHittable)
        for (event, person) in [("sadiq-death-7-15", "jafar-al-sadiq"), ("zaynab-death", "zaynab-bint-ali")] {
            let row = app.buttons["observance-\(event)"]
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            row.tap()
            let profile = app.descendants(matching: .any)["figure-profile-\(person)"].firstMatch
            XCTAssertTrue(profile.waitForExistence(timeout: 5))
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            XCTAssertTrue(row.isHittable)
        }
        XCTAssertFalse(app.buttons["Change of the Qibla"].exists)
    }

    @MainActor func testCalendarProfileAndMarriagePicker() throws {
        let app = try openCalendar(month: 3, day: 10)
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
        let birth = app.buttons["observance-prophet-birth"]
        XCTAssertTrue(birth.waitForExistence(timeout: 5))
        birth.tap()
        XCTAssertTrue(app.descendants(matching: .any)["figure-profile-prophet-muhammad"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
    }

    @MainActor private func launchWithFigures(_ app: XCUIApplication) {
        app.launchArguments += ["--ui-testing-hadith-fixture", "--ui-testing-supplications-fixture"]
        app.launch()
    }
}
