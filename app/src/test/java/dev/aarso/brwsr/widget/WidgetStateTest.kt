package dev.aarso.brwsr.widget

import dev.aarso.brwsr.data.BlockedDay
import dev.aarso.brwsr.data.DayCount
import dev.aarso.brwsr.data.Site
import dev.aarso.brwsr.data.SiteRule
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

/** What the home screen widgets say when empty, in use, and with names hidden. */
class WidgetStateTest {
    private val urls = listOf("https://ferries.example/times", "", "https://www.tides.example/")
    private fun title(url: String) = if ("ferries" in url) "Ferry times" else ""

    @Test fun hiddenPagesAreOnlyACount() {
        val s = pagesState(urls, ::title, show = false)
        assertEquals(2, s.count)
        assertTrue(s.names.isEmpty())
        listOf("ferr", "Ferr", "tides", "example").forEach { assertFalse(it in s.toString()) }
    }

    @Test fun shownPagesStartWithTheOneInFront() {
        val s = pagesState(urls, ::title, show = true)
        assertEquals(listOf("tides.example", "Ferry times"), s.names.map { it.title })
        assertEquals("ferries.example", s.names[1].site)
    }

    @Test fun noPagesIsZeroNotOne() {
        assertEquals(0, pagesState("".lines(), ::title, show = true).count)
        assertEquals(0, pagesState(listOf("about:blank", "javascript:alert(1)"), ::title, show = true).count)
    }

    @Test fun aLongListIsCountedInFullAndNamedInPart() {
        val s = pagesState(List(40) { "https://a$it.example/" }, { "" }, show = true)
        assertEquals(40, s.count)
        assertTrue(s.names.size < 10)
    }

    @Test fun sitesAreOnesThePersonChose() {
        val sites = listOf(
            Site("library.example", "https://library.example/", "Library", pinned = true),
            Site("tides.example", "https://tides.example/", "", visits = 3),
            Site("en.wikipedia.org", "https://en.wikipedia.org/", "Wikipedia"),
        )
        assertEquals(ListState(2, emptyList()), sitesState(sites, show = false))
        assertEquals(listOf("Library", "tides.example"), sitesState(sites, show = true).names.map { it.title })
        assertEquals(0, sitesState(sites.drop(2), show = true).count)
    }

    @Test fun aPressNeverSpellsOutAnAddress() {
        val words = pagesState(urls, ::title, show = true).names.map { it.ask.word }
        words.forEach { assertTrue(Regex("page:[0-9a-f]{16}").matches(it)) }
        assertEquals(2, words.toSet().size)
    }

    @Test fun onlyKnownWordsOpenAnything() {
        val id = WidgetAsk.idOf("https://tides.example/")
        listOf(WidgetAsk.Search, WidgetAsk.Pages, WidgetAsk.Blocking, WidgetAsk.Data, WidgetAsk.Page(id), WidgetAsk.Site(id))
            .forEach { assertEquals(it, WidgetAsk.of(it.word)) }
        listOf("", "clear", "page:", "page:https://evil.example", "site:$id/", "other:$id", "https://evil.example")
            .forEach { assertNull(it, WidgetAsk.of(it)) }
    }

    @Test fun blockedDayCountsOneDayOnly() {
        var today = LocalDate.of(2026, 12, 30)
        val d = BlockedDay("") { today }
        assertEquals("", d.text())
        d.add(); d.add()
        assertEquals("2026-12-30 2", d.text())
        assertEquals(DayCount(today, 2), DayCount.parse(d.text()))
        assertEquals("2026-12-30 3", BlockedDay(d.text()) { today }.apply { add() }.text())
        today = today.plusDays(1)
        d.add()
        assertEquals("2026-12-31 1", d.text())
        d.clear()
        assertEquals("", d.text())
    }

    @Test fun aSpoiltCountIsNoCount() {
        listOf("", "2026-12-30", "2026-12-30 x", "2026-12-30 0", "2026-12-30 -4", "30/12 4").forEach { assertNull(it, DayCount.parse(it)) }
    }

    @Test fun cookiesAndChangesAreCountedApart() {
        val rules = mapOf("a.example" to SiteRule(cookies = true), "b.example" to SiteRule(cookies = true, dark = true), "c.example" to SiteRule(nakd = true))
        assertEquals(2, cookieSites(rules, refused = true))
        assertNull(cookieSites(rules, refused = false))
        assertEquals(2, changedSites(rules))
    }

    @Test fun nothingKeptMeansNothingAtAll() {
        assertTrue(KeptState(0, 0, 0, 0, 0).nothing)
        assertTrue(KeptState(0, 0, 0, null, 0).nothing)
        assertFalse(KeptState(0, 1, 0, 0, 0).nothing)
        assertFalse(KeptState(0, 0, 0, 1, 0).nothing)
    }
}
