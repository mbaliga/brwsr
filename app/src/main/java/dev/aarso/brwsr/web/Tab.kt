package dev.aarso.brwsr.web

import android.webkit.WebView
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import androidx.webkit.ScriptHandler
import dev.aarso.brwsr.core.Hosts
import dev.aarso.brwsr.core.PageAddress
import java.util.UUID

/** Why a page isn't there. [canContinue] = the user may choose to open it over plain http. */
data class PageProblem(val kind: Kind, val url: String, val detail: String, val canContinue: Boolean = false) {
    enum class Kind { Certificate, NoHttps, Failed }
}

/**
 * One page. Compose reads the state; the WebView is owned here and outlives recomposition.
 *
 * The WebView is made on first use: pages restored from last time are only a card on the wall
 * until they are opened, so starting with twenty open pages costs the same as starting with none.
 */
class Tab(val id: Long, private val create: (Tab) -> WebView) {
    /** The WebView if this page has been opened; never makes one. The UI reads this. */
    var webViewOrNull: WebView? by mutableStateOf(null)
        private set

    val webView: WebView get() = webViewOrNull ?: create(this).also { webViewOrNull = it }

    /** Takes the WebView away (closed, or its renderer died). The next use makes a fresh one. */
    fun releaseWebView(): WebView? = webViewOrNull.also {
        webViewOrNull = null
        pageScripts.clear()
        desktopScript = null
    }

    /** An address waiting to be loaded when this page is next shown. */
    var pendingUrl: String? = null

    /** Bridge secret for this WebView (see [JsBridge]). */
    val token: String = UUID.randomUUID().toString().replace("-", "")

    internal var address by mutableStateOf(PageAddress())
    /** The address to show: the refused page's while its notice is up, else [PageAddress.shown]. */
    val url: String? get() = problem?.url ?: address.shown
    /** The site [url] names: whose switches the menu shows and changes. */
    val site: String? get() = Hosts.hostOf(url.orEmpty())
    /** The site of the page that is really there: whose pictures, icon and hidden parts these are. */
    val arrivedSite: String? get() = Hosts.hostOf(address.arrived.orEmpty())
    var title by mutableStateOf("")
    var progress by mutableIntStateOf(100)
    private var ownIcon by mutableStateOf<Pair<String, ImageBitmap>?>(null)
    /** The page's icon, only while its own site is the one shown. */
    val favicon: ImageBitmap? get() = ownIcon?.takeIf { it.first == site }?.second
    var thumb by mutableStateOf<ImageBitmap?>(null)
    var canGoBack by mutableStateOf(false)
    var canGoForward by mutableStateOf(false)
    /** Showing the Top Sites wall instead of the page. */
    var landing by mutableStateOf(true)
    var desktop by mutableStateOf(false)
    var reading by mutableStateOf(false)
    var problem by mutableStateOf<PageProblem?>(null)
    var nakdNow by mutableStateOf(false)
    var blocked by mutableIntStateOf(0)

    /** Set while an https address stands in for the http one that was asked for. */
    internal var upgradedFrom: String? = null
    /** The address asked for was itself plain http (typed, linked or shared that way). */
    internal var httpAsked = false
    /** Where the page is on its way to, so a bad certificate can be told from a bad picture's. */
    internal var navigatingTo: String? = null
    internal var lastCrash = -60_000L
    internal var opener: Tab? = null
    /** Opened by a page rather than by the user: closed again if it turns out to be an ad. */
    internal var popup = false
    /** A page opened this and nothing has arrived in it yet, so there is no address to give it. */
    val opening: Boolean get() = popup && url == null

    fun keepIcon(site: String, icon: ImageBitmap) { ownIcon = site to icon }

    /** The site requests are judged by: where the page is heading, once it is. Read from WebView IO threads. */
    @Volatile var pageHost: String? = null
    @Volatile var adblockActive: Boolean = true

    /** Smallest zoom the page has had since it loaded; a pinch-in at that zoom means "show tabs". */
    var minScale: Float = Float.MAX_VALUE

    internal val pageScripts = ArrayList<ScriptHandler>()
    internal var desktopScript: ScriptHandler? = null
    internal var lastRecorded: String? = null
    internal var siteCssPushedFor: String? = null
}
