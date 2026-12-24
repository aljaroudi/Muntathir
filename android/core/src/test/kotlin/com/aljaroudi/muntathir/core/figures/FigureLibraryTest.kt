package com.aljaroudi.muntathir.core.figures

import com.aljaroudi.muntathir.core.Fixtures
import com.aljaroudi.muntathir.core.calendar.DateProvenance
import com.aljaroudi.muntathir.core.calendar.EventLibrary
import com.aljaroudi.muntathir.core.calendar.HijriMonth
import com.aljaroudi.muntathir.core.calendar.ResolvedDay
import com.aljaroudi.muntathir.core.figures.FigureLibrary.SiblingDegree
import com.aljaroudi.muntathir.core.figures.FigureLibraryException.Failure
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import java.text.Collator
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Ports `FigureLibraryTests`, plus the production dataset as bundled. */
class FigureLibraryTest {
    private val production = Fixtures.repository("shared/figures/figures.json").readText()
    private val example = Fixtures.repository("apple/MuntathirTests/figure-example.json").readText()

    private fun productionLibrary() = FigureLibrary(production, EventLibrary.bundled().events)

    @Test
    fun currentAgeAndAncestry() {
        val library = productionLibrary()
        val mahdi = library.byID.getValue("muhammad-al-mahdi")

        fun day(n: Int) = ResolvedDay(HijriMonth(1448, 8), n, DateProvenance.Calculated)
        assertEquals(FigureAge(1192, 11), mahdi.ageOn(day(14)))
        assertEquals(FigureAge(1193, 0), mahdi.ageOn(day(15)))
        val ar = Locale.forLanguageTag("ar")
        assertEquals("أبو طالب بن عبد المطلب", library.lineage("abu-talib", ar))
        assertEquals(
            "الحجة بن الحسن بن علي بن محمد بن علي بن موسى بن جعفر بن محمد بن علي بن الحسين بن علي بن أبي طالب بن عبد المطلب",
            library.lineage(mahdi.id, ar),
        )
        assertEquals("زينب بنت علي بن أبي طالب بن عبد المطلب", library.lineage("zaynab-bint-ali", ar))
        assertEquals(
            "Zaynab bint Ali ibn Abi Talib ibn Abd al-Muttalib",
            library.lineage("zaynab-bint-ali", Locale.ENGLISH),
        )
        val rows = library.ancestors(mahdi.id)
        val pair = rows.indexOfFirst { row -> row.any { it.person.id == "fatima-al-zahra" } }
        assertEquals(listOf("ali-ibn-abi-talib", "fatima-al-zahra"), rows[pair].map { it.person.id })
        val next = rows[pair + 1]
        val grandparents = listOf("abu-talib", "fatima-bint-asad", "prophet-muhammad", "khadija-bint-khuwaylid")
        assertEquals(grandparents, next.map { it.person.id })
        assertEquals(listOf(0, 1, 2, 3), next.map { it.column })
        assertEquals(listOf(0, 0, 2, 2), next.map { it.childColumn })
        val ancestors = rows.flatten().map { it.person.id }
        assertTrue("prophet-muhammad" in ancestors && "fatima-al-zahra" in ancestors)
        assertEquals(ancestors.distinct(), ancestors)
        assertTrue(mahdi.id !in ancestors)
        assertTrue(library.ancestors("unknown").isEmpty())
    }

    private fun exampleObject() = FigureLibrary.json.parseToJsonElement(example).jsonObject

    private fun JsonObject.with(
        key: String,
        value: JsonElement,
    ) = JsonObject(this + (key to value))

    private fun JsonObject.without(key: String) = JsonObject(this - key)

    private fun JsonObject.list(key: String): MutableList<JsonObject> =
        getValue(key)
            .jsonArray
            .map {
                it.jsonObject
            }.toMutableList()

    private fun JsonObject.with(
        key: String,
        values: List<JsonObject>,
    ) = with(key, JsonArray(values))

    private val en = Locale.forLanguageTag("en")

    @Test
    fun productionDataRetainsDateAlternativesAndSearchesAliases() {
        val library = productionLibrary()
        val prophet = assertNotNull(library.byID["prophet-muhammad"])
        val arabic = assertNotNull(prophet.displayNames["ar"])
        val english = assertNotNull(prophet.displayNames["en"])
        assertEquals(arabic, prophet.title(Locale.forLanguageTag("ar-SA")))
        assertEquals(english, prophet.title(Locale.forLanguageTag("fr-FR")))
        assertTrue(library.search("مُحَمَّد", Locale.forLanguageTag("ar")).any { it.id == prophet.id })
        assertEquals(prophet.id, library.search("MUHAMMAD", en).first().id)
        assertEquals(setOf(FigureClaimStatus.Accepted), prophet.birthDates.map { it.status }.toSet())
        assertTrue(library.events[prophet.id].orEmpty().any { it.id == "prophet-khadija-marriage" })
    }

