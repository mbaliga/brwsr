package dev.aarso.brwsr.core

import java.net.URLEncoder

/** [suggest] is the engine's own type-ahead address; every one answers `["query",["a","b"]]`. */
enum class SearchEngine(val label: String, val template: String, val suggest: String) {
    DuckDuckGo("DuckDuckGo", "https://duckduckgo.com/?q=%s", "https://duckduckgo.com/ac/?q=%s&type=list"),
    Startpage("Startpage", "https://www.startpage.com/do/search?q=%s", "https://www.startpage.com/suggestions?q=%s&format=opensearch"),
    Brave("Brave", "https://search.brave.com/search?q=%s", "https://search.brave.com/api/suggest?q=%s"),
    Google("Google", "https://www.google.com/search?q=%s", "https://www.google.com/complete/search?client=firefox&q=%s"),
    Kagi("Kagi", "https://kagi.com/search?q=%s", "https://kagisuggest.com/api/autosuggest?q=%s"),
}

/** Turns whatever was typed into the pill into something loadable. */
object UrlInput {
    private val SCHEME = Regex("^[a-zA-Z][a-zA-Z0-9+.-]*:")
    private val HOSTLIKE = Regex("^(localhost|[\\p{L}0-9-]+(\\.[\\p{L}0-9-]+)+|\\d{1,3}(\\.\\d{1,3}){3})(:\\d+)?([/?#].*)?$")

    private val WEB_LINK = Regex("https?://[^\\s<>\"]+", RegexOption.IGNORE_CASE)
    private val IPV4 = Regex("^\\d{1,3}(\\.\\d{1,3}){3}$")

    fun resolve(raw: String, engine: SearchEngine): String {
        val text = raw.trim()
        if (text.isEmpty()) return ""
        if (text.contains(' ')) return search(text, engine)
        if (SCHEME.containsMatchIn(text)) {
            val scheme = text.substringBefore(':').lowercase()
            if (scheme == "http" || scheme == "https") return text
            if (text.lowercase() == "about:blank") return "about:blank"
            // Everything else that parses as a scheme is searched for, never loaded: javascript:
            // would run in the open page, and file:, content: and data: have no place here.
            // "localhost:8080" and "example.com:443/x" also parse as a scheme; they are hosts.
            if (!HOSTLIKE.matches(text)) return search(text, engine)
        }
        if (HOSTLIKE.matches(text)) {
            val host = text.substringBefore('/').substringBefore('?').substringBefore('#').substringBefore(':')
            val tld = host.substringAfterLast('.', "")
            val local = host == "localhost" || IPV4.matches(host)
            // "3.14" or "v1.2" style input is not a site.
            if (!local && (tld.length < 2 || tld.all { it.isDigit() })) return search(text, engine)
            return (if (local) "http://" else "https://") + text
        }
        return search(text, engine)
    }

    /**
     * What another app handed over (a link, or shared text). The first web address in it wins;
     * with none, the text is searched for. Never returns anything but http(s).
     */
    fun fromOutside(text: String, engine: SearchEngine): String {
        val t = text.trim()
        if (t.isEmpty()) return ""
        val link = WEB_LINK.find(t)?.value?.trimEnd('.', ',', ')', ']', '>', '"', '\'')
        if (link != null) return link
        return resolve(t, engine).takeIf { it.startsWith("https://") || it.startsWith("http://") } ?: search(t, engine)
    }

    /** True when [raw] reads as an address (or could hold one), so it is never sent for suggestions. */
    fun looksLikeAddress(raw: String): Boolean {
        val t = raw.trim()
        if (t.contains("://")) return true
        return !t.contains(' ') && t.any { it == '.' || it == '/' || it == ':' || it == '@' }
    }

    /** The user typed a host with no scheme, so https was our choice rather than theirs. */
    fun schemeWasGuessed(raw: String, resolved: String): Boolean =
        resolved.startsWith("https://") && resolved == "https://" + raw.trim()

    fun search(query: String, engine: SearchEngine): String =
        engine.template.replace("%s", URLEncoder.encode(query, "UTF-8"))

    /** What the pill shows for a loaded page: no scheme, no www, no trailing slash. */
    fun pretty(url: String): String =
        url.removePrefix("https://").removePrefix("http://").removePrefix("www.").trimEnd('/')
}
