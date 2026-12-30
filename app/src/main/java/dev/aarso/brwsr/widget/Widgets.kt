package dev.aarso.brwsr.widget

import android.content.Context
import android.text.format.DateFormat
import com.asystemofcells.widgetkit.Face
import com.asystemofcells.widgetkit.KitWidget
import com.asystemofcells.widgetkit.WidgetKit
import com.asystemofcells.widgetkit.WidgetSwitch
import dev.aarso.brwsr.BrwsrApp
import dev.aarso.brwsr.MainActivity
import dev.aarso.brwsr.R
import dev.aarso.brwsr.data.DayCount
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import java.text.NumberFormat
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/** brwsr's home screen widgets (docs/WIDGETS.md). Sizes, colours and large text are widget-kit's; the words are here. */
val BRWSR_WIDGETS: Array<Class<out KitWidget>> = arrayOf(
    SearchWidget::class.java, PagesWidget::class.java, SitesWidget::class.java, BlockingWidget::class.java, KeptWidget::class.java,
)

/** The press that shows or hides names on one placed widget. Off until pressed. */
private const val NAMES = "names"

private fun press(c: Context, ask: WidgetAsk) = WidgetKit.open(c, MainActivity::class.java, ask.word)
private fun number(n: Number): String = NumberFormat.getIntegerInstance().format(n)
private fun Context.count(plural: Int, n: Int): String = resources.getQuantityString(plural, n, number(n))

private fun Context.date(day: LocalDate, skeleton: String): String {
    val locale = resources.configuration.locales[0]
    return day.format(DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, skeleton), locale))
}

private fun Context.date(at: Long): String = date(Instant.ofEpochMilli(at).atZone(ZoneId.systemDefault()).toLocalDate(), "dMMM")

abstract class BrwsrWidget : KitWidget() {
    /** The app's own state, read where the app changes it: on the main thread. */
    protected fun <T> read(c: Context, what: BrwsrApp.() -> T): T =
        runBlocking(Dispatchers.Main) { (c.applicationContext as BrwsrApp).what() }

    override fun trouble(c: Context): Face = Face().label(c.getString(R.string.app_name)).title(c.getString(R.string.w_trouble))
        .glyph(R.drawable.w_pages).tap(press(c, WidgetAsk.Pages))

    protected fun search(c: Context, main: Boolean = false) =
        Face.Pad(R.drawable.w_search, c.getString(R.string.w_search), main, press(c, WidgetAsk.Search))

    protected fun wall(c: Context) = Face.Pad(R.drawable.w_pages, c.getString(R.string.w_pages_short), press(c, WidgetAsk.Pages))

    /** Always the first button: a widget two cells wide has room for only one. */
    protected fun names(c: Context, id: Int, shown: Boolean) = Face.Pad(
        if (shown) R.drawable.w_hide else R.drawable.w_show, c.getString(if (shown) R.string.w_hide else R.string.w_show), !shown,
        WidgetSwitch.press(c, id, NAMES),
    )

    /** The first name is the line that is there at every size; the others follow where there is room. */
    protected fun named(c: Context, label: Int, glyph: Int, names: List<Named>): Face {
        val first = names.first()
        val f = Face().label(c.getString(label)).title(first.title).glyph(glyph).tap(press(c, first.ask))
        names.drop(1).forEach { f.row(Face.Row(it.title, it.site, "", 0, press(c, it.ask))) }
        return f
    }

    protected fun made(c: Context, titles: Int): List<Named> = c.resources.getStringArray(titles).map {
        val (title, site) = it.split('|')
        Named(title, site, WidgetAsk.Pages)
    }
}

/** The address bar, one press away. */
class SearchWidget : BrwsrWidget() {
    override fun face(c: Context, widgetId: Int): Face = face(c, read(c) { settings.searchEngine.label })
    override fun sample(c: Context): Face = face(c, "DuckDuckGo")

    private fun face(c: Context, engine: String) = Face().label(c.getString(R.string.app_name)).title(c.getString(R.string.w_search))
        .body(engine).glyph(R.drawable.w_search)
        .pad(search(c, main = true)).pad(wall(c))
        .pad(Face.Pad(R.drawable.w_shield, c.getString(R.string.w_blocking), press(c, WidgetAsk.Blocking)))
        .tap(press(c, WidgetAsk.Search))
}

/** The pages left open. */
class PagesWidget : BrwsrWidget() {
    override fun face(c: Context, widgetId: Int): Face {
        val show = WidgetSwitch.on(c, widgetId, NAMES)
        val s = read(c) { pagesState(settings.restoreUrls.lines(), history::titleOf, show) }
        if (s.count == 0) {
            return Face().label(c.getString(R.string.w_open)).title(c.getString(R.string.w_pages_none)).body(c.getString(R.string.w_pages_none_body))
                .glyph(R.drawable.w_pages).pad(search(c, main = true)).tap(press(c, WidgetAsk.Search))
        }
        if (!show) {
            return Face().label(c.getString(R.string.w_open)).title(c.count(R.plurals.w_n_pages, s.count)).figure().body(c.getString(R.string.w_pages_hidden))
                .glyph(R.drawable.w_pages).pad(names(c, widgetId, false)).pad(wall(c)).tap(press(c, WidgetAsk.Pages))
        }
        return shown(c, s.names).pad(names(c, widgetId, true)).pad(wall(c))
    }

    override fun sample(c: Context): Face = shown(c, made(c, R.array.w_sample_pages)).pad(wall(c)).pad(search(c))

