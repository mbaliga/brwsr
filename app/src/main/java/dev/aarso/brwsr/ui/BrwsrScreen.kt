package dev.aarso.brwsr.ui

import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import dev.aarso.brwsr.core.OmniEntry
import dev.aarso.brwsr.core.OmniIndex
import dev.aarso.brwsr.core.OmniKind
import dev.aarso.brwsr.core.OrbAction
import dev.aarso.brwsr.core.OrbActions
import dev.aarso.brwsr.core.UrlInput
import dev.aarso.brwsr.core.WallDensity
import dev.aarso.brwsr.core.WallStyle
import dev.aarso.brwsr.core.WebSuggest
import kotlinx.coroutines.delay
import dev.aarso.brwsr.web.Browser
import dev.aarso.brwsr.web.MouseInjector
import dev.aarso.brwsr.web.SuggestClient
import dev.aarso.brwsr.widget.WidgetAsk

/** How long a background page stays on the stage: enough for it to draw once. */
private const val STAGE_MILLIS = 350L

private sealed interface Overlay {
    data object None : Overlay
    data object Settings : Overlay
    data class Customize(val prefill: String?) : Overlay
}

/** Callbacks into the Activity for things Compose can't do itself. */
class ScreenActions(
    val share: (String, String) -> Unit,
    val exit: () -> Unit,
    val clearBrowsingData: () -> Unit,
)