    @Test
    fun searchIgnoresTatweelAndArabicMarks() {
        val library = productionLibrary()
        assertTrue(library.search("مـحـمّـد", Locale.forLanguageTag("ar")).any { it.id == "prophet-muhammad" })
        assertTrue(library.search("  abbas ", en).any { it.id == "abbas-ibn-ali" })
    }

    @Test
    fun productionDataUsesSimplifiedNames() {
        val prophet = assertNotNull(productionLibrary().byID["prophet-muhammad"])
        val ar = Locale.forLanguageTag("ar")
        assertEquals(listOf("محمد"), prophet.names(Figure.NameKind.Personal, ar))
        assertEquals(listOf("محمد بن عبد الله"), prophet.names(Figure.NameKind.Full, ar))
    }

    @Test
    fun exampleDerivesFullAndHalfSiblingsAndGroupsChildren() {
        val library = FigureLibrary(example, verifiedOnly = false)
        val id = "example-child-a"
        val claim = assertNotNull(library.parents[id]?.first())
        val siblings = library.siblings(id, claim)
        assertEquals(listOf("example-child-b"), siblings[SiblingDegree.Full]?.map { it.id })
        assertEquals(listOf("example-child-c"), siblings[SiblingDegree.Half]?.map { it.id })
        assertEquals(2, library.partners["example-father"]?.size)
        assertEquals(listOf(2, 1), library.childGroups("example-father").map { it.size })
    }

    @Test
    fun unknownParentAndConflictingAccountsStaySeparate() {
        var dataset = exampleObject()
        val parentages = dataset.list("parentages")
        parentages[2] = parentages[2].with("mother_id", JsonNull).without("union_id")
        dataset = dataset.with("parentages", parentages)
        val unknown = FigureLibrary(dataset.toString(), verifiedOnly = false)
        val first = assertNotNull(unknown.parents["example-child-a"]?.first())
        assertEquals(
            listOf("example-child-c"),
            unknown.siblings(first.childId, first)[SiblingDegree.Unknown]?.map { it.id },
        )

        parentages +=
            parentages[2]
                .with(
                    "id",
                    JsonPrimitive("alternate-parentage"),
                ).with("mother_id", JsonPrimitive("example-mother-a"))
        dataset = dataset.with("parentages", parentages)
        val conflict = FigureLibrary(dataset.toString(), verifiedOnly = false)
        assertEquals(2, conflict.childGroups("example-father").flatten().size)
        assertEquals(
            3,
            conflict.childGroups("example-father", mapOf("example-child-c" to "alternate-parentage")).flatten().size,
        )

        parentages[2] = parentages[2].with("father_id", JsonPrimitive("missing-person"))
        val invalid = dataset.with("parentages", parentages).toString()
        assertEquals(
            Failure.InvalidRelationships,
            assertFailsWith<FigureLibraryException> { FigureLibrary(invalid, verifiedOnly = false) }.failure,
        )
    }

    /** Swift `bundledStoreLoadsWithoutNetwork`, on the file the app bundles. */
    @Test
    fun bundledDatasetLoadsVerifiedPeople() {
        val library = productionLibrary()
        assertTrue(library.people.isNotEmpty())
        assertTrue(library.people.all { it.verified == true })
        assertEquals("Karbala", library.byID["abbas-ibn-ali"]?.deathPlace?.get("en"))
    }

    @Test
    fun unverifiedPeopleAndTheirRelationshipsAreExcluded() {
        assertTrue(FigureLibrary(example).people.isEmpty())
        val people = exampleObject().list("people").map { it.with("verified", JsonPrimitive(true)) }.toMutableList()
        people[0] = people[0].with("verified", JsonPrimitive(false))
        val excluded = people[0].getValue("id").jsonPrimitive.content
        val library = FigureLibrary(exampleObject().with("people", people).toString())
        assertNull(library.byID[excluded])
        assertTrue(
            library.parents.values
                .flatten()
                .all { it.childId != excluded && excluded !in it.parentIDs },
        )
        assertTrue(
            library.partners.values
                .flatten()
                .all { excluded !in it.partnerIds },
        )
    }

    @Test
    fun claimNotesAcceptLocalizedAndLegacyTextAndCitationsCanBeAbsent() {
        val base =
            """{"calendar":"hijri","era":"AH","precision":"exact","year":61,"month":1,"day":10,""" +
                """"original":"61 AH","status":"accepted","notes":NOTES}"""
        for (notes in listOf("""{"ar":"ملاحظة","en":"Note"}""", "\"Note\"")) {
            val date = FigureLibrary.json.decodeFromString<FigureDate>(base.replace("NOTES", notes))
            assertTrue(date.citations.isEmpty())
            assertEquals("Note", date.notes?.values?.get("en"))
        }
    }