    private fun shown(c: Context, names: List<Named>) = named(c, R.string.w_open, R.drawable.w_pages, names)
}

/** The sites pinned to the landing wall, then the ones visited most. */
class SitesWidget : BrwsrWidget() {
    override fun face(c: Context, widgetId: Int): Face {
        val show = WidgetSwitch.on(c, widgetId, NAMES)
        val s = read(c) { sitesState(topSites.ranked(Int.MAX_VALUE), show) }
        if (s.count == 0) {
            return Face().label(c.getString(R.string.w_sites)).title(c.getString(R.string.w_sites_none)).body(c.getString(R.string.w_sites_none_body))
                .glyph(R.drawable.w_sites).pad(search(c, main = true)).tap(press(c, WidgetAsk.Search))
        }
        if (!show) {
            return Face().label(c.getString(R.string.w_sites)).title(c.count(R.plurals.w_n_sites, s.count)).figure().body(c.getString(R.string.w_sites_hidden))
                .glyph(R.drawable.w_sites).pad(names(c, widgetId, false)).pad(search(c)).tap(press(c, WidgetAsk.Pages))
        }
        return shown(c, s.names).pad(names(c, widgetId, true)).pad(search(c))
    }

    override fun sample(c: Context): Face = shown(c, made(c, R.array.w_sample_sites)).pad(search(c)).pad(wall(c))

    private fun shown(c: Context, names: List<Named>) = named(c, R.string.w_sites, R.drawable.w_sites, names)
}

/** What brwsr refuses, and how much it refused on the latest day. The day is always named, so the number can't go stale. */
class BlockingWidget : BrwsrWidget() {
    override fun face(c: Context, widgetId: Int): Face = face(c, read(c) {
        BlockingState(DayCount.parse(settings.blockedDay), settings.adblock, settings.blockPopups,
            cookieSites(rules.all, settings.rejectCookies), settings.listsUpdatedAt)
    })

    override fun sample(c: Context): Face =
        face(c, BlockingState(DayCount(LocalDate.now(), 128), ads = true, popups = true, cookieSites = 0, listsAt = System.currentTimeMillis()))

    private fun face(c: Context, s: BlockingState): Face {
        val f = Face().glyph(R.drawable.w_shield).tap(press(c, WidgetAsk.Blocking))
        val latest = s.latest
        when {
            !s.ads -> f.label(c.getString(R.string.app_name)).title(c.getString(R.string.w_blocking_off))
            latest == null -> f.label(c.getString(R.string.w_blocking)).title(c.getString(R.string.w_blocked, number(0))).figure()
            else -> f.label(c.date(latest.day, "dMMM")).title(c.getString(R.string.w_blocked, number(latest.count))).figure()
        }
        val rows = listOf(
            R.string.w_ads to c.getString(if (s.ads) R.string.w_is_blocked else R.string.w_is_allowed),
            R.string.w_cookies to when (s.cookieSites) {
                null -> c.getString(R.string.w_is_allowed)
                0 -> c.getString(R.string.w_is_refused)
                else -> c.count(R.plurals.w_n_sites_allowed, s.cookieSites)
            },
            R.string.w_popups to c.getString(if (s.popups) R.string.w_is_blocked else R.string.w_is_allowed),
            R.string.w_lists to if (s.listsAt > 0) c.getString(R.string.w_fetched, c.date(s.listsAt)) else c.getString(R.string.w_not_fetched),
        )
        rows.forEach { (name, state) -> f.row(Face.Row(c.getString(name), state, "", 0, null)) }
        return f.says((listOf(f.label, f.title) + rows.map { (name, state) -> c.getString(name) + ": " + state }).joinToString(". "))
    }
}

/** How much this phone remembers, and the way to clear it. */
class KeptWidget : BrwsrWidget() {
    override fun face(c: Context, widgetId: Int): Face = face(c, read(c) {
        KeptState(
            pages = history.entries().size,
            open = pagesState(settings.restoreUrls.lines(), { "" }, show = false).count,
            sites = sitesState(topSites.ranked(Int.MAX_VALUE), show = false).count,
            cookieSites = cookieSites(rules.all, settings.rejectCookies),
            changed = changedSites(rules.all),
        )
    })

    override fun sample(c: Context): Face = face(c, KeptState(pages = 84, open = 4, sites = 9, cookieSites = 2, changed = 3))

    private fun face(c: Context, s: KeptState): Face {
        val f = Face().label(c.getString(R.string.w_kept_here)).glyph(R.drawable.w_phone).tap(press(c, WidgetAsk.Data))
        if (s.nothing) return f.title(c.getString(R.string.w_kept_none)).body(c.getString(R.string.w_kept_none_body))
        f.title(c.count(R.plurals.w_n_pages, s.pages)).figure()
        val rows = listOf(
            R.string.w_open to number(s.open),
            R.string.w_sites_visited to number(s.sites),
            R.string.w_cookies_allowed to (s.cookieSites?.let(::number) ?: c.getString(R.string.w_everywhere)),
            R.string.w_sites_changed to number(s.changed),
        )
        rows.forEach { (name, n) -> f.row(Face.Row(c.getString(name), "", n, 0, null)) }
        f.pad(Face.Pad(R.drawable.w_clear, c.getString(R.string.w_clear), press(c, WidgetAsk.Data)))
        return f.says((listOf(f.label, f.title) + rows.map { (name, n) -> c.getString(name) + ": " + n }).joinToString(". "))
    }
}