@Composable
fun BrwsrScreen(browser: Browser, actions: ScreenActions, asked: WidgetAsk? = null, onAsked: () -> Unit = {}) {
    val settings = browser.settings
    val haptic = LocalHapticFeedback.current
    val tab = browser.current
    var expanded by remember { mutableStateOf(false) }
    var menuOpen by remember { mutableStateOf(false) }
    var overlay by remember { mutableStateOf<Overlay>(Overlay.None) }
    var settingsPart by remember { mutableStateOf<SettingsPart?>(null) }
    var puckHidden by remember { mutableStateOf(false) }
    val mouse = remember { MouseInjector { browser.current?.webViewOrNull } }

    fun collapse() { expanded = false; menuOpen = false }

    // A widget was pressed: put away what is up, then show what its button names.
    LaunchedEffect(asked) {
        if (asked == null) return@LaunchedEffect
        collapse()
        overlay = Overlay.None
        withFrameNanos { }
        when (asked) {
            WidgetAsk.Search -> expanded = true
            WidgetAsk.Blocking, WidgetAsk.Data -> {
                settingsPart = if (asked == WidgetAsk.Data) SettingsPart.Data else SettingsPart.Blocking
                overlay = Overlay.Settings
            }
            else -> Unit
        }
        onAsked()
    }

    BackHandler {
        when {
            overlay != Overlay.None -> overlay = Overlay.None
            expanded -> collapse()
            !browser.back() -> actions.exit()
        }
    }

    // The page keeps clear of the bars and the camera cut-out, and of the keyboard when it is the
    // page being typed into (the address bar floats over the page and moves by itself).
    val bars = if (settings.immersive) WindowInsets(0, 0, 0, 0) else WindowInsets.systemBars.union(WindowInsets.displayCutout)
    val webArea = Modifier.fillMaxSize().windowInsetsPadding(
        if (expanded || browser.zappr.active || overlay != Overlay.None) bars else bars.union(WindowInsets.ime),
    )
    val context = LocalContext.current
    // Where the wall's other pages take turns being drawn, so every card is live and not only the last.
    val stage = remember { FrameLayout(context) }

    Box(Modifier.fillMaxSize().background(Color.Black)) {
        AndroidView(factory = { stage }, modifier = webArea)
        // The page.
        AndroidView(
            factory = { ctx -> PinchFrame(ctx) },
            update = { container ->
                container.canPinch = browser::canPinchToTabs
                container.onPinchIn = {
                    collapse()
                    browser.goHome()
                }
                val wv = browser.current?.webViewOrNull
                if (wv == null) container.removeAllViews()
                if (wv != null && wv.parent !== container) {
                    (wv.parent as? ViewGroup)?.removeView(wv)
                    container.removeAllViews()
                    container.addView(wv, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
                }
            },
            modifier = webArea,
        )

        val onPage = tab != null && !tab.landing && (tab.url != null || tab.opening)
        val problem = if (onPage) tab?.problem else null
        if (problem != null) {
            ProblemPage(problem, onRetry = browser::reload, onContinue = browser::continueWithoutHttps)
        }

        // Desktop mode: the trackball puck.
        if (onPage && tab!!.desktop && problem == null && !tab.reading && !puckHidden && !browser.zappr.active && !expanded && overlay == Overlay.None) {
            Box(webArea) { PuckLayer(settings, mouse, onHide = { puckHidden = true }) }
        }
        LaunchedEffect(tab?.desktop) { if (tab?.desktop == true) puckHidden = false }

        // Landing: a wall of the open pages. Pinch to change how many fit, like a photo library.
        if (!onPage) {
            val open = browser.openPages
            if (open.isNotEmpty()) {
                // Pages brought back from last time borrow their site's saved picture until opened.
                val hosts = open.mapNotNull { it.site }
                LaunchedEffect(hosts) { browser.topSites.ensureImages(hosts) }
                // Keep the cards live: the page in front, then the others one at a time on the
                // stage behind it. The denser the wall, the lazier the refresh.
                LaunchedEffect(settings.wallCols) {
                    var turn = 0
                    try {
                        while (true) {
                            delay(WallDensity.refreshMillis(settings.wallCols))
                            browser.current?.let { browser.captureThumb(it, whileLanding = true) }
                            val others = browser.openPages.filter { it !== browser.current && it.webViewOrNull != null }
                            if (others.isEmpty()) continue
                            val t = others[turn++ % others.size]
                            val wv = t.webViewOrNull ?: continue
                            if (wv.parent != null) continue
                            stage.addView(wv, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
                            delay(STAGE_MILLIS)
                            browser.captureThumb(t, whileLanding = true)
                            if (wv.parent === stage) stage.removeView(wv)
                        }
                    } finally {
                        stage.removeAllViews()
                    }
                }
                WallView(
                    items = open.map { t ->
                        WallItem(
                            t.id.toString(), t.title.ifBlank { t.site ?: "New tab" }, t.url?.let(UrlInput::pretty).orEmpty(),
                            t.thumb ?: t.site?.let { browser.topSites.thumbs[it] },
                            t.favicon ?: t.site?.let { browser.topSites.icons[it] },
                            highlighted = t === tab,
                        )
                    },
                    style = settings.wallStyle,
                    onOpen = { item ->
                        open.firstOrNull { it.id.toString() == item.key }?.let { browser.select(it); browser.showPage() }
                    },
                    actions = { emptyList() },
                    onClose = { item -> open.firstOrNull { it.id.toString() == item.key }?.let(browser::close) },
                    cols = settings.wallCols,
                    onCols = { settings.wallCols = it; haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove) },
                )
            } else {
                val sites = browser.topSites.ranked()
                LaunchedEffect(sites.map { it.host }) { browser.topSites.ensureImages(sites.map { it.host }) }
                WallView(
                    items = sites.map {
                        WallItem(it.host, it.title, UrlInput.pretty(it.url), browser.topSites.thumbs[it.host], browser.topSites.icons[it.host], it.pinned, highlighted = it.pinned)
                    },
                    style = settings.wallStyle,
                    onOpen = { item -> sites.firstOrNull { it.host == item.key }?.let { s -> browser.submit(s.url) } },
                    actions = { item ->
                        val s = sites.first { it.host == item.key }
                        listOf(
                            CardAction(if (s.pinned) "Unpin" else "Pin") { browser.topSites.pin(s.host, !s.pinned) },
                            CardAction("Remove") { browser.topSites.hide(s.host) },
                        )
                    },
                    // The flat landing is the same flush wall as the open pages; the others are shows.
                    cols = settings.wallCols.takeIf { settings.wallStyle == WallStyle.Flat },
                    onCols = { settings.wallCols = it; haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove) },
                )
            }
        }
        // Zappr.
        if (browser.zappr.active) {
            ZapprBar(
                state = browser.zappr,
                atTop = !settings.orbCorner.isBottom,
                onParent = browser::zapprParent,
                onChild = browser::zapprChild,
                onZap = browser::zap,
                onStyle = { similar ->
                    browser.zapprSelector(similar) { sel ->
                        browser.stopZappr()
                        overlay = Overlay.Customize(sel)
                    }
                },
                onSearch = browser::zapprSearch,
                onZapSearch = browser::zapSearch,
                onDone = browser::stopZappr,
            )
        }

        // The orb.
        val insets = rememberOrbInsets(settings.orbInsetDp)
        if (!expanded && !browser.zappr.active && overlay == Overlay.None && browser.download == null) {
            val host = tab?.site
            Orb(
                corner = settings.orbCorner,
                insets = insets,
                icon = if (onPage) tab?.favicon ?: host?.let { browser.topSites.icons[it] } else null,
                letter = if (onPage) host?.take(1)?.uppercase().orEmpty() else "",
                progress = if (onPage) tab?.progress ?: 100 else 100,
                insecure = onPage && tab?.url?.startsWith("http://") == true,
                pullEnabled = { d -> OrbActions.enabled(d, onPage, canGoForward = tab?.canGoForward == true) },
                glyphFor = { d ->
                    when (OrbActions.of(d, canGoBack = tab?.canGoBack == true || tab?.reading == true)) {
                        OrbAction.Back -> OrbGlyph.Back
                        OrbAction.Wall -> OrbGlyph.Wall
                        OrbAction.Forward -> OrbGlyph.Forward
                        OrbAction.Reload -> OrbGlyph.Reload
                        OrbAction.Share -> OrbGlyph.Share
                    }
                },
                onCornerChange = { settings.orbCorner = it },
                onTap = { expanded = true },
                onPull = { d ->
                    when (OrbActions.of(d, canGoBack = tab?.canGoBack == true)) {
                        // With nothing behind the page, back() itself goes to the wall.
                        OrbAction.Back, OrbAction.Wall -> { browser.back() }
                        OrbAction.Forward -> browser.forward()
                        OrbAction.Reload -> browser.reload()
                        OrbAction.Share -> tab?.url?.let { actions.share(it, tab.title) }
                    }
                },
            )
        }

        browser.download?.let { ask ->
            BackHandler { browser.dismissDownload() }
            DownloadBar(ask, atTop = !settings.orbCorner.isBottom, onSave = browser::saveDownload, onCancel = browser::dismissDownload)
        }

        // The pill.
        if (expanded) {
            val rule = browser.ruleFor(tab)
            var typed by remember { mutableStateOf("") }
            var fromWeb by remember { mutableStateOf<List<String>>(emptyList()) }
            LaunchedEffect(typed) {
                if (!settings.webSuggestions || !WebSuggest.shouldAsk(typed)) { fromWeb = emptyList(); return@LaunchedEffect }
                delay(180) // a pause in typing, not every letter
                fromWeb = SuggestClient.ask(typed, settings.searchEngine)
            }
            Pill(
                corner = settings.orbCorner,
                insets = insets,
                initialText = if (onPage) tab?.url.orEmpty() else "",
                insecure = onPage && tab?.url?.startsWith("http://") == true,
                onTyped = { typed = it },
                suggestions = { q ->
                    if (q.isBlank() || (onPage && q == tab?.url)) emptyList()
                    else {
                        val open = browser.tabs.filter { it !== tab || !onPage }.mapNotNull { t ->
                            t.url?.let { OmniEntry(it, t.title, OmniKind.Open) }
                        }
                        val local = OmniIndex.search(q, open, browser.history.entries(), System.currentTimeMillis(), limit = if (fromWeb.isEmpty()) 6 else 4)
                            .map {
                                val kind = if (it.kind == OmniKind.Open) Suggestion.Kind.Open else Suggestion.Kind.History
                                Suggestion(it.title.ifBlank { UrlInput.pretty(it.url) }, it.url, kind)
                            }
                        local + fromWeb.map { Suggestion(it, UrlInput.search(it, settings.searchEngine), Suggestion.Kind.Web) }
                    }
                },
                menuOpen = menuOpen,
                onGo = { text ->
                    collapse()
                    browser.submit(text, newPageFromWall = !onPage)
                },
                onMenu = { menuOpen = !menuOpen },
                onDismiss = ::collapse,
            ) {
                SiteMenu(
                    tab = tab,
                    rule = rule,
                    tabCount = browser.openPages.size,
                    adblockGlobal = settings.adblock,
                    onBack = { collapse(); browser.back() },
                    onForward = { collapse(); browser.forward() },
                    onReload = { collapse(); browser.reload() },
                    onShare = { collapse(); tab?.url?.let { actions.share(it, tab.title) } },
                    onTabs = { collapse(); browser.goHome() },
                    onDesktop = { browser.setDesktop(it) },
                    onAdblock = { browser.setAdblockForSite(it) },
                    onJs = { browser.setJsEnabled(it) },
                    onNakd = { now, always -> collapse(); browser.setNakd(now, always) },
                    cookiesAllowed = browser.cookiesAllowed(tab?.site),
                    rejectsCookies = settings.rejectCookies,
                    onCookies = browser::setCookies,
                    onRead = { collapse(); browser.setReading(it) },
                    onZappr = { collapse(); browser.startZappr() },
                    onCustomize = { collapse(); overlay = Overlay.Customize(null) },
                    onPin = { collapse(); tab?.url?.let { browser.topSites.addPinned(it, tab.title) } },
                    onSettings = { collapse(); settingsPart = null; overlay = Overlay.Settings },
                )
            }
        }

        when (val o = overlay) {
            Overlay.None -> Unit
            Overlay.Settings -> SettingsSheet(
                settings = settings,
                ruleCount = browser.filters.ruleCount,
                updating = browser.filters.updating,
                listError = browser.filters.lastError,
                blockedTotal = browser.filters.blockedCount.get(),
                onUpdateLists = { browser.filters.update() },
                onListsChanged = { browser.filters.update() },
                onRejectCookies = browser::setRejectCookies,
                onBlockThirdParty = browser::setBlockThirdPartyCookies,
                onClearBrowsing = actions.clearBrowsingData,
                part = settingsPart,
                onDismiss = { overlay = Overlay.None },
            )
            is Overlay.Customize -> {
                val host = tab?.site
                if (host == null) overlay = Overlay.None
                else CustomizeSheet(
                    host = host,
                    rule = browser.ruleFor(tab),
                    globalCss = settings.globalCss,
                    prefill = o.prefill,
                    onRule = { change -> browser.updateRule(change) },
                    onTextZoom = browser::setTextZoom,
                    onGlobalCss = { settings.globalCss = it },
                    onDismiss = { overlay = Overlay.None },
                )
            }
        }
    }
}
