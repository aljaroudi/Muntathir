import CoreGraphics
import Foundation
@testable import Muntathir
import Testing
import UIKit

struct AyahImageTests {
    @MainActor @Test func quranFontIsBundledAndRegistered() throws {
        #expect(Bundle.main.url(forResource: "QPCHafs", withExtension: "woff2") != nil)
        let font = try #require(UIFont(name: "KFGQPCHAFSUthmanicScript-Regula", size: 28))
        #expect(font.fontName == "KFGQPCHAFSUthmanicScript-Regula")
    }

    @MainActor @Test func shareImageIsFourByFiveAndExpandsForLongVerses() throws {
        let library = ContentLibrary()
        let short = try #require(library.verses.min { $0.text.count < $1.text.count })
        let long = Ayah(surah: 1, number: 1, text: Array(repeating: short.text, count: 11).joined(separator: "\n"))
        let shortImage = try #require(AyahImageRenderer.image(for: short, locale: Locale(identifier: "en")))
        let longImage = try #require(AyahImageRenderer.image(for: long, locale: Locale(identifier: "ar")))
        try Attachment.record(#require(shortImage.pngData()), named: "ayah-share.png")
        try Attachment.record(#require(longImage.pngData()), named: "ayah-share-long.png")
        #expect(shortImage.cgImage?.width == 1080)
        #expect(shortImage.cgImage?.height == 810)
        #expect(longImage.cgImage?.width == 1080)
        #expect(longImage.size.height > shortImage.size.height)
        #expect(longImage.pngData()?.isEmpty == false)
    }
}
