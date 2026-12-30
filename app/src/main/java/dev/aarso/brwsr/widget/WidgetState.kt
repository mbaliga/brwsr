package dev.aarso.brwsr.widget

import dev.aarso.brwsr.core.Hosts
import dev.aarso.brwsr.core.NavPolicy
import dev.aarso.brwsr.core.UrlInput
import dev.aarso.brwsr.data.DayCount
import dev.aarso.brwsr.data.Site
import dev.aarso.brwsr.data.SiteRule

/**
 * What each widget may say, worked out with no Android in it so it is tested on the JVM. A name or an address
 * is in here only when the person pressed Show on that widget; otherwise there is only a count.
 */

/** A page or a site by name. */
data class Named(val title: String, val site: String, val ask: WidgetAsk)

data class ListState(val count: Int, val names: List<Named>)

/** The open pages, the last one first: that is the page brwsr puts in front when it starts. */
fun pagesState(urls: List<String>, titleOf: (String) -> String, show: Boolean): ListState {
    val open = urls.filter(NavPolicy::isWeb).asReversed()
    return ListState(open.size, if (!show) emptyList() else open.take(MOST_ROWS).map { url ->
        val site = Hosts.hostOf(url).orEmpty()
        Named(titleOf(url).ifBlank { UrlInput.pretty(url) }, site, WidgetAsk.Page(WidgetAsk.idOf(url)))
    })
}

/** Sites the person pinned or has been to. The ones brwsr starts out with are neither. */
fun sitesState(ranked: List<Site>, show: Boolean): ListState {
    val own = ranked.filter { it.pinned || it.visits > 0 }
    return ListState(own.size, if (!show) emptyList() else own.take(MOST_ROWS).map {
        Named(it.title.ifBlank { it.host }, it.host, WidgetAsk.Site(WidgetAsk.idOf(it.host)))
    })
}

data class BlockingState(
    /** The latest day anything was blocked, or null when nothing has been. */
    val latest: DayCount?,
    val ads: Boolean,
    val popups: Boolean,
    /** Cookies are refused except on this many sites, or null when they are allowed everywhere. */
    val cookieSites: Int?,
    /** When the filter lists were last fetched, or 0. */
    val listsAt: Long,
)

data class KeptState(val pages: Int, val open: Int, val sites: Int, val cookieSites: Int?, val changed: Int) {
    val nothing get() = pages == 0 && open == 0 && sites == 0 && changed == 0 && (cookieSites ?: 0) == 0
}

fun cookieSites(rules: Map<String, SiteRule>, refused: Boolean): Int? = if (refused) rules.values.count { it.cookies } else null

/** Sites with a change of the person's own, other than allowing cookies. */
fun changedSites(rules: Map<String, SiteRule>): Int = rules.values.count { it.copy(cookies = false) != SiteRule() }

private const val MOST_ROWS = 7
