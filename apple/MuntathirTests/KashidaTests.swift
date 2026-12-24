import CoreGraphics
@testable import Muntathir
import Testing

struct KashidaTests {
    @Test func slotsFollowJoiningRules() {
        // No join after a non-joiner, and لا keeps its ligature.
        #expect(Kashida.slots(in: "لا وزر").isEmpty)
        #expect(Kashida.slots(in: "أدرو").isEmpty)
        // A word's last join comes first: ثجيلـة before ثجيـلة.
        #expect(Kashida.stretch("ثجيلة", by: 1) == "ثجيلـة")
        // Marks stay with their letter; the tatweel follows them.
        #expect(Kashida.stretch("بِسْمِ", by: 1) == "بِسْـمِ")
        // The name of God keeps its ligature.
        #expect(Kashida.slots(in: "والله لِلَّهِ").isEmpty)
        #expect(Kashida.stretch("عباد الله", by: 1) == "عبـاد الله")
        // An existing tatweel breaks the run, so none goes beside it.
        #expect(Kashida.slots(in: "بـب").isEmpty)
    }

    @Test func spreadsOverWordsBeforeDoubling() {
        // Longest word first; then one per word before any word takes a second.
        #expect(Kashida.stretch("سلم الكتاب", by: 1) == "سلم الكتـاب")
        #expect(Kashida.stretch("سلم الكتاب", by: 2) == "سلـم الكتـاب")
        #expect(Kashida.stretch("سلم الكتاب", by: 3) == "سلـم الكتــاب")
        #expect(Kashida.stretch("سلم", by: 0) == "سلم")
    }

    @Test func capsEachJoin() {
        // «بب» has one join, so at most `cap` tatweels, however many are asked for.
        #expect(Kashida.stretch("بب", by: 10) == "ب" + String(repeating: "ـ", count: Kashida.cap) + "ب")
    }

    @Test func justifiesEachLineToTheWidest() {
        // Every letter and tatweel is 10 points wide, so lengths are easy to reason about.
        let measure: (String) -> CGFloat = { CGFloat($0.unicodeScalars.count * 10) }
        let lines = ["سلم الكتاب", "سلم كتب", "بب", "طويل جدا جدا جدا جدا"]
        let tiers = Kashida.tiers(for: lines.map { ($0, 0) }, width: 150, measure: measure)
        // The longest line doesn't fit, so the next widest sets the first edge; «بب» can't reach it, so starts its own.
        #expect(tiers == [100, 20])
        // A speaker's inset counts toward a line's width.
        #expect(Kashida.tiers(for: [("سلم الكتاب", 12)], width: 150, measure: measure) == [112])
        let text = lines.joined(separator: "\n")
        let stretched = Kashida.apply(Kashida.justify(text, tiers: tiers, inset: 0, measure: measure), to: text)
        #expect(stretched.split(separator: "\n").map { measure(String($0)) } == [100, 100, 20, 200])
    }
}
