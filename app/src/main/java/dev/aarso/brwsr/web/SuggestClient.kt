package dev.aarso.brwsr.web

import dev.aarso.brwsr.core.SearchEngine
import dev.aarso.brwsr.core.WebSuggest
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.HttpURLConnection
import java.net.URL

/** Fetches type-ahead from the chosen search engine: https, no cookies, no redirects, nothing kept. */
object SuggestClient {
    // A plain, common value: Startpage answers nothing without one, and ours would single brwsr out.
    private const val USER_AGENT =
        "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Mobile Safari/537.36"
    private const val MAX_BYTES = 64 * 1024

    suspend fun ask(typed: String, engine: SearchEngine): List<String> {
        if (!WebSuggest.shouldAsk(typed)) return emptyList()
        val body = withContext(Dispatchers.IO) { runCatching { fetch(WebSuggest.requestUrl(typed, engine)) }.getOrNull() }
        return body?.let { WebSuggest.parse(it, typed) }.orEmpty()
    }

    private fun fetch(url: String): String? {
        val c = URL(url).openConnection() as HttpURLConnection
        c.connectTimeout = 3_000
        c.readTimeout = 3_000
        c.instanceFollowRedirects = false
        c.setRequestProperty("User-Agent", USER_AGENT)
        try {
            if (c.responseCode != HttpURLConnection.HTTP_OK) return null
            c.inputStream.use { input ->
                val buf = ByteArray(MAX_BYTES)
                var n = 0
                while (n < buf.size) {
                    val r = input.read(buf, n, buf.size - n)
                    if (r < 0) break
                    n += r
                }
                return String(buf, 0, n, Charsets.UTF_8)
            }
        } finally {
            c.disconnect()
        }
    }
}
