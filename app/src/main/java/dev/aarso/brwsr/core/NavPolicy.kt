package dev.aarso.brwsr.core

/** What to do with an address a page (or another app) wants opened. */
enum class LinkKind { Web, External, Blocked }

/** The navigation rules that keep people safe. Pure, so every one is tested on the JVM. */
object NavPolicy {
    /** Schemes that must never leave a page: they reach into this app, the phone's files, or run code. */
    private val NEVER = setOf(
        "javascript", "data", "file", "content", "blob", "about", "filesystem", "view-source", "chrome", "android.resource",
    )
    private val SCHEME = Regex("^[a-z][a-z0-9+.-]*$")

    fun schemeOf(url: String): String =
        url.trim().substringBefore(':', "").lowercase().takeIf { SCHEME.matches(it) }.orEmpty()

    fun isWeb(url: String): Boolean = schemeOf(url).let { it == "http" || it == "https" }

    /** Another app opens only for something the user tapped, and never for the schemes above. */
    fun classify(url: String, hasGesture: Boolean): LinkKind {
        val s = schemeOf(url)
        return when {
            s == "http" || s == "https" -> LinkKind.Web
            s.isEmpty() || s in NEVER || !hasGesture -> LinkKind.Blocked
            else -> LinkKind.External
        }
    }

    /** An `intent:` link may name a page to show when the app is missing. Only a web page will do. */
    fun safeFallback(url: String?): String? = url?.trim()?.takeIf(::isWeb)

    /** Names that only mean something on this phone or network, where https rarely exists. */
    fun isLocal(host: String): Boolean {
        val h = host.lowercase().trimEnd('.')
        if (h.startsWith("[") || !h.contains('.')) return true
        if (h.endsWith(".local") || h.endsWith(".localhost") || h.endsWith(".lan") || h.endsWith(".home.arpa")) return true
        val p = h.split('.').map { it.toIntOrNull() ?: return false }
        if (p.size != 4) return false
        return p[0] == 10 || p[0] == 127 || (p[0] == 192 && p[1] == 168) || (p[0] == 172 && p[1] in 16..31) || (p[0] == 169 && p[1] == 254)
    }

    /** The https form of a public http address, or null when it should be left as it is. */
    fun upgrade(url: String): String? {
        if (schemeOf(url) != "http") return null
        val rest = url.trim().substringAfter("://", "")
        val authority = rest.substringBefore('/').substringBefore('?').substringBefore('#').substringAfterLast('@')
        // An explicit port almost never speaks https on the same number.
        if (authority.isEmpty() || isLocal(authority) || authority.substringAfterLast(':', "").toIntOrNull() != null) return null
        return "https://$rest"
    }
}

/** The origins a per-site script may run on, in WebView's rule syntax. */
object SiteOrigins {
    private val NAME = Regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*$")
    private val IPV4 = Regex("^\\d{1,3}(\\.\\d{1,3}){3}$")

    /** [host] and everything under it. Empty when the name can't be written as a rule. */
    fun of(host: String): Set<String> {
        val h = host.lowercase()
        if (!NAME.matches(h)) return emptySet()
        val exact = setOf("https://$h", "http://$h")
        return if (IPV4.matches(h) || !h.contains('.')) exact else exact + setOf("https://*.$h", "http://*.$h")
    }
}

/** Reading a `Cookie:` header and writing the lines that make those cookies expire. */
object CookieText {
    fun names(header: String?): List<String> =
        header.orEmpty().split(';').map { it.substringBefore('=').trim() }.filter { it.isNotEmpty() }.distinct()

    /** One line per place the cookie could have been set from [host]: the host itself, and each parent domain. */
    fun expire(name: String, host: String): List<String> {
        val base = "$name=; Max-Age=0; Path=/"
        val reg = Hosts.registrable(host)
        val domains = Hosts.suffixes(host).filter { it == reg || it.endsWith(".$reg") }.toList()
        return listOf(base) + domains.map { "$base; Domain=$it" }
    }
}

/** File names for downloads. A site suggests them, so nothing in them is trusted. */
object DownloadName {
    private const val MAX = 120
    /** Reordering and invisible marks: they can make "exe.pdf" out of "fdp.exe". */
    private val HIDDEN = Regex("[\\p{Cc}\\p{Cf}]")

    fun clean(raw: String?): String {
        val name = raw.orEmpty().replace(HIDDEN, "").substringAfterLast('/').substringAfterLast('\\')
            .replace(Regex("[:*?\"<>|]"), "_").trim().trimStart('.').trim()
        if (name.isEmpty()) return "download"
        if (name.length <= MAX) return name
        val ext = name.substringAfterLast('.', "").takeIf { it.isNotEmpty() && it.length <= 10 }
        return if (ext == null) name.take(MAX) else name.take(MAX - ext.length - 1) + "." + ext
    }

    fun size(bytes: Long): String? = when {
        bytes <= 0 -> null
        bytes < 1_000 -> "$bytes B"
        bytes < 1_000_000 -> "${bytes / 1_000} KB"
        bytes < 1_000_000_000 -> "%.1f MB".format(java.util.Locale.ROOT, bytes / 1e6)
        else -> "%.1f GB".format(java.util.Locale.ROOT, bytes / 1e9)
    }
}

/** Keeps addresses out of crash reports: an exception message can quote the page you were on. */
object Redact {
    private val URL = Regex("[A-Za-z][A-Za-z0-9+.-]*://[^\\s\"'<>)]+")
    fun urls(text: String): String = URL.replace(text) { it.value.substringBefore("://") + "://(address removed)" }
}
