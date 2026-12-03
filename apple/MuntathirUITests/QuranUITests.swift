import XCTest

final class QuranUITests: XCTestCase {
    @MainActor private func openQuran(arabic: Bool = false, largeText: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-quranTranslationSelection.v2", "auto", "-AppleLanguages", arabic ? "(ar)" : "(en)", "-AppleLocale", arabic ? "ar_SA" : "en_US"]
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        app.openTool("holy-quran")
        XCTAssertTrue(app.buttons["quran-surah-1"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor private func search(_ text: String, in app: XCUIApplication) {
        if !app.searchFields.firstMatch.waitForExistence(timeout: 5) {
            let button = app.buttons["Search"].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            button.tap()
        }
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        if field.buttons["Clear text"].exists {
            field.buttons["Clear text"].tap()
        }
        field.typeText(text + "\n")
        if text == "255" {
            XCTAssertTrue(app.buttons["quran-result-2:255"].waitForExistence(timeout: 5))
        }
    }

    @MainActor func testPassageSearchRunsOnSubmit() {
        let app = openQuran()
        let field = app.searchFields.firstMatch
        if !field.exists {
            app.swipeDown()
        }
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        // Typing alone never searches.
        field.typeText("2:255")
        let reference = app.buttons["quran-result-2:255"]
        XCTAssertFalse(reference.waitForExistence(timeout: 2))
        field.typeText("\n")
        XCTAssertTrue(reference.waitForExistence(timeout: 5))
        field.buttons["Clear text"].tap()
        field.tap()
        // The last word still matches as a prefix.
        field.typeText("الرحم\n")
        XCTAssertTrue(app.buttons["quran-result-1:1"].waitForExistence(timeout: 5))
    }

    @MainActor func testEditingKeepsResultsUntilSubmitAndClearingResets() {
        let app = openQuran()
        search("الرحمن", in: app)
        let row = app.buttons["quran-result-1:1"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let field = app.searchFields.firstMatch
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5))
        XCTAssertFalse(row.waitForNonExistence(timeout: 2))
        field.buttons["Clear text"].tap()
        XCTAssertTrue(app.buttons["quran-surah-1"].waitForExistence(timeout: 5))
        XCTAssertFalse(row.exists)
    }

    @MainActor func testInvalidReferenceClearsPreviousResults() {
        let app = openQuran()
        search("2:255", in: app)
        let row = app.buttons["quran-result-2:255"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let field = app.searchFields.firstMatch
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "999\n")
        XCTAssertTrue(app.staticTexts["Invalid verse reference"].waitForExistence(timeout: 5))
        XCTAssertFalse(row.exists)
        XCTAssertFalse(app.buttons["Load more"].exists)
    }

    @MainActor func testQuranListShowsDistinctReadingTime() {
        let app = openQuran()
        let surah = app.buttons["quran-surah-2"]
        XCTAssertTrue(surah.waitForExistence(timeout: 10))
        XCTAssertTrue(surah.label.contains("286 verses"))
        XCTAssertTrue(surah.label.contains("Estimated reading time:"))
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "Quran list default paper and reading times"
        image.lifetime = .keepAlways
        add(image)
    }

    @MainActor func testSearchRowOpensVerseAndKeepsActionsSeparate() {
        let app = openQuran()
        search("2:26", in: app)
        let row = app.buttons["quran-result-2:26"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Read verse"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["reading-time"].exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Quran search row"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["verse-actions-2:26"].tap()
        XCTAssertTrue(app.buttons["Copy text"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["quran-verse-2:26"].exists)
        app.buttons["Copy text"].tap()
        app.alerts.buttons["OK"].tap()
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["quran-verse-2:26"].waitForExistence(timeout: 10))
    }

    @MainActor func testArabicSearchReferenceIncludesChapterName() {
        let app = openQuran(arabic: true)
        search("2:26", in: app)
        let row = app.buttons["quran-result-2:26"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(row.label.contains("البقرة"))
        XCTAssertTrue(row.label.contains("2:26"))
        XCTAssertFalse(app.descendants(matching: .any)["reading-time"].exists)
        XCTAssertTrue(app.buttons["verse-actions-2:26"].label.contains("البقرة"))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Arabic Quran search row"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor func testChapterSearchInBothReadingModes() {
        for mode in ["Verses", "Mushaf"] {
            let app = openQuran()
            XCTAssertTrue(app.descendants(matching: .any)["reading-time"].firstMatch.exists)
            app.buttons["quran-surah-2"].tap()
            app.buttons["quran-reading-options"].tap()
            app.buttons[mode].tap()
            search("255", in: app)
            XCTAssertFalse(app.buttons["quran-jump"].exists)
            app.buttons["quran-result-2:255"].tap()
            let destination = mode == "Verses" ? "quran-verse-2:255" : "quran-page-42"
            XCTAssertTrue(app.descendants(matching: .any)[destination].firstMatch.waitForExistence(timeout: 10))
            XCTAssertFalse(app.descendants(matching: .any)["reading-time"].firstMatch.exists)
            app.navigationBars.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.buttons["quran-result-2:255"].waitForExistence(timeout: 5))
            // Out-of-chapter and invalid references don't depend on the reading mode, so check them once.
            if mode == "Verses" {
                search("1:1", in: app)
                XCTAssertTrue(app.descendants(matching: .any)["local-search-empty"].firstMatch.waitForExistence(timeout: 5))
                XCTAssertFalse(app.buttons["quran-result-1:1"].exists)
                search("287", in: app)
                XCTAssertTrue(app.staticTexts["Invalid verse reference"].waitForExistence(timeout: 5))
            }
            app.searchFields.firstMatch.tap()
            app.navigationBars.buttons.matching(NSPredicate(format: "label ==[c] %@ OR label ==[c] %@", "close", "cancel")).firstMatch.tap()
            let original = mode == "Verses" ? "quran-verse-2:1" : "quran-page-2"
            XCTAssertTrue(app.descendants(matching: .any)[original].firstMatch.waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    @MainActor func testMushafKeyboardDoesNotResizePageOrReopenAfterClose() {
        let app = openQuran()
        app.buttons["quran-surah-2"].tap()
        app.buttons["quran-reading-options"].tap()
        app.buttons["Mushaf"].tap()
        let page = app.descendants(matching: .any)["quran-page-2"].firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        XCTAssertTrue(app.textViews["quran-page-text-2"].waitForExistence(timeout: 10))
        let height = page.frame.height
        if !app.searchFields.firstMatch.waitForExistence(timeout: 5) {
            let button = app.buttons["Search"].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            button.tap()
        }
        let field = app.searchFields.firstMatch
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(page.frame.height, height, accuracy: 2)
        field.typeText("255")
        app.navigationBars.buttons.matching(NSPredicate(format: "label ==[c] %@ OR label ==[c] %@", "close", "cancel")).firstMatch.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        let reopened = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true"), object: app.keyboards.firstMatch)
        reopened.isInverted = true
        wait(for: [reopened], timeout: 2)
        XCTAssertTrue(page.exists)
    }

    @MainActor func testMushafPagingSettlesAfterRepeatedSwipes() {
        let app = openQuran()
        app.buttons["quran-surah-2"].tap()
        app.buttons["quran-reading-options"].tap()
        app.buttons["Mushaf"].tap()
        let page = { (number: Int) in app.descendants(matching: .any)["quran-page-\(number)"].firstMatch }
        func settled(_ number: Int) -> Bool {
            let predicate = NSPredicate { _, _ in
                let target = page(number)
                return target.exists && abs(target.frame.midX - app.frame.midX) < 4
            }
            let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: nil)], timeout: 5)
            if result != .completed {
                let screenshot = XCTAttachment(screenshot: app.screenshot())
                screenshot.lifetime = .keepAlways
                add(screenshot)
                XCTFail("Page \(number) did not center. \(app.debugDescription)")
                return false
            }
            return true
        }
        guard settled(2) else { return }
        var number = 2
        for destination in Array(3 ... 7) + Array((2 ... 6).reversed()) {
            if destination > number {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
                    .press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)))
            } else {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
                    .press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)))
            }
            guard settled(destination) else { return }
            number = destination
        }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
            .press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)))
        guard settled(3) else { return }
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Justified Mushaf after repeated paging"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor func testMushafSearchUsesVisibleChapter() {
        let app = openQuran()
        app.buttons["quran-surah-1"].tap()
        app.buttons["quran-reading-options"].tap()
        app.buttons["Mushaf"].tap()
        let firstPage = app.descendants(matching: .any)["quran-page-1"].firstMatch
        XCTAssertTrue(firstPage.waitForExistence(timeout: 5))
        XCTAssertEqual(firstPage.frame.midX, app.frame.midX, accuracy: 4)
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
        start.press(forDuration: 0.02, thenDragTo: end)
        let secondPage = app.descendants(matching: .any)["quran-page-2"].firstMatch
        XCTAssertTrue(secondPage.waitForExistence(timeout: 5))
        let centered = NSPredicate { _, _ in abs(secondPage.frame.midX - app.frame.midX) < 4 }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: centered, object: nil)], timeout: 5), .completed)
        search("255", in: app)
        XCTAssertTrue(app.buttons["quran-result-2:255"].exists)
        app.navigationBars.buttons.matching(NSPredicate(format: "label ==[c] %@ OR label ==[c] %@", "close", "cancel")).firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["quran-page-2"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor func testChapterTextSearchTracksTranslationSelection() {
        for mode in ["Verses", "Mushaf"] {
            let app = openQuran()
            app.buttons["quran-surah-1"].tap()
            app.buttons["quran-reading-options"].tap()
            app.buttons[mode].tap()
            search("merciful", in: app)
            XCTAssertTrue(app.buttons["quran-result-1:1"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["quran-result-2:1"].exists)
            app.buttons["quran-result-1:1"].tap()
            app.buttons["quran-reading-options"].tap()
            app.buttons["quran-translation-picker"].tap()
            app.buttons["None"].tap()
            app.navigationBars.buttons["BackButton"].tap()
            XCTAssertTrue(app.descendants(matching: .any)["local-search-empty"].firstMatch.waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["quran-result-1:1"].exists)
            app.terminate()
        }
    }

    @MainActor func testReadingModesPreserveVerse() {
        let app = openQuran()
        app.buttons["quran-surah-2"].tap()
        search("255", in: app)
        app.buttons["quran-result-2:255"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["quran-verse-2:255"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["quran-reading-options"].tap()
        app.buttons["Mushaf"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["quran-page-42"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(app.descendants(matching: .any)["quran-page-42"].firstMatch.frame.midX, app.frame.midX, accuracy: 4)
        let text = app.textViews["quran-page-text-42"]
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["quran-verse-2:255"].exists)
        app.buttons["quran-reading-options"].tap()
        app.buttons["Verses"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["quran-verse-2:255"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["quran-reading-options"].tap()
        app.buttons["Mushaf"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["quran-page-42"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(app.descendants(matching: .any)["quran-page-42"].firstMatch.frame.midX, app.frame.midX, accuracy: 4)
        app.terminate()
        app.launchArguments += ["--ui-testing-preserve-state"]
        app.launch()
        app.openTool("holy-quran")
        app.buttons["quran-surah-1"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["quran-page-1"].firstMatch.waitForExistence(timeout: 10))
    }

    @MainActor func testBrowseSearchAndTranslationSelection() {
        let app = openQuran()
        app.buttons["quran-surah-2"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["quran-verse-2:1"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["quran-translation-2:1"].firstMatch.exists)
        search("255", in: app)
        app.buttons["quran-result-2:255"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["quran-verse-2:255"].waitForExistence(timeout: 5))
        app.buttons["quran-reading-options"].tap()
        app.buttons["quran-translation-picker"].tap()
        app.buttons["None"].tap()
        XCTAssertFalse(app.descendants(matching: .any)["quran-translation-2:255"].firstMatch.exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["quran-result-2:255"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.matching(NSPredicate(format: "label ==[c] %@ OR label ==[c] %@", "close", "cancel")).firstMatch.tap()
        app.navigationBars.buttons["BackButton"].tap()
        app.buttons["quran-surah-1"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["quran-verse-1:1"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["quran-translation-1:1"].firstMatch.exists)
    }

    @MainActor func testArabicReaderAtAccessibilitySize() {
        let app = openQuran(arabic: true, largeText: true)
        app.buttons["quran-surah-1"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["quran-verse-1:1"].waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Arabic Quran accessibility size"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor func testBundledEnglishAndNone() {
        let app = openQuran()
        app.buttons["quran-surah-1"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["quran-verse-1:1"].waitForExistence(timeout: 10))
        app.buttons["quran-reading-options"].tap()
        app.buttons["quran-translation-picker"].tap()
        app.buttons["English"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["quran-verse-1:1"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["quran-translation-1:1"].firstMatch.exists)
        app.buttons["quran-reading-options"].tap()
        app.buttons["quran-translation-picker"].tap()
        app.buttons["None"].tap()
        XCTAssertFalse(app.descendants(matching: .any)["quran-translation-1:1"].firstMatch.exists)
    }

    @MainActor func testMissingTranslationOffersExplicitDownload() {
        let app = openQuran()
        app.buttons["quran-surah-1"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["quran-verse-1:1"].waitForExistence(timeout: 10))
        app.buttons["quran-reading-options"].tap()
        app.buttons["quran-translation-picker"].tap()
        app.buttons["Spanish"].tap()
        XCTAssertTrue(app.buttons["quran-download"].waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Quran translation download"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["Done"].tap()
        XCTAssertFalse(app.descendants(matching: .any)["quran-translation-1:1"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["quran-verse-1:1"].exists)
    }

    @MainActor func testMushafUsesNativeSelectionAndHighlightEditor() {
        let app = openQuran()
        app.buttons["quran-surah-2"].tap()
        app.buttons["quran-reading-options"].tap()
        app.buttons["Mushaf"].tap()
        let text = app.textViews["quran-page-text-2"]
        XCTAssertTrue(text.waitForExistence(timeout: 10))
        text.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.56)).press(forDuration: 1.2)
        XCTAssertTrue(app.menuItems["Highlight"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.menuItems["Copy"].exists)
        let selected = XCTAttachment(screenshot: app.screenshot())
        selected.name = "Native Mushaf text selection"
        selected.lifetime = .keepAlways
        add(selected)
        app.menuItems["Highlight"].tap()
        XCTAssertTrue(app.buttons["highlight-color-green"].waitForExistence(timeout: 5))
        app.buttons["highlight-color-green"].tap()
        XCTAssertTrue(app.buttons["highlight-color-green"].waitForNonExistence(timeout: 5))
        let saved = XCTAttachment(screenshot: app.screenshot())
        saved.name = "Mushaf native highlight"
        saved.lifetime = .keepAlways
        add(saved)
        app.swipeRight(velocity: .fast)
        let next = app.descendants(matching: .any)["quran-page-3"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        let centered = NSPredicate { _, _ in abs(next.frame.midX - app.frame.midX) < 4 }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: centered, object: nil)], timeout: 5), .completed)
        let justified = XCTAttachment(screenshot: app.screenshot())
        justified.name = "Native justified page"
        justified.lifetime = .keepAlways
        add(justified)
        app.terminate()
    }

    @MainActor func testReadingOptionsUseOneBackgroundAcrossModes() {
        let app = openQuran()
        app.buttons["quran-surah-2"].tap()
        app.buttons["quran-reading-options"].tap()
        XCTAssertFalse(app.buttons["reading-background"].exists)
        app.buttons["Mushaf"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["quran-page-2"].waitForExistence(timeout: 10))
        app.buttons["quran-reading-options"].tap()
        XCTAssertFalse(app.buttons["reading-background"].exists)
        XCTAssertTrue(app.buttons["quran-translation-picker"].exists)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Edit highlight")).firstMatch.exists)
    }

    @MainActor func testSettingsOffersDownloadManagement() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["HADITH_DOWNLOADS_FIXTURE"] = UUID().uuidString
        app.launch()
        app.openSettingsPage("settings-downloads")

        // The overview lists the downloaded library with its size; translations open their own screen.
        let hadithRow = app.buttons["downloads-library-hadith"]
        XCTAssertTrue(app.descendants(matching: .any)["downloads-total"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(hadithRow.waitForExistence(timeout: 10))
        let translations = app.buttons["downloads-library-translations"]
        for _ in 0 ..< 3 where !translations.isHittable {
            app.swipeUp()
        }
        translations.tap()
        let getTranslation = app.buttons["downloads-get-de.bubenheim"]
        XCTAssertTrue(app.descendants(matching: .any)["downloads-bundled-en"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(getTranslation.exists)
        app.navigationBars.buttons.firstMatch.tap()

        for _ in 0 ..< 3 where !hadithRow.isHittable {
            app.swipeDown()
        }
        hadithRow.tap()
        let size = app.descendants(matching: .any)["downloads-size-hadith"].firstMatch
        let books = app.buttons["Books"].firstMatch
        let book = app.staticTexts["Test book"]
        XCTAssertTrue(size.waitForExistence(timeout: 10))
        XCTAssertTrue(books.exists)
        XCTAssertFalse(book.exists)

        books.tap()
        XCTAssertTrue(book.waitForExistence(timeout: 5))
        book.swipeLeft()
        let removeBook = app.buttons["downloads-remove-book-bukhari"]
        XCTAssertTrue(removeBook.waitForExistence(timeout: 5))
        removeBook.tap()
        XCTAssertTrue(app.buttons["downloads-get-book-bukhari"].waitForExistence(timeout: 5))
        books.tap()

        // The visible Remove button asks before removing the library.
        let remove = app.buttons["downloads-remove-detail-hadith"]
        for _ in 0 ..< 3 where !remove.isHittable {
            app.swipeUp()
        }
        remove.tap()
        let confirm = app.buttons.matching(identifier: "Remove download").element(boundBy: app.buttons.matching(identifier: "Remove download").count - 1)
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.buttons["downloads-get-hadith"].waitForExistence(timeout: 5))
        XCTAssertFalse(size.exists)

        app.terminate()
        app.launchArguments.append("--ui-testing-preserve-state")
        app.launchEnvironment["HADITH_DOWNLOADS_FIXTURE"] = UUID().uuidString
        app.launch()
        app.openSettingsPage("settings-downloads")
        XCTAssertTrue(hadithRow.waitForExistence(timeout: 5))
        hadithRow.tap()
        XCTAssertTrue(app.buttons["downloads-get-hadith"].waitForExistence(timeout: 5))
        XCTAssertFalse(size.exists)
    }

    @MainActor func testSearchReferenceAndNavigateToVerse() {
        let app = openQuran()
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("2:255\n")
        let result = app.buttons["quran-result-2:255"]
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        result.tap()
        XCTAssertTrue(app.descendants(matching: .any)["quran-verse-2:255"].waitForExistence(timeout: 10))
    }

    @MainActor func testArabicDefaultsAndFullTextSearch() {
        let app = openQuran(arabic: true)
        app.buttons["quran-surah-1"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["quran-verse-1:1"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["quran-translation-1:1"].firstMatch.exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText("الله\n")
        let result = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "quran-result-")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Arabic Quran search"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}

extension QuranUITests {
    @MainActor func testSurahHeadingsInBothDirections() {
        for (language, _, largeText) in [
            ("en", "Tools", false),
            ("ar", "الأدوات", true),
        ] {
            let app = XCUIApplication()
            app.launchArguments = ["--ui-testing", "-AppleLanguages", "(\(language))", "-AppleLocale", language]
            if largeText {
                app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            }
            app.launch()
            app.openTool("holy-quran")
            let first = app.buttons["quran-surah-1"]
            XCTAssertTrue(first.waitForExistence(timeout: 10), language)
            XCTAssertTrue(first.label.contains(language == "ar" ? "الفاتحة" : "Al-Faatiha"), language)
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = "Quran headings \(language)\(largeText ? " large text" : "")"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            first.tap()
            XCTAssertTrue(app.descendants(matching: .any)["quran-verse-1:1"].waitForExistence(timeout: 5), language)
            app.terminate()
        }
    }
}