    @Test
    fun namesAcceptCamelCaseFullNames() {
        val json =
            """{"id":"test","display_names":{},"names":{"ar":{"name":"أ","fullName":"أ ب","laqab":["ج"]}},""" +
                """"birth_dates":[],"death_dates":[]}"""
        val person = FigureLibrary.json.decodeFromString<Figure>(json)
        val ar = Locale.forLanguageTag("ar")
        assertEquals(listOf("أ ب"), person.names(Figure.NameKind.Full, ar))
        assertEquals(listOf("ج"), person.names(Figure.NameKind.Laqab, en))
    }

    @Test
    fun familyLinksThroughAqilAndFatima() {
        val library = productionLibrary()
        val ar = Locale.forLanguageTag("ar")
        assertEquals("مسلم بن عقيل بن أبي طالب بن عبد المطلب", library.lineage("muslim-ibn-aqil", ar))
        val ali = assertNotNull(library.parents["ali-ibn-abi-talib"]?.first())
        val siblings = library.siblings(ali.childId, ali)
        assertEquals(listOf("aqil-ibn-abi-talib"), siblings[SiblingDegree.Full]?.map { it.id })
        assertEquals("fatima-bint-al-hasan", library.parents["muhammad-al-baqir"]?.first()?.motherId)
        assertEquals("hasan-ibn-ali", library.parents["fatima-bint-al-hasan"]?.first()?.fatherId)
    }

    @Test
    fun browserSectionsRespectCuratedAndLocalizedOrder() {
        val library = productionLibrary()
        val sections = library.browserSections("", en)
        assertEquals(
            listOf(
                "infallibles",
                "otherInfallibles",
                "mothersOfInfallibles",
                "messengers",
                "prophetRelatives",
                "companions",
                "otherCompanions",
            ),
            sections.map { it.id },
        )
        assertEquals(sections.first().figures.map { it.id }, library.infallibleIDs)
        val alphabetical = setOf("otherInfallibles", "prophetRelatives", "companions", "otherCompanions")
        for (locale in listOf(en, Locale.forLanguageTag("ar"))) {
            val groups = library.browserSections("", locale)
            val collator = Collator.getInstance(locale)
            for (group in groups.filter { it.id in alphabetical }) {
                val names = group.figures.map { it.title(locale) }
                assertEquals(names.sortedWith(collator), names)
            }
            val mothers = groups.single { it.id == "mothersOfInfallibles" }
            assertEquals(
                listOf(
                    "prophet-muhammad",
                    "ali-ibn-abi-talib",
                    "fatima-al-zahra",
                    "abbas-ibn-ali",
                    "muhammad-al-baqir",
                ),
                mothers.figures.map { mothers.childByMother[it.id]?.id },
            )
            val curated = groups.filterNot { it.id in alphabetical }
            assertEquals(
                listOf(
                    listOf(
                        "prophet-muhammad",
                        "ali-ibn-abi-talib",
                        "fatima-al-zahra",
                        "hasan-ibn-ali",
                        "husayn-ibn-ali",
                        "ali-zayn-al-abidin",
                        "muhammad-al-baqir",
                        "jafar-al-sadiq",
                        "musa-al-kadhim",
                        "ali-al-ridha",
                        "muhammad-al-jawad",
                        "ali-al-hadi",
                        "hasan-al-askari",
                        "muhammad-al-mahdi",
                    ),
                    listOf(
                        "amina-bint-wahb",
                        "fatima-bint-asad",
                        "khadija-bint-khuwaylid",
                        "umm-al-banin",
                        "fatima-bint-al-hasan",
                    ),
                    listOf("prophet-ibrahim", "prophet-isa", "prophet-musa", "prophet-nuh"),
                ),
                curated.map { section -> section.figures.map { it.id } },
            )
        }

        val results = library.browserSections("abbas ibn ali", en)
        assertEquals(listOf("otherInfallibles"), results.map { it.id })
        assertEquals(listOf("abbas-ibn-ali"), results.flatMap { it.figures }.map { it.id })
    }

    @Test
    fun datasetsWithoutBrowserGroupsUseOneSection() {
        val library = FigureLibrary(example, verifiedOnly = false)
        val sections = library.browserSections("", en)
        assertEquals(listOf("all"), sections.map { it.id })
        assertEquals(library.people.map { it.id }, sections.flatMap { it.figures }.map { it.id })
    }

