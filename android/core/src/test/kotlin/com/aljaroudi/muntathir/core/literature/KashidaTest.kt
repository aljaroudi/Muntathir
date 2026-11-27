package com.aljaroudi.muntathir.core.literature

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** The same cases as the Swift `KashidaTests`, so the two stay in step. */
class KashidaTest {
    @Test
    fun slotsFollowJoiningRules() {
        // No join after a non-joiner, and لا keeps its ligature.
        assertTrue(Kashida.slots("لا وزر").isEmpty())
        assertTrue(Kashida.slots("أدرو").isEmpty())
        // A word's last join comes first: ثجيلـة before ثجيـلة.
        assertEquals("ثجيلـة", Kashida.stretch("ثجيلة", 1))
        // Marks stay with their letter; the tatweel follows them.
        assertEquals("بِسْـمِ", Kashida.stretch("بِسْمِ", 1))
        // The name of God keeps its ligature.
        assertTrue(Kashida.slots("والله لِلَّهِ").isEmpty())
        assertEquals("عبـاد الله", Kashida.stretch("عباد الله", 1))
        // An existing tatweel breaks the run, so none goes beside it.
        assertTrue(Kashida.slots("بـب").isEmpty())
    }

    @Test
    fun spreadsOverWordsBeforeDoubling() {
        // Longest word first; then one per word before any word takes a second.
        assertEquals("سلم الكتـاب", Kashida.stretch("سلم الكتاب", 1))
        assertEquals("سلـم الكتـاب", Kashida.stretch("سلم الكتاب", 2))
        assertEquals("سلـم الكتــاب", Kashida.stretch("سلم الكتاب", 3))
        assertEquals("سلم", Kashida.stretch("سلم", 0))
    }

    @Test
    fun capsEachJoin() {
        // «بب» has one join, so at most CAP tatweels, however many are asked for.
        assertEquals("ب" + "ـ".repeat(Kashida.CAP) + "ب", Kashida.stretch("بب", 10))
    }

    @Test
    fun justifiesEachLineToTheWidest() {
        // Every letter and tatweel is 10 points wide, so lengths are easy to reason about.
        val measure = { text: String -> text.length * 10f }
        val lines = listOf("سلم الكتاب", "سلم كتب", "بب", "طويل جدا جدا جدا جدا")
        val tiers = Kashida.tiers(lines.map { Kashida.Line(it) }, 150f, measure)
        // The longest line doesn't fit, so the next widest sets the first edge; «بب» can't reach it, so starts its own.
        assertEquals(listOf(100f, 20f), tiers)
        // A speaker's inset counts toward a line's width.
        assertEquals(listOf(112f), Kashida.tiers(listOf(Kashida.Line("سلم الكتاب", 12f)), 150f, measure))
        val text = lines.joinToString("\n")
        val stretched = Kashida.apply(Kashida.justify(text, tiers, measure = measure), text)
        assertEquals(listOf(100f, 100f, 20f, 200f), stretched.split('\n').map(measure))
    }
}
