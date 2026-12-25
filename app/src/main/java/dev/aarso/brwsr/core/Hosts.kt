package dev.aarso.brwsr.core

import java.net.IDN

/** Host helpers. Pure JVM so the ad-block engine and its tests never touch android.net. */
object Hosts {

    /** Second-level labels under which registrations happen (co.uk, com.au, …). Heuristic, not the full PSL. */
    private val SECOND_LEVEL = setOf(
        "co", "com", "net", "org", "gov", "edu", "ac", "or", "ne", "go", "gob", "nic", "mil", "ltd", "plc",
    )

    private val ESCAPE = Regex("%([0-7][0-9a-fA-F])")

    /**
     * The site in an address, read the way the browser reads it. Only the part that names the site
     * is looked at, so nothing in the path or the query can make it come back empty.
     */
    fun hostOf(url: String): String? {
        val u = url.trim().filterNot { it == '\t' || it == '\n' || it == '\r' }
        val scheme = u.substringBefore(':', "").lowercase()
        val web = scheme == "http" || scheme == "https"
        val rest = when {
            // Web addresses may be written with one slash, three, or backslashes: all the same site.
            web -> u.substring(scheme.length + 1).trimStart('/', '\\')
            NavPolicy.schemeOf(u).isNotEmpty() && u.startsWith("://", scheme.length) -> u.substring(scheme.length + 3)
            else -> return null
        }
        val end = rest.indexOfFirst { it == '/' || it == '?' || it == '#' || (web && it == '\\') }
        val authority = (if (end < 0) rest else rest.substring(0, end)).substringAfterLast('@')
        if (authority.startsWith("[")) {
            return authority.substringBefore(']', "").takeIf { it.length > 1 }?.let { "${it.lowercase()}]" }
        }
        val name = authority.substringBefore(':').replace(ESCAPE) { it.groupValues[1].toInt(16).toChar().toString() }
        val ascii = if (name.all { it.code < 128 }) name else runCatching { IDN.toASCII(name, IDN.ALLOW_UNASSIGNED) }.getOrDefault(name)
        return ascii.lowercase().trimEnd('.').removePrefix("www.").takeIf { it.isNotEmpty() }
    }

    /** Approximate registrable domain ("eTLD+1"): `a.b.example.co.uk` → `example.co.uk`. */
    fun registrable(host: String): String {
        val labels = host.lowercase().trimEnd('.').split('.')
        if (labels.size <= 2) return labels.joinToString(".")
        val tld = labels[labels.size - 1]
        val sld = labels[labels.size - 2]
        val take = if (tld.length == 2 && sld in SECOND_LEVEL) 3 else 2
        return labels.takeLast(take).joinToString(".")
    }

    fun isThirdParty(requestHost: String, pageHost: String?): Boolean =
        pageHost != null && registrable(requestHost) != registrable(pageHost)

    /** `a.b.c.com` → [a.b.c.com, b.c.com, c.com, com]. */
    fun suffixes(host: String): Sequence<String> = sequence {
        var h = host
        while (true) {
            yield(h)
            val dot = h.indexOf('.')
            if (dot < 0) break
            h = h.substring(dot + 1)
        }
    }

    /** A short, readable label for a site — used when there is no favicon. */
    fun displayName(host: String): String {
        val reg = registrable(host)
        return reg.substringBefore('.').replaceFirstChar { it.uppercase() }
    }
}
