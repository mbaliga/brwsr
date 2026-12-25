package dev.aarso.brwsr.web

import android.webkit.CookieManager
import dev.aarso.brwsr.core.CookieText

/**
 * Refuses cookies except on sites the user allowed.
 *
 * Android has one cookie switch for the whole app, not one per page, so the switch follows the
 * page in front: open while you are on an allowed site, shut the rest of the time (shut means
 * nothing is stored and nothing already stored is sent). A page still working in the background
 * while the switch is open could slip a cookie in; [sweep] deletes those as soon as it shuts.
 */
class CookieGate {
    private val cookies by lazy { CookieManager.getInstance() }
    private var open: Boolean? = null

    /** Follow the page in front. [others] are the hosts of every page not allowed to keep cookies. */
    fun follow(allowed: Boolean, others: Collection<String>) {
        if (open == allowed) return
        val wasOpen = open == true
        open = allowed
        cookies.setAcceptCookie(allowed)
        if (wasOpen) sweep(others)
    }

    fun sweep(hosts: Collection<String>) {
        if (open == null) return
        for (host in hosts.toSet()) forget(host)
    }

    fun forget(host: String) {
        for (scheme in listOf("https", "http")) {
            val url = "$scheme://$host/"
            for (name in CookieText.names(cookies.getCookie(url))) {
                CookieText.expire(name, host).forEach { cookies.setCookie(url, it) }
            }
        }
    }

    /** Cookies to send with a download, only where the page itself would have sent them. */
    fun forDownload(url: String): String? = if (open == true) cookies.getCookie(url)?.takeIf { it.isNotEmpty() } else null
}
