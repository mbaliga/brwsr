package dev.aarso.brwsr

import android.app.Application
import android.content.SharedPreferences
import dev.aarso.brwsr.adblock.FilterLists
import dev.aarso.brwsr.core.Redact
import dev.aarso.brwsr.data.History
import dev.aarso.brwsr.data.Settings
import dev.aarso.brwsr.data.SiteRules
import dev.aarso.brwsr.data.TopSites
import dev.aarso.brwsr.widget.BRWSR_WIDGETS
import com.asystemofcells.crashrecovery.CrashRecovery
import com.asystemofcells.widgetkit.WidgetKit
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** App-lifetime state: preferences, site rules, top sites and the filter engine. */
class BrwsrApp : Application() {
    val scope = MainScope()
    lateinit var settings: Settings private set
    lateinit var rules: SiteRules private set
    lateinit var topSites: TopSites private set
    lateinit var history: History private set
    lateinit var filters: FilterLists private set

    override fun onCreate() {
        super.onCreate()
        CrashRecovery.install(this, appLabel = "brwsr", sanitizer = Redact::urls)
        settings = Settings(this)
        rules = SiteRules(this, scope, ::redrawWidgets)
        topSites = TopSites(this, scope, ::redrawWidgets)
        history = History(this, scope, ::redrawWidgets)
        filters = FilterLists(this, settings, scope)
        getSharedPreferences(Settings.FILE, MODE_PRIVATE).registerOnSharedPreferenceChangeListener(settingChanged)
        WidgetKit.followTextSize(this, *BRWSR_WIDGETS)
        scope.launch(Dispatchers.Default) { WidgetKit.offerPreviews(this@BrwsrApp, *BRWSR_WIDGETS) }
    }

    private var redraw: Job? = null

    /** Something a home screen widget shows has changed. Several changes at once are one redraw; with no widget placed, none. */
    private fun redrawWidgets() {
        redraw?.cancel()
        redraw = scope.launch {
            delay(600)
            WidgetKit.refresh(this@BrwsrApp, *BRWSR_WIDGETS)
        }
    }

    // Kept here because Android holds on to a listener only weakly.
    private val settingChanged = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
        if (key in WIDGET_SETTINGS) redrawWidgets()
    }

    private companion object {
        val WIDGET_SETTINGS = setOf("restoreUrls", "searchEngine", "adblock", "blockPopups", "rejectCookies", "listsUpdatedAt", "blockedDay")
    }
}