    @Test
    fun invalidBrowserGroupsAreRejected() {
        val ids = FigureLibrary(example, verifiedOnly = false).people.map { it.id }

        fun group(
            id: String,
            figures: List<String>,
        ) = buildJsonObject {
            put("id", id)
            put("figure_ids", buildJsonArray { figures.forEach { add(JsonPrimitive(it)) } })
        }
        val problems =
            mapOf(
                "duplicate group" to listOf(group("group", ids), group("group", emptyList())),
                "duplicate figure" to listOf(group("group", ids + ids[0])),
                "unknown figure" to listOf(group("group", ids.drop(1) + "missing-figure")),
                "unassigned figure" to listOf(group("group", ids.drop(1))),
            )
        for ((problem, groups) in problems) {
            val invalid = exampleObject().with("browser_groups", groups).toString()
            assertEquals(
                Failure.InvalidBrowserGroups,
                assertFailsWith<FigureLibraryException>(problem) { FigureLibrary(invalid) }.failure,
                problem,
            )
        }
    }

    @Test
    fun legacyNestedDatesAndNewHijriDefaults() {
        val nested = example.replace("\"year\": 40", "\"start\": {\"year\": 40}")
        val legacy = FigureLibrary(nested, verifiedOnly = false)
        assertEquals(
            40,
            legacy.people
                .first()
                .birthDates
                .first()
                .year,
        )
        assertEquals(
            FigureDate.CalendarKind.Hijri,
            productionLibrary()
                .byID
                .getValue("muhammad-al-mahdi")
                .birthDates
                .first()
                .calendar,
        )
    }

    @Test
    fun unsupportedVersionsAreRejected() {
        val invalid = exampleObject().with("schema_version", JsonPrimitive(3)).toString()
        assertEquals(
            Failure.UnsupportedVersion,
            assertFailsWith<FigureLibraryException> { FigureLibrary(invalid) }.failure,
        )
    }

    @Test
    fun optionalPlacesDecodeAndLocalizeWithoutChangingLegacyRecords() {
        val people = exampleObject().list("people")
        people[0] =
            people[0]
                .with(
                    "birth_place",
                    buildJsonObject {
                        put("en", "Birthplace")
                        put("ar", "مكان الولادة")
                    },
                ).with("death_place", buildJsonObject { put("en", "Deathplace") })
        val library = FigureLibrary(exampleObject().with("people", people).toString(), verifiedOnly = false)
        val person = library.people.first()
        assertEquals("مكان الولادة", person.birthPlace?.let { Figure.localized(it, Locale.forLanguageTag("ar")) })
        assertEquals("Deathplace", person.deathPlace?.get("en"))
        assertNull(library.people.last().birthPlace)
    }

    @Test
    fun ageEstimatesRespectEraBoundariesAndMissingDates() {
        fun person(
            birth: String,
            death: String,
        ): Figure =
            FigureLibrary.json.decodeFromString(
                """{"id":"test","display_names":{},"names":{},"birth_dates":$birth,"death_dates":$death}""",
            )

        fun date(
            year: Int,
            month: Int? = null,
            day: Int? = null,
            era: String = "AH",
            calendar: String = "hijri",
        ): String {
            var point = "\"year\":$year"
            if (month != null) point += ",\"month\":$month"
            if (day != null) point += ",\"day\":$day"
            return """[{"calendar":"$calendar","era":"$era","precision":"approximate",$point,""" +
                """"original":"estimate","status":"accepted"}]"""
        }
        assertEquals(FigureAge(35), person(date(26), date(61)).age)
        assertEquals(FigureAge(63), person(date(53, era = "BH"), date(11)).age)
        assertEquals(FigureAge(81), person(date(85, era = "BH"), date(4, era = "BH")).age)
        assertEquals(
            FigureAge(1),
            person(date(1, era = "BCE", calendar = "gregorian"), date(1, era = "CE", calendar = "gregorian")).age,
        )
        assertNull(person("[]", date(61)).age)
        assertNull(person(date(255), "[]").age)
        assertNull(person(date(61), date(26)).age)
        assertNull(person(date(26), date(680, era = "CE", calendar = "gregorian")).age)

        assertEquals(FigureAge(35), person(date(26, month = 12, day = 20), date(61)).age)
        assertEquals(FigureAge(1, 1), person(date(26, month = 12, day = 20), date(28, month = 1)).age)
        assertEquals(FigureAge(1, 0), person(date(26, month = 12, day = 20), date(28, month = 1, day = 19)).age)
        assertEquals(FigureAge(1, 1), person(date(26, month = 12, day = 20), date(28, month = 1, day = 20)).age)
        assertNull(person(date(26, month = 12), date(26, month = 11)).age)
        assertNull(person(date(26, month = 12, day = 20), date(26, month = 12, day = 19)).age)
    }
}
