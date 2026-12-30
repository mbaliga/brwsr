package dev.aarso.brwsr.data

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import dev.aarso.brwsr.core.Hosts
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** "Hide every element whose text contains [text], plus [up] ancestors." From Zappr's search. */
data class TextZap(val text: String, val up: Int)

enum class FontChoice(val label: String, val css: String?) {
    Site("Site", null),
    Sans("Sans", "system-ui, -apple-system, Roboto, sans-serif"),
    Serif("Serif", "Georgia, 'Noto Serif', serif"),
    Mono("Mono", "ui-monospace, 'Roboto Mono', monospace"),
}

enum class TextCase(val label: String, val css: String?) {
    Site("Site", null), Lower("lower", "lowercase"), Upper("UPPER", "uppercase"), Title("Title", "capitalize");
}

/** Everything the user has decided about one site. */
data class SiteRule(
    val zaps: List<String> = emptyList(),
    val textZaps: List<TextZap> = emptyList(),
    val css: String = "",
    val nakd: Boolean = false,
    val adblockOff: Boolean = false,
    val desktop: Boolean = false,
    val jsOff: Boolean = false,
    val dark: Boolean = false,
    val unstick: Boolean = false,
    val hideImages: Boolean = false,
    val font: FontChoice = FontChoice.Site,
    val textZoom: Int = 100,
    val textCase: TextCase = TextCase.Site,
    /** `#rrggbb`, or empty for the site's own. */
    val background: String = "",
    val textColor: String = "",
    val linkColor: String = "",
    /** Cookies are refused everywhere until the user allows them for a site. */
    val cookies: Boolean = false,
) {
    val isEmpty get() = this == SiteRule()

    /** Whether the page itself has to know: some switches (cookies, desktop…) only matter outside it. */
    val changesPage get() = copy(cookies = false, desktop = false, jsOff = false, textZoom = 100) != SiteRule()

    fun toJson(): JSONObject = JSONObject().apply {
        put("zaps", JSONArray(zaps))
        put("textZaps", JSONArray(textZaps.map { JSONObject().put("t", it.text).put("u", it.up) }))
        put("css", css); put("nakd", nakd); put("adblockOff", adblockOff); put("desktop", desktop)
        put("jsOff", jsOff); put("dark", dark); put("unstick", unstick); put("hideImages", hideImages)
        put("font", font.name); put("textZoom", textZoom)
        put("textCase", textCase.name); put("cookies", cookies)
        put("bg", background); put("fg", textColor); put("link", linkColor)
    }

    companion object {
        fun fromJson(o: JSONObject) = SiteRule(
            zaps = o.optJSONArray("zaps")?.let { a -> List(a.length()) { a.getString(it) } }.orEmpty(),
            textZaps = o.optJSONArray("textZaps")?.let { a ->
                List(a.length()) { a.getJSONObject(it).let { t -> TextZap(t.getString("t"), t.optInt("u")) } }
            }.orEmpty(),
            css = o.optString("css"),
            nakd = o.optBoolean("nakd"),
            adblockOff = o.optBoolean("adblockOff"),
            desktop = o.optBoolean("desktop"),
            jsOff = o.optBoolean("jsOff"),
            dark = o.optBoolean("dark"),
            unstick = o.optBoolean("unstick"),
            hideImages = o.optBoolean("hideImages"),
            font = runCatching { FontChoice.valueOf(o.optString("font")) }.getOrDefault(FontChoice.Site),
            textZoom = o.optInt("textZoom", 100),
            textCase = runCatching { TextCase.valueOf(o.optString("textCase")) }.getOrDefault(TextCase.Site),
            background = color(o.optString("bg")),
            textColor = color(o.optString("fg")),
            linkColor = color(o.optString("link")),
            cookies = o.optBoolean("cookies"),
        )

        private val HEX = Regex("^#[0-9a-fA-F]{6}$")
        private fun color(s: String) = if (HEX.matches(s)) s else ""
    }
}

/** Per-site rules keyed by host (without www). Compose state; persisted as one JSON file. */
class SiteRules(context: Context, private val scope: CoroutineScope, private val changed: () -> Unit = {}) {
    private val file = File(context.filesDir, "sites.json")
    var all by mutableStateOf(load())
        private set
    private var saveJob: Job? = null

    fun of(host: String?): SiteRule = host?.let { all[key(it)] } ?: SiteRule()

    /** Allowing cookies on example.com also covers its subdomains, where its sign-in page often lives. */
    fun cookiesAllowed(host: String?): Boolean =
        host != null && Hosts.suffixes(key(host)).any { all[it]?.cookies == true }

    /** What to do to a page on [host]: its own changes, or failing that its nearest parent domain's. */
    fun forPage(host: String?): SiteRule =
        host?.let { h -> Hosts.suffixes(key(h)).firstNotNullOfOrNull { s -> all[s]?.takeIf { it.changesPage } } } ?: SiteRule()

    /** Every site whose pages are changed, parents before their subdomains so the closest match wins. */
    fun changingPages(): List<Pair<String, SiteRule>> =
        all.entries.filter { it.value.changesPage }.sortedBy { it.key.length }.map { it.key to it.value }

    fun update(host: String, change: (SiteRule) -> SiteRule) {
        val k = key(host)
        val next = change(all[k] ?: SiteRule())
        all = if (next.isEmpty) all - k else all + (k to next)
        scheduleSave()
    }

    fun clear(host: String) = update(host) { SiteRule() }

    private fun key(host: String) = host.lowercase().removePrefix("www.")

    private fun load(): Map<String, SiteRule> = runCatching {
        val o = JSONObject(file.readText())
        o.keys().asSequence().associateWith { SiteRule.fromJson(o.getJSONObject(it)) }
    }.getOrDefault(emptyMap())

    private fun scheduleSave() {
        changed()
        saveJob?.cancel()
        saveJob = scope.launch(Dispatchers.IO) {
            delay(300)
            val o = JSONObject()
            all.forEach { (k, v) -> o.put(k, v.toJson()) }
            val tmp = File(file.parentFile, "sites.json.tmp")
            tmp.writeText(o.toString())
            tmp.renameTo(file)
        }
    }

    companion object {
        fun hostKey(url: String?): String? = url?.let(Hosts::hostOf)
    }
}
