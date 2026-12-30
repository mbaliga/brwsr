package dev.aarso.brwsr.web

import android.annotation.SuppressLint
import android.app.DownloadManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import android.net.http.SslError
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.Message
import android.os.SystemClock
import android.view.View
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.GeolocationPermissions
import android.webkit.JsPromptResult
import android.webkit.JsResult
import android.webkit.PermissionRequest
import android.webkit.RenderProcessGoneDetail
import android.webkit.ServiceWorkerClient
import android.webkit.ServiceWorkerController
import android.webkit.SslErrorHandler
import android.webkit.URLUtil
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Toast
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.graphics.asImageBitmap
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import dev.aarso.brwsr.adblock.FilterLists
import dev.aarso.brwsr.adblock.RequestKind
import dev.aarso.brwsr.core.DownloadName
import dev.aarso.brwsr.core.Hosts
import dev.aarso.brwsr.core.LinkKind
import dev.aarso.brwsr.core.NavPolicy
import dev.aarso.brwsr.core.OmniIndex
import dev.aarso.brwsr.core.PageAddress
import dev.aarso.brwsr.core.SiteOrigins
import dev.aarso.brwsr.core.UrlInput
import dev.aarso.brwsr.data.History
import dev.aarso.brwsr.data.Settings
import dev.aarso.brwsr.data.SiteRule
import dev.aarso.brwsr.data.SiteRules
import dev.aarso.brwsr.data.TextZap
import dev.aarso.brwsr.data.TopSites
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.launch
import org.json.JSONObject
import java.io.ByteArrayInputStream

/** What the browser needs from its Activity. */
interface BrowserHost {
    fun chooseFiles(intent: Intent, callback: ValueCallback<Array<Uri>>): Boolean
    fun launchExternal(intent: Intent): Boolean
    fun enterVideoFullscreen(view: View, onExit: () -> Unit)
    fun exitVideoFullscreen()
    /** Android 8 and 9 need a permission before a file can be saved to Downloads. */
    fun withDownloadAccess(run: () -> Unit)
}

/** A file a page wants to save, waiting for the user's yes. */
data class DownloadAsk(
    val url: String, val name: String, val size: String?, val from: String,
    internal val userAgent: String, internal val mime: String?, internal val cookie: String?,
)

/** Zappr's UI state (the page does the inspecting; native shows the controls). */
class ZapprState {
    var active by mutableStateOf(false)
    var desc by mutableStateOf<String?>(null)
    var similarCount by mutableStateOf(0)
    var searchCount by mutableStateOf(-1)
    var searchMode by mutableStateOf("none")
    var searchUp by mutableStateOf(0)
    fun reset() { desc = null; similarCount = 0; searchCount = -1; searchMode = "none"; searchUp = 0 }
}

