package dev.aarso.brwsr

import dev.aarso.brwsr.adblock.FilterEngine
import dev.aarso.brwsr.core.Corner
import dev.aarso.brwsr.core.DownloadName
import dev.aarso.brwsr.core.Hosts
import dev.aarso.brwsr.core.NavPolicy
import dev.aarso.brwsr.core.OmniEntry
import dev.aarso.brwsr.core.OmniIndex
import dev.aarso.brwsr.core.OmniKind
import dev.aarso.brwsr.core.OrbActions
import dev.aarso.brwsr.core.OrbPull
import dev.aarso.brwsr.core.PullDir
import dev.aarso.brwsr.core.SearchEngine
import dev.aarso.brwsr.core.UrlInput
import dev.aarso.brwsr.core.WallDensity
import dev.aarso.brwsr.core.WebSuggest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * The cases in `fixtures/`, which the C++ core behind the other platforms runs too
 * (`platforms/core/tests/test_core.cpp`), so the two can't drift apart.
 */
class SharedFixturesTest {
    private class Row(val at: String, val f: List<String>) {
        operator fun get(i: Int) = f[i]
        fun orNull(i: Int) = f[i].ifEmpty { null }
    }

    private fun rows(name: String): List<Row> = File("../fixtures/$name").readLines(Charsets.UTF_8)
        .mapIndexed { i, l -> i + 1 to l }
        .filter { (_, l) -> l.isNotEmpty() && !l.startsWith("#") }
        .map { (n, l) -> Row("$name:$n $l", l.split('\t').map(::unescape)) }

    private fun unescape(s: String): String {
        if (s == "~") return ""
        val out = StringBuilder()
        var i = 0
        while (i < s.length) {
            val c = s[i++]
            if (c != '\\' || i >= s.length) { out.append(c); continue }
            when (val e = s[i++]) {
                't' -> out.append('\t')
                'n' -> out.append('\n')
                'u' -> { out.append(s.substring(i, i + 4).toInt(16).toChar()); i += 4 }
                else -> out.append(e)
            }
        }
        return out.toString()
    }

    private fun list(v: Collection<String>) = v.joinToString(" | ")
    private fun num(f: Float) = if (f == f.toInt().toFloat()) f.toInt().toString() else f.toString()

    @Test fun logic() {
        val ddg = SearchEngine.DuckDuckGo
        for (r in rows("logic.tsv")) {
            val got = when (r[0]) {
                "resolve" -> UrlInput.resolve(r[1], ddg)
                "outside" -> UrlInput.fromOutside(r[1], ddg)
                "guessed" -> UrlInput.schemeWasGuessed(r[1], r[2])
                "pretty" -> UrlInput.pretty(r[1])
                "registrable" -> Hosts.registrable(r[1])
                "hostOf" -> Hosts.hostOf(r[1]).orEmpty()
                "thirdParty" -> Hosts.isThirdParty(r[1], r.orNull(2))
                "suffixes" -> list(Hosts.suffixes(r[1]).toList())
                "displayName" -> Hosts.displayName(r[1])
                "classify" -> NavPolicy.classify(r[1], r[2].toBoolean())
                "upgrade" -> NavPolicy.upgrade(r[1]).orEmpty()
                "downloadName" -> DownloadName.clean(r[1])
                "downloadSize" -> DownloadName.size(r[1].toLong()).orEmpty()
                "shouldAsk" -> WebSuggest.shouldAsk(r[1])
                "suggest" -> list(WebSuggest.parse(r[1], r[2], r[3].toInt()))
                "key" -> OmniIndex.key(r[1])
                "cols" -> WallDensity.colsFor(r[1].toInt(), r[2].toFloat())
                "pull" -> OrbPull.direction(r[1].toFloat(), r[2].toFloat())
                "orbOffset" -> num(OrbPull.offset(r[1].toFloat(), r[2].toBoolean()))
                "arm" -> num(OrbPull.armDistance(PullDir.valueOf(r[1]), Corner.valueOf(r[2]), r[3].toFloat(), 54f))
                "action" -> OrbActions.of(PullDir.valueOf(r[1]), r[2].toBoolean())
                "pullEnabled" -> OrbActions.enabled(PullDir.valueOf(r[1]), r[2].toBoolean(), r[3].toBoolean())
                "corner" -> Corner.nearest(r[1].toFloat(), r[2].toFloat(), r[3].toFloat(), r[4].toFloat())
                else -> error("${r.at}: unknown question")
            }
            assertEquals(r.at, r.f.last(), got.toString())
        }
    }

    @Test fun filters() {
        var b = FilterEngine.Builder()
        var e: FilterEngine? = null
        for (r in rows("filters.tsv")) {
            if (r[0] == "engine") { b = FilterEngine.Builder(); e = null; continue }
            if (r[0] == "rule") { b.addLine(r[1]); continue }
            val f = e ?: b.build().also { e = it }
            when (r[0]) {
                "block" -> assertEquals(r.at, r[3].toBoolean(), f.shouldBlock(r[1], r.orNull(2)))
                "blockedDomain" -> assertEquals(r.at, r[2].toBoolean(), f.isBlockedDomain(r[1]))
                "site" -> assertEquals(r.at, r[2], list(f.siteSelectorsFor(r[1])))
                "skipped" -> assertEquals(r.at, r[1].toInt(), b.skipped)
                "generic" -> assertEquals(r.at, r[1], list(f.genericSelectors))
                "lowly" -> assertEquals(r.at, r[1], list(f.genericLowly))
                "keyed" -> assertEquals(r.at, r[2], list(f.genericFor(r[1].split(" | "))))
                "except" -> assertEquals(r.at, r[2], list(f.genericSelectorsExcept(r[1])))
                else -> error("${r.at}: unknown question")
            }
        }
    }

    @Test fun omni() {
        val now = 1_800_000_000_000L
        val open = ArrayList<OmniEntry>()
        val hist = ArrayList<OmniEntry>()
        var asked = 0
        for (r in rows("omni.tsv")) when (r[0]) {
            "case" -> { open.clear(); hist.clear() }
            "open" -> open += OmniEntry(r[1], r[2], OmniKind.Open)
            "hist" -> hist += OmniEntry(r[1], r[2], OmniKind.History, r[3].toInt(), now - r[4].toLong() * 86_400_000L)
            "find" -> { asked++; assertEquals(r.at, r[3], list(OmniIndex.search(r[1], open, hist, now, r[2].toInt()).map { it.url })) }
            else -> error("${r.at}: unknown question")
        }
        assertTrue(asked > 5)
    }
}