@SuppressLint("SetJavaScriptEnabled")
class Browser(
    private val context: Context,
    val settings: Settings,
    val rules: SiteRules,
    val topSites: TopSites,
    val history: History,
    val filters: FilterLists,
    private val scope: CoroutineScope,
) {
    var host: BrowserHost? = null
    private val scripts = Scripts(context)
    private val main = Handler(Looper.getMainLooper())
    private var nextId = 1L

    val tabs = mutableStateListOf<Tab>()
    var current by mutableStateOf<Tab?>(null)
        private set
    val zappr = ZapprState()
    /** The file waiting for a yes, if any. One at a time: a page can't queue up a pile of them. */
    var download by mutableStateOf<DownloadAsk?>(null)
        private set
    private val gate = CookieGate()
    /** Hosts the user chose to open without https, until the app closes. */
    private val plainHttpOk = HashSet<String>()
    private var workersGuarded = false
    private val docStart = WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)

    private val mobileUa: String by lazy {
        WebSettings.getDefaultUserAgent(context)
            .replace("; wv)", ")")
            .replace(Regex("Version/\\d+\\.\\d+ "), "")
    }
    private val desktopUa: String by lazy {
        val chrome = Regex("Chrome/[\\d.]+").find(mobileUa)?.value ?: "Chrome/130.0.0.0"
        "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) $chrome Safari/537.36"
    }

    init {
        @OptIn(FlowPreview::class)
        scope.launch {
            // Any change to rules, look, or the compiled filters re-arms every tab's script.
            snapshotFlow {
                listOf(rules.all, settings.globalCss, settings.cosmetic, settings.adblock, settings.sendGpc, filters.generation)
            }.debounce(150).collect { refreshScripts() }
        }
    }

    // ---- tabs ------------------------------------------------------------------------------

    fun newTab(url: String? = null, select: Boolean = true): Tab {
        val tab = Tab(nextId++, ::openWebView)
        tabs += tab
        if (select) select(tab)
        if (url != null) load(tab, url)
        return tab
    }

    fun select(tab: Tab) {
        if (zappr.active) stopZappr()
        current?.takeIf { it !== tab }?.let { captureThumb(it, keep = true) }
        current = tab
        tab.webViewOrNull?.onResume()
        if (!tab.landing) wake(tab)
        followCookies(tab)
    }

    fun close(tab: Tab) {
        val i = tabs.indexOf(tab)
        if (i < 0) return
        val onWall = tab.landing
        tabs.removeAt(i)
        tab.releaseWebView()?.let(::discard)
        if (current === tab) {
            current = null
            if (tabs.isEmpty()) { newTab(); return }
            // Closing from the wall stays on the wall, whichever page is next in line.
            val next = tab.opener?.takeIf { it in tabs } ?: tabs[(i - 1).coerceAtLeast(0)]
            if (onWall) next.landing = true
            select(next)
        }
    }

    private fun discard(wv: WebView) {
        (wv.parent as? ViewGroup)?.removeView(wv)
        wv.destroy()
    }

    fun goHome() {
        val t = current ?: return
        if (zappr.active) stopZappr()
        captureThumb(t, keep = true)
        t.landing = true
    }

    fun showPage() {
        val t = current ?: return
        if (t.url == null) return
        t.landing = false
        wake(t)
    }

    /** Loads a page that has only been a card since the app started. */
    private fun wake(t: Tab) { t.pendingUrl?.let { load(t, it) } }

    /** Pages on the wall: every tab that has an address. */
    val openPages: List<Tab> get() = tabs.filter { it.url != null }

    /** An open page showing exactly this address, if any. */
    fun findOpen(url: String): Tab? {
        val k = OmniIndex.key(url)
        return tabs.firstOrNull { t -> t.url?.let { OmniIndex.key(it) == k } == true }
    }

    /**
     * Opens whatever was typed. An address that is already open switches to that page instead of
     * loading a duplicate; from the wall, anything else opens as a new page so no open page is replaced.
     */
    fun submit(input: String, newPageFromWall: Boolean = false) {
        val url = UrlInput.resolve(input, settings.searchEngine)
        if (url.isEmpty()) return
        findOpen(url)?.let { hit ->
            if (hit === current && !hit.landing) { reload(); return }
            select(hit); showPage(); return
        }
        val t = if (newPageFromWall && current?.url != null) newTab() else current ?: newTab()
        load(t, url)
        // With no scheme typed, https was our guess: offer plain http if the site has no https.
        if (UrlInput.schemeWasGuessed(input, url)) t.upgradedFrom = "http://" + url.removePrefix("https://")
    }

    /** A link, a search or shared text from another app. Always its own page. */
    fun openFromOutside(text: String) {
        val url = UrlInput.fromOutside(text, settings.searchEngine)
        if (url.isNotEmpty()) openOwnPage(url)
    }

    /** [url] on a page of its own, or the page that already shows it. */
    fun openOwnPage(url: String) {
        findOpen(url)?.let { select(it); showPage(); return }
        val blank = current?.takeIf { it.url == null }
        load(blank ?: newTab(), url)
    }

    /** The user asked for this address. */
    fun load(tab: Tab, asked: String) = open(tab, asked, byUser = true)

    /** The page itself wants to go there, so the address waits until the new page has arrived. */
    private fun follow(tab: Tab, url: String, isRedirect: Boolean = false) = open(tab, url, byUser = false, isRedirect)

    private fun open(tab: Tab, asked: String, byUser: Boolean, isRedirect: Boolean = false) {
        if (!NavPolicy.isWeb(asked) && asked != "about:blank") return
        val url = secure(tab, asked)
        tab.navigatingTo = url
        tab.address = if (byUser) tab.address.asking(url) else tab.address.leaving(isRedirect)
        // A page can't bring itself out from behind the wall.
        if (byUser) tab.landing = false
        tab.pendingUrl = null
        tab.problem = null
        tab.reading = false
        applySiteSettings(tab, Hosts.hostOf(url))
        val headers = if (settings.sendGpc) mapOf("Sec-GPC" to "1", "DNT" to "1") else emptyMap()
        tab.webView.loadUrl(url, headers)
    }

    /** https first: a public http address is tried over https, unless the user already chose otherwise. */
    private fun secure(tab: Tab, url: String): String {
        val host = Hosts.hostOf(url)
        val better = if (host in plainHttpOk) null else NavPolicy.upgrade(url)
        tab.upgradedFrom = if (better != null) url else null
        tab.httpAsked = better != null
        return better ?: url
    }

    /** The user read the warning and wants the page over plain http anyway. */
    fun continueWithoutHttps() {
        val t = current ?: return
        val p = t.problem ?: return
        if (!p.canContinue) return
        val http = "http://" + p.url.substringAfter("://")
        Hosts.hostOf(http)?.let(plainHttpOk::add)
        load(t, http)
    }

    fun back(): Boolean {
        val t = current ?: return false
        if (zappr.active) { stopZappr(); return true }
        if (t.landing) {
            if (t.url != null) { showPage(); return true }
            return false
        }
        if (t.reading) { setReading(false); return true }
        val wv = t.webViewOrNull
        if (t.problem != null) {
            // A refused page never replaced the one before it, so that one is still there.
            val refused = t.url
            t.problem = null
            if (t.url == null) { goHome(); return true }
            val under = wv?.url
            if (under != null && under != refused && NavPolicy.isWeb(under)) {
                applySiteSettings(t, t.arrivedSite)
                return true
            }
        }
        if (wv != null && wv.canGoBack()) {
            aim(t, wv, -1)
            wv.goBack()
            return true
        }
        goHome()
        return true
    }

    fun forward() {
        val t = current ?: return
        val wv = t.webViewOrNull?.takeIf { it.canGoForward() } ?: return
        t.problem = null
        t.reading = false
        aim(t, wv, 1)
        wv.goForward()
    }

    /** Going back or forward skips shouldOverrideUrlLoading, so the site's settings go on here. */
    private fun aim(t: Tab, wv: WebView, step: Int) {
        val list = wv.copyBackForwardList()
        val i = list.currentIndex + step
        if (i !in 0 until list.size) return
        val url = list.getItemAtIndex(i).url
        t.navigatingTo = url
        t.address = t.address.settled()
        t.upgradedFrom = null
        t.httpAsked = false
        applySiteSettings(t, Hosts.hostOf(url))
    }

    fun reload() {
        val t = current ?: return
        val p = t.problem
        t.reading = false
        when {
            p != null -> load(t, t.upgradedFrom ?: p.url)
            t.pendingUrl != null -> wake(t)
            else -> { t.navigatingTo = t.url; t.webViewOrNull?.reload() }
        }
    }

    /** Last time's pages come back as cards on the wall; each loads when it is opened. */
    fun restore(urls: List<String>) {
        urls.filter(NavPolicy::isWeb).forEach { u ->
            val t = Tab(nextId++, ::openWebView)
            t.address = PageAddress().asking(u)
            t.pendingUrl = u
            t.pageHost = Hosts.hostOf(u)
            t.title = history.titleOf(u)
            tabs += t
        }
        if (tabs.isEmpty()) newTab() else select(tabs.last())
    }

    fun openUrls(): List<String> = tabs.mapNotNull { it.url }

    /** The app left the screen: every page is paused, not only the one in front. */
    fun pause() {
        tabs.forEach { it.webViewOrNull?.onPause() }
        if (settings.rejectCookies) gate.sweep(uninvited())
    }

    /** Part of "Clear browsing data": the cache, each page's back list, and its picture on the wall. */
    fun forgetPages() {
        // The cache is shared by every WebView; with none open yet, one is made to reach it.
        val any = tabs.firstNotNullOfOrNull { it.webViewOrNull }
        if (any != null) any.clearCache(true) else createWebView().apply { clearCache(true); destroy() }
        tabs.forEach { t ->
            t.webViewOrNull?.clearHistory()
            t.thumb = null
            t.canGoBack = false
            t.canGoForward = false
        }
    }

    fun resume() = tabs.forEach { it.webViewOrNull?.onResume() }

    // ---- cookies ---------------------------------------------------------------------------

    fun cookiesAllowed(host: String?): Boolean = !settings.rejectCookies || rules.cookiesAllowed(host)

    /** Hosts of the open pages that may not keep cookies. */
    private fun uninvited(): List<String> = tabs.flatMap { listOfNotNull(it.pageHost, it.arrivedSite) }.filterNot(::cookiesAllowed)

    private fun followCookies(t: Tab) {
        if (t !== current) return
        // Nothing to refuse until a page is opened; asking earlier would start WebView for nothing.
        if (t.webViewOrNull == null) return
        gate.follow(cookiesAllowed(t.pageHost), uninvited())
    }

    fun setCookies(allow: Boolean) {
        val t = current ?: return
        val host = t.site ?: return
        if (allow) {
            rules.update(host) { it.copy(cookies = true) }
        } else {
            // The permission may sit on a parent domain: take it back wherever it is.
            Hosts.suffixes(host).filter { rules.of(it).cookies }.toList().forEach { h -> rules.update(h) { it.copy(cookies = false) } }
        }
        followCookies(t)
        if (!allow) gate.forget(host)
        t.webViewOrNull?.reload()
    }

    /** The settings switch. Turning refusal on also throws away what sites stored before. */
    fun setRejectCookies(on: Boolean) {
        settings.rejectCookies = on
        if (on) CookieManager.getInstance().removeAllCookies(null)
        current?.let(::followCookies)
    }

    fun setBlockThirdPartyCookies(on: Boolean) {
        settings.blockThirdPartyCookies = on
        tabs.forEach { t -> t.webViewOrNull?.let { CookieManager.getInstance().setAcceptThirdPartyCookies(it, !on) } }
    }

    // ---- per-site switches --------------------------------------------------------------

    fun ruleFor(tab: Tab?): SiteRule = rules.of(tab?.site)

    fun updateRule(change: (SiteRule) -> SiteRule) {
        val host = current?.site ?: return
        rules.update(host, change)
    }

    fun setDesktop(on: Boolean) {
        val t = current ?: return
        t.site?.let { h -> rules.update(h) { it.copy(desktop = on) } }
        applyDesktop(t, on)
        t.webView.reload()
    }

    fun setJsEnabled(on: Boolean) {
        updateRule { it.copy(jsOff = !on) }
        current?.let { applySiteSettings(it, it.site); it.webView.reload() }
    }

    fun setAdblockForSite(on: Boolean) {
        updateRule { it.copy(adblockOff = !on) }
        current?.let { it.adblockActive = on && settings.adblock; it.webView.reload() }
    }

    /** Nakd: strip the page of its CSS. [always] remembers it for the site. */
    fun setNakd(on: Boolean, always: Boolean) {
        val t = current ?: return
        t.nakdNow = on
        if (always || !on) updateRule { it.copy(nakd = on && always) }
        if (on) {
            if (!always) t.webView.evaluateJavascript(NAKD_ONCE, null)
        } else {
            t.webView.reload()
        }
    }

    fun setTextZoom(percent: Int) {
        updateRule { it.copy(textZoom = percent) }
        current?.webViewOrNull?.settings?.textZoom = percent
    }

    /** Read mode: only the article. The page stays loaded underneath, so leaving is instant. */
    fun setReading(on: Boolean) {
        val t = current ?: return
        val wv = t.webViewOrNull ?: return
        if (!on) {
            t.reading = false
            wv.evaluateJavascript("window.__brwsrReader&&__brwsrReader.close()", null)
            return
        }
        wv.evaluateJavascript(scripts.reader) { raw ->
            when (Scripts.decode(raw)) {
                "on" -> t.reading = true
                "none" -> say("No article found on this page")
                else -> say("Read mode needs JavaScript on for this site")
            }
        }
    }

    private fun say(text: String) = Toast.makeText(context, text, Toast.LENGTH_SHORT).show()

    // ---- Zappr -------------------------------------------------------------------------

    fun startZappr() {
        val t = current ?: return
        if (t.landing) return
        if (t.reading) setReading(false)
        zappr.reset()
        zappr.active = true
        t.webView.evaluateJavascript(scripts.zappr(t.token), null)
    }

    fun stopZappr() {
        zappr.active = false
        zappr.reset()
        current?.webView?.evaluateJavascript("window.__brwsrZappr&&__brwsrZappr.stop()", null)
    }

    fun zapprParent() = zapprCall("parent()")
    fun zapprChild() = zapprCall("child()")

    fun zap(similar: Boolean) {
        val t = current ?: return
        val host = t.arrivedSite ?: return
        t.webView.evaluateJavascript("window.__brwsrZappr&&__brwsrZappr.zap($similar)") { raw ->
            val sel = Scripts.decode(raw) ?: return@evaluateJavascript
            rules.update(host) { r -> if (sel in r.zaps) r else r.copy(zaps = r.zaps + sel) }
            zappr.desc = null
        }
    }

    /** Hand the selection to the CSS editor. */
    fun zapprSelector(similar: Boolean, result: (String?) -> Unit) {
        current?.webView?.evaluateJavascript("window.__brwsrZappr&&__brwsrZappr.selector($similar)") { result(Scripts.decode(it)) }
    }

    fun zapprSearch(query: String, up: Int) {
        zappr.searchUp = up
        current?.webView?.evaluateJavascript("window.__brwsrZappr&&__brwsrZappr.search(${JSONObject.quote(query)},$up)") { raw ->
            val o = Scripts.decode(raw)?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return@evaluateJavascript
            zappr.searchCount = o.optInt("count")
            zappr.searchMode = o.optString("mode")
        }
    }

    fun zapSearch() {
        val t = current ?: return
        val host = t.arrivedSite ?: return
        t.webView.evaluateJavascript("window.__brwsrZappr&&__brwsrZappr.zapSearch()") { raw ->
            val o = Scripts.decode(raw)?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return@evaluateJavascript
            rules.update(host) { r ->
                when (o.optString("type")) {
                    "css" -> o.optString("selector").let { s -> if (s.isBlank() || s in r.zaps) r else r.copy(zaps = r.zaps + s) }
                    "text" -> r.copy(textZaps = r.textZaps + TextZap(o.optString("text"), o.optInt("up")))
                    else -> r
                }
            }
            zappr.searchCount = -1
        }
    }

    private fun zapprCall(fn: String) {
        current?.webView?.evaluateJavascript("window.__brwsrZappr&&__brwsrZappr.$fn", null)
    }

    private fun onZapprMessage(json: String) {
        val o = runCatching { JSONObject(json) }.getOrNull() ?: return
        main.post {
            when (o.optString("type")) {
                "select" -> { zappr.desc = o.optString("desc"); zappr.similarCount = o.optInt("similarCount"); zappr.searchCount = -1 }
                "none" -> zappr.desc = null
            }
        }
    }

    // ---- scripts -------------------------------------------------------------------------

    private fun refreshScripts() {
        for (t in tabs) t.webViewOrNull?.let { installPageScripts(t, it, live = true) }
        tabs.forEach { it.adblockActive = settings.adblock && !rules.of(it.pageHost).adblockOff }
    }

    private fun installPageScripts(t: Tab, wv: WebView, live: Boolean) {
        val src = scripts.page(t.token, settings, filters.engine)
        if (docStart) {
            t.pageScripts.forEach { it.remove() }
            t.pageScripts.clear()
            runCatching { WebViewCompat.addDocumentStartJavaScript(wv, src, setOf("*")) }.getOrNull()?.let(t.pageScripts::add)
            // Each site's rule goes only to that site, so no page can read off the others.
            rules.changingPages().forEach { (host, rule) ->
                val origins = SiteOrigins.of(host)
                if (origins.isNotEmpty()) {
                    runCatching { WebViewCompat.addDocumentStartJavaScript(wv, scripts.siteRule(rule), origins) }
                        .getOrNull()?.let(t.pageScripts::add)
                }
            }
        }
        // Re-running the scripts on the live page applies the new rules without a reload.
        if (live && t.url != null && t.pendingUrl == null) {
            wv.evaluateJavascript(src, null)
            pushRule(t, wv)
        }
    }

    /** The rule for the page that is showing, for WebViews or ports the registered scripts can't cover. */
    private fun pushRule(t: Tab, wv: WebView) {
        wv.evaluateJavascript(scripts.siteRule(rules.forPage(t.arrivedSite)), null)
    }

    private fun applyDesktop(t: Tab, on: Boolean) {
        t.desktop = on
        val s = t.webView.settings
        s.userAgentString = if (on) desktopUa else mobileUa
        s.useWideViewPort = true
        s.loadWithOverviewMode = on
        if (docStart) {
            t.desktopScript?.remove()
            t.desktopScript = if (on) runCatching {
                WebViewCompat.addDocumentStartJavaScript(t.webView, scripts.desktop, setOf("*"))
            }.getOrNull() else null
        }
    }

    private fun applySiteSettings(t: Tab, host: String?) {
        val r = rules.of(host)
        val s = t.webView.settings
        s.javaScriptEnabled = !r.jsOff
        s.textZoom = r.textZoom
        if (r.desktop != t.desktop) applyDesktop(t, r.desktop)
        t.adblockActive = settings.adblock && !r.adblockOff
        t.pageHost = host
        followCookies(t)
    }

    /** Cosmetic CSS that depends on the page: the list's site-specific rules. */
    private fun pushSiteCss(t: Tab) {
        val host = t.arrivedSite ?: return
        if (t.siteCssPushedFor == t.url) return
        t.siteCssPushedFor = t.url
        if (!t.adblockActive || !settings.cosmetic) return
        val sels = filters.engine.siteSelectorsFor(host)
        if (sels.isEmpty()) return
        t.webView.evaluateJavascript("window.__brwsr&&__brwsr.addCss(${JSONObject.quote(Scripts.hideCss(sels))})", null)
    }

    /** The page reported class/id keys; answer with the generic rules that could match. */
    private fun onSurvey(t: Tab, keys: List<String>) {
        if (!t.adblockActive || !settings.cosmetic) return
        val engine = filters.engine
        val host = t.pageHost ?: return
        val except = engine.genericSelectorsExcept(host)
        val sels = engine.genericFor(keys).filterNot { it in except }
        if (sels.isEmpty()) return
        val js = "window.__brwsr&&__brwsr.addCss(${JSONObject.quote(Scripts.hideCss(sels))})"
        main.post { if (tabs.contains(t)) t.webView.evaluateJavascript(js, null) }
    }

    // ---- WebView ------------------------------------------------------------------------

    private fun openWebView(t: Tab): WebView = createWebView().also { configure(t, it) }

    private fun createWebView(): WebView = WebView(context).apply {
        layoutParams = ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
        setBackgroundColor(android.graphics.Color.BLACK)
        isFocusable = true
        isFocusableInTouchMode = true
        with(settings) {
            javaScriptEnabled = true
            domStorageEnabled = true
            mediaPlaybackRequiresUserGesture = true
            setSupportMultipleWindows(true)
            javaScriptCanOpenWindowsAutomatically = false
            builtInZoomControls = true
            displayZoomControls = false
            setSupportZoom(true)
            useWideViewPort = true
            loadWithOverviewMode = false
            allowFileAccess = false
            allowContentAccess = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            safeBrowsingEnabled = true
            userAgentString = mobileUa
        }
    }

    private fun configure(t: Tab, wv: WebView) {
        guardWorkers()
        CookieManager.getInstance().setAcceptThirdPartyCookies(wv, !settings.blockThirdPartyCookies)
        wv.addJavascriptInterface(JsBridge(t.token, { keys -> onSurvey(t, keys) }, ::onZapprMessage), "BrwsrBridge")
        wv.webViewClient = Client(t)
        wv.webChromeClient = Chrome(t)
        wv.setDownloadListener { url, ua, disposition, mime, length -> askDownload(t, url, ua, disposition, mime, length) }
        installPageScripts(t, wv, live = false)
    }

    /** Service workers fetch outside any page's client, so the same blocking goes on them here. */
    private fun guardWorkers() {
        if (workersGuarded) return
        workersGuarded = true
        runCatching {
            val c = ServiceWorkerController.getInstance()
            c.serviceWorkerWebSettings.allowFileAccess = false
            c.serviceWorkerWebSettings.allowContentAccess = false
            c.setServiceWorkerClient(object : ServiceWorkerClient() {
                override fun shouldInterceptRequest(request: WebResourceRequest): WebResourceResponse? {
                    if (!settings.adblock) return null
                    val from = request.requestHeaders.entries.firstOrNull { it.key.equals("Referer", true) || it.key.equals("Origin", true) }
                    val host = from?.value?.let(Hosts::hostOf)
                    if (rules.of(host).adblockOff || !filters.engine.shouldBlock(request.url.toString(), host, kindOf(request))) return null
                    filters.countBlocked()
                    return nothing()
                }
            })
        }
    }

    private fun kindOf(request: WebResourceRequest): Int =
        RequestKind.of(request.requestHeaders.entries.firstOrNull { it.key.equals("Accept", true) }?.value, request.url.toString())

    private fun nothing() = WebResourceResponse("text/plain", "utf-8", ByteArrayInputStream(ByteArray(0)))

    /** On screen now: in front, and not behind the wall. */
    private fun visible(t: Tab) = t === current && !t.landing

    private inner class Client(private val t: Tab) : WebViewClient() {
        override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? {
            if (request.isForMainFrame || !t.adblockActive) return null
            val url = request.url.toString()
            if (!url.startsWith("http")) return null
            if (!filters.engine.shouldBlock(url, t.pageHost, kindOf(request))) return null
            filters.countBlocked()
            main.post { t.blocked++ }
            return nothing()
        }

        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
            val url = request.url.toString()
            // Frames load blank, blob and data documents of their own; those stay inside the page.
            if (url == "about:blank") return false
            if (!request.isForMainFrame && NavPolicy.schemeOf(url) in setOf("about", "blob", "data")) return false
            when (NavPolicy.classify(url, request.hasGesture())) {
                LinkKind.Blocked -> return true
                LinkKind.External -> return openExternal(t, url)
                LinkKind.Web -> Unit
            }
            if (!request.isForMainFrame) return false
            val host = Hosts.hostOf(url)
            // Jumps into ad networks: ones nobody tapped for, and pop-ups that turn out to be one.
            if (t.adblockActive && host != null && filters.engine.isBlockedDomain(host)) {
                if (t.popup && t.url == null) { main.post { close(t) }; return true }
                if (!request.hasGesture() && !request.isRedirect) return true
            }
            val better = if (host in plainHttpOk) null else NavPolicy.upgrade(url)
            if (better != null) {
                // The https page answered by sending us back to http: there is no https to be had.
                if (request.isRedirect && t.upgradedFrom != null && t.upgradedFrom!!.trimEnd('/') == url.trimEnd('/')) {
                    fail(t, PageProblem(PageProblem.Kind.NoHttps, url, host.orEmpty(), canContinue = true))
                    return true
                }
                follow(t, url, request.isRedirect)
                return true
            }
            val r = rules.of(host)
            if (view.settings.javaScriptEnabled == r.jsOff || r.desktop != t.desktop) {
                follow(t, url, request.isRedirect)
                return true
            }
            t.navigatingTo = url
            t.address = t.address.leaving(request.isRedirect)
            t.problem = null
            if (!request.isRedirect) { t.upgradedFrom = null; t.httpAsked = false }
            if (visible(t)) gate.follow(cookiesAllowed(host), uninvited())
            return false
        }

        // For a page's own jump this comes before anything has arrived, so it never sets the address.
        override fun onPageStarted(view: WebView, url: String, favicon: Bitmap?) {
            if (t.problem?.url != url) t.problem = null
            t.reading = false
            // Pages that set no background expect white, as in every other browser.
            view.setBackgroundColor(android.graphics.Color.WHITE)
            t.blocked = 0
            t.nakdNow = false
            t.siteCssPushedFor = null
            t.minScale = Float.MAX_VALUE
            val host = Hosts.hostOf(url)
            if (host != t.pageHost || view.settings.textZoom != rules.of(host).textZoom) applySiteSettings(t, host)
        }

        override fun onPageCommitVisible(view: WebView, url: String) {
            if (!docStart) view.evaluateJavascript(scripts.page(t.token, settings, filters.engine), null)
            // Ports, and names that can't be written as a rule, miss the scripts registered per site.
            if (!docStart || Uri.parse(url).port != -1 || Hosts.hostOf(url)?.let(SiteOrigins::of).isNullOrEmpty()) pushRule(t, view)
            pushSiteCss(t)
        }

        override fun onPageFinished(view: WebView, url: String) {
            val here = t.address.arrived
            // Also said of a load that was stopped: the page that was there still is.
            if (here != null && !PageAddress.same(url, here) && PageAddress.same(url, t.navigatingTo)) settleSoon(t, onceIdle = true)
            t.canGoBack = view.canGoBack()
            t.canGoForward = view.canGoForward()
            pushSiteCss(t)
            if (here != null && t.lastRecorded != here && here.startsWith("http") && t.problem == null && t.address.asked == null) {
                t.lastRecorded = here
                topSites.recordVisit(here, view.title)
                history.record(here, view.title)
            }
            main.postDelayed({ if (current === t && !t.landing && t.progress >= 100) captureThumb(t, keep = true) }, 1500)
        }

        /** WebView calls this when a page has arrived, and when one changes its own address in place. */
        override fun doUpdateVisitedHistory(view: WebView, url: String, isReload: Boolean) {
            val before = t.arrivedSite
            t.address = t.address.arriving(url)
            val now = t.arrivedSite
            if (now != before && now != t.pageHost) applySiteSettings(t, now)
            t.canGoBack = view.canGoBack()
            t.canGoForward = view.canGoForward()
        }

        override fun onScaleChanged(view: WebView, oldScale: Float, newScale: Float) {
            if (newScale > 0f) t.minScale = minOf(t.minScale, newScale)
        }

        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
            // A dead renderer must not take the app down. It usually takes every page with it, so
            // only the page in front comes back at once; the rest load when they are next opened.
            val url = t.url
            t.releaseWebView()?.let(::discard)
            t.desktop = false
            t.reading = false
            t.pendingUrl = url
            t.address = if (url == null) PageAddress() else PageAddress().asking(url)
            if (zappr.active) { zappr.active = false; zappr.reset() }
            val now = SystemClock.elapsedRealtime()
            val again = now - t.lastCrash < 10_000
            t.lastCrash = now
            when {
                again && url != null -> fail(t, PageProblem(PageProblem.Kind.Failed, url, "This page keeps crashing."))
                visible(t) -> wake(t)
            }
            return true
        }

        override fun onReceivedSslError(view: WebView, handler: SslErrorHandler, error: SslError) {
            // Never continue past a bad certificate, and never offer to.
            handler.cancel()
            // Pictures and frames with a bad certificate are dropped; only the page itself is reported.
            if (error.url.trimEnd('/') != t.navigatingTo?.trimEnd('/')) return
            // Someone who asked for the http address may still have it: that was never private.
            fail(t, PageProblem(PageProblem.Kind.Certificate, error.url, certificateReason(error), canContinue = t.httpAsked))
        }

        override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
            if (!request.isForMainFrame) return
            val url = request.url.toString()
            if (t.problem?.kind == PageProblem.Kind.Certificate) return
            val noTls = error.errorCode in listOf(ERROR_CONNECT, ERROR_FAILED_SSL_HANDSHAKE, ERROR_TIMEOUT, ERROR_IO)
            fail(
                t,
                if (noTls && t.upgradedFrom != null && url.startsWith("https://")) {
                    PageProblem(PageProblem.Kind.NoHttps, url, Hosts.hostOf(url).orEmpty(), canContinue = true)
                } else {
                    PageProblem(PageProblem.Kind.Failed, url, failure(error.errorCode))
                },
            )
        }
    }

    private fun fail(t: Tab, p: PageProblem) {
        t.problem = p
        // Once the notice goes, only a page that is really there may give the address.
        if (t.pendingUrl == null) t.address = t.address.settled()
        t.progress = 100
    }

    private fun certificateReason(e: SslError): String = when (e.primaryError) {
        SslError.SSL_EXPIRED -> "Its certificate has expired."
        SslError.SSL_NOTYETVALID -> "Its certificate isn't valid yet. Check that your phone's date is right."
        SslError.SSL_IDMISMATCH -> "Its certificate belongs to a different site."
        SslError.SSL_UNTRUSTED -> "Its certificate wasn't issued by anyone your phone trusts."
        else -> "Its certificate isn't valid."
    }

    private fun failure(code: Int): String = when (code) {
        WebViewClient.ERROR_HOST_LOOKUP -> "No site was found at this address, or you're offline."
        WebViewClient.ERROR_CONNECT -> "The site refused the connection, or you're offline."
        WebViewClient.ERROR_TIMEOUT -> "The site took too long to answer."
        WebViewClient.ERROR_REDIRECT_LOOP -> "The site keeps sending the page in circles. It may need cookies: allow them from the menu and reload."
        WebViewClient.ERROR_UNSAFE_RESOURCE -> "This page was reported as dangerous."
        else -> "The page couldn't be opened."
    }

    private inner class Chrome(private val t: Tab) : WebChromeClient() {
        override fun onProgressChanged(view: WebView, newProgress: Int) { t.progress = newProgress }

        override fun onReceivedTitle(view: WebView, title: String?) {
            t.title = title.orEmpty()
            t.address.arrived?.let { topSites.updateTitle(it, title); history.updateTitle(it, title) }
        }

        override fun onReceivedIcon(view: WebView, icon: Bitmap) {
            val site = t.arrivedSite ?: return
            t.keepIcon(site, icon.asImageBitmap())
            topSites.saveIcon(site, icon)
        }

        override fun onCreateWindow(view: WebView, isDialog: Boolean, isUserGesture: Boolean, resultMsg: Message): Boolean {
            if (settings.blockPopups && !isUserGesture) return false
            if (!visible(t)) return false
            val tab = newTab()
            tab.landing = false
            tab.popup = true
            tab.opener = t
            (resultMsg.obj as WebView.WebViewTransport).webView = tab.webView
            resultMsg.sendToTarget()
            return true
        }

        // A page may close itself only if a page opened it.
        override fun onCloseWindow(window: WebView) { if (t.popup) main.post { close(t) } }

        // Only the page you are looking at may put a dialog in front of you.
        override fun onJsAlert(view: WebView, url: String, message: String, result: JsResult) = quiet(result)
        override fun onJsConfirm(view: WebView, url: String, message: String, result: JsResult) = quiet(result)
        override fun onJsPrompt(view: WebView, url: String, message: String, defaultValue: String?, result: JsPromptResult) = quiet(result)
        // Leaving is leaving: no "are you sure" from a page you have already moved on from.
        override fun onJsBeforeUnload(view: WebView, url: String, message: String, result: JsResult): Boolean {
            if (visible(t)) return false
            result.confirm()
            return true
        }

        private fun quiet(result: JsResult): Boolean {
            if (visible(t)) return false
            result.cancel()
            return true
        }

        override fun onShowFileChooser(view: WebView, callback: ValueCallback<Array<Uri>>, params: FileChooserParams): Boolean {
            val h = host ?: return false
            return runCatching { h.chooseFiles(params.createIntent(), callback) }.getOrDefault(false)
        }

        override fun onShowCustomView(view: View, callback: CustomViewCallback) {
            host?.enterVideoFullscreen(view) { callback.onCustomViewHidden() } ?: callback.onCustomViewHidden()
        }

        override fun onHideCustomView() { host?.exitVideoFullscreen() }

        // Privacy by default: sites don't get location, camera or microphone.
        override fun onPermissionRequest(request: PermissionRequest) = request.deny()
        override fun onGeolocationPermissionsShowPrompt(origin: String, callback: GeolocationPermissions.Callback) =
            callback.invoke(origin, false, false)
    }

    private fun openExternal(t: Tab, url: String): Boolean {
        if (!visible(t)) return true
        val intent = runCatching {
            if (url.startsWith("intent:", ignoreCase = true)) Intent.parseUri(url, Intent.URI_INTENT_SCHEME)
            else Intent(Intent.ACTION_VIEW, Uri.parse(url))
        }.getOrNull() ?: return true
        val fallback = NavPolicy.safeFallback(intent.getStringExtra("browser_fallback_url"))
        // The page wrote this intent. It may name an app and an address, nothing more: no exact
        // component, no extras, no access grants, and no address that points into this phone.
        val target = intent.data?.toString()
        if (target != null && NavPolicy.classify(target, hasGesture = true) == LinkKind.Blocked) return true
        val clean = Intent(Intent.ACTION_VIEW, intent.data)
            .addCategory(Intent.CATEGORY_BROWSABLE)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        intent.`package`?.takeIf { it != context.packageName }?.let(clean::setPackage)
        // An https address with no app named is just a page.
        if (target != null && clean.`package` == null && NavPolicy.isWeb(target)) { follow(t, target); return true }
        val launched = target != null && host?.launchExternal(clean) == true
        if (!launched) {
            if (fallback != null) follow(t, fallback) else say("No app on this phone opens that link")
        }
        return true
    }

    // ---- downloads -----------------------------------------------------------------------

    private fun askDownload(t: Tab, url: String, ua: String, disposition: String?, mime: String?, length: Long) {
        // A pop-up that only carried a file leaves an empty page behind.
        val owner = if (t.popup && t.url == null) { main.post { close(t) }; true } else visible(t)
        // The address turned out to be a file: the page that was there still is.
        settleSoon(t)
        if (!owner || download != null) return
        if (!NavPolicy.isWeb(url)) { say("brwsr can't save this kind of file"); return }
        download = DownloadAsk(
            url = url,
            name = DownloadName.clean(URLUtil.guessFileName(url, disposition, mime)),
            size = DownloadName.size(length),
            from = Hosts.hostOf(url).orEmpty(),
            userAgent = ua,
            mime = mime,
            cookie = gate.forDownload(url),
        )
    }

    /** Back to the page that is there, unless by then the page has set off again. */
    private fun settleSoon(t: Tab, onceIdle: Boolean = false) {
        val going = t.navigatingTo
        main.postDelayed({
            val busy = onceIdle && (t.webViewOrNull?.progress ?: 100) < 100
            if (t.navigatingTo == going && !busy) settle(t)
        }, 400)
    }

    private fun settle(t: Tab) {
        val wv = t.webViewOrNull ?: return
        if (t.problem != null) return
        t.progress = wv.progress
        t.address = t.address.settled()
        val here = t.arrivedSite
        if (t.url == null) t.landing = true else if (here != t.pageHost) applySiteSettings(t, here)
    }

    fun dismissDownload() { download = null }

    fun saveDownload() {
        val d = download ?: return
        download = null
        host?.withDownloadAccess {
            runCatching {
                val req = DownloadManager.Request(Uri.parse(d.url))
                    .setMimeType(d.mime)
                    .setTitle(d.name)
                    .addRequestHeader("User-Agent", d.userAgent)
                    .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
                    .setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, d.name)
                d.cookie?.let { req.addRequestHeader("Cookie", it) }
                (context.getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager).enqueue(req)
            }.onSuccess { say("Saving to Downloads") }.onFailure { say("Couldn't save ${d.name}") }
        }
    }

    /**
     * The page's card on the wall: the top of what it is showing. [keep] also saves it as the
     * site's picture, which outlives the page.
     */
    fun captureThumb(t: Tab, whileLanding: Boolean = false, keep: Boolean = false) {
        val wv = t.webViewOrNull ?: return
        if ((t.landing && !whileLanding) || t.url == null || t.problem != null) return
        if (wv.width <= 0 || wv.height <= 0 || !wv.isAttachedToWindow) return
        runCatching {
            val scale = 360f / wv.width
            val h = minOf(wv.height.toFloat(), wv.width / CARD_ASPECT)
            val bmp = Bitmap.createBitmap(360, (h * scale).toInt().coerceAtLeast(1), Bitmap.Config.ARGB_8888)
            val c = Canvas(bmp)
            c.scale(scale, scale)
            c.translate(-wv.scrollX.toFloat(), -wv.scrollY.toFloat())
            wv.draw(c)
            // A page that hasn't drawn yet comes out one flat colour: keep the picture we have.
            if (t.thumb != null && isFlat(bmp)) return
            t.thumb = bmp.asImageBitmap()
            // The saved picture is per site, not per page: a site's home page always updates it,
            // any other page only fills it in while it has none. And only the top of the page,
            // never wherever the user scrolled to.
            val host = t.arrivedSite
            if (keep && wv.scrollY < 40 && host != null && (isHomePage(t.address.arrived) || !topSites.hasThumb(host))) {
                topSites.saveThumb(host, bmp)
            }
        }
    }

    private fun isFlat(b: Bitmap): Boolean {
        val first = b.getPixel(0, 0)
        for (y in 0 until 12) for (x in 0 until 12) {
            if (b.getPixel(x * (b.width - 1) / 11, y * (b.height - 1) / 11) != first) return false
        }
        return true
    }

    /** True when a pinch-in on this page should open the tab overview rather than zoom it. */
    fun canPinchToTabs(): Boolean {
        val t = current ?: return false
        if (t.landing || t.url == null) return false
        @Suppress("DEPRECATION")
        val scale = (t.webViewOrNull ?: return false).scale
        // Already at (or never moved from) the page's smallest zoom: nothing left to zoom out.
        return t.minScale == Float.MAX_VALUE || scale <= t.minScale * 1.04f
    }

    private fun isHomePage(url: String?): Boolean {
        val u = url?.let(Uri::parse) ?: return false
        return u.query == null && (u.path.isNullOrEmpty() || u.path == "/")
    }

    fun destroy() {
        tabs.forEach { t -> t.releaseWebView()?.let(::discard) }
        tabs.clear()
    }

    companion object {
        /** Wall cards are 4:5 (width:height). */
        const val CARD_ASPECT = 0.8f

        private const val NAKD_ONCE = """(function(){
  document.querySelectorAll('link[rel~="stylesheet" i],style:not([data-brwsr])').forEach(function(e){e.remove()});
  document.querySelectorAll('[style]').forEach(function(e){if(!e.hasAttribute('data-brwsr-zapped')&&!e.closest('[data-brwsr-ui]'))e.removeAttribute('style')});
  try{document.adoptedStyleSheets=[]}catch(_){}
  var b=document.createElement('style');b.setAttribute('data-brwsr','3');
  b.textContent='img,video,iframe,svg,canvas,table{max-width:100%!important;height:auto}pre{white-space:pre-wrap}';
  (document.head||document.documentElement).appendChild(b);
})()"""
    }
}
