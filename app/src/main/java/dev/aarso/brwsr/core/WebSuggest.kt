package dev.aarso.brwsr.core

import java.net.URLEncoder

/** Type-ahead from the chosen search engine: what may be asked, and how to read the answer. */
object WebSuggest {
    const val MIN_CHARS = 2
    const val MAX_CHARS = 80

    /**
     * Only words someone would search for leave the phone. Addresses, half-typed addresses and
     * anything with an @ stay local, and so does a long paste.
     */
    fun shouldAsk(typed: String): Boolean {
        val t = typed.trim()
        return t.length in MIN_CHARS..MAX_CHARS && !UrlInput.looksLikeAddress(t)
    }

    fun requestUrl(typed: String, engine: SearchEngine): String =
        engine.suggest.replace("%s", URLEncoder.encode(typed.trim(), "UTF-8"))

    /** Reads the OpenSearch shape `["query",["one","two"], …]`. Anything else gives no suggestions. */
    fun parse(body: String, typed: String, limit: Int = 4): List<String> {
        val r = Reader(body)
        if (!r.take('[')) return emptyList()
        r.string() ?: return emptyList()
        if (!r.take(',') || !r.take('[')) return emptyList()
        val out = LinkedHashSet<String>()
        while (true) {
            val s = r.string() ?: break
            if (s.isNotBlank() && !s.trim().equals(typed.trim(), ignoreCase = true)) out += s.trim()
            if (!r.take(',')) break
        }
        return out.take(limit)
    }

    /** Just enough JSON for an array of strings, so this stays testable without android. */
    private class Reader(private val s: String) {
        private var i = 0

        private fun skip() { while (i < s.length && (s[i].isWhitespace() || s[i] == '\uFEFF')) i++ }

        fun take(c: Char): Boolean {
            skip()
            if (i < s.length && s[i] == c) { i++; return true }
            return false
        }

        fun string(): String? {
            if (!take('"')) return null
            val sb = StringBuilder()
            while (i < s.length) {
                val c = s[i++]
                if (c == '"') return sb.toString()
                if (c != '\\') { sb.append(c); continue }
                when (val e = s.getOrNull(i++) ?: return null) {
                    'n', 't', 'r', 'b', 'f' -> sb.append(' ')
                    'u' -> {
                        val hex = s.drop(i).take(4).toIntOrNull(16) ?: return null
                        sb.append(hex.toChar())
                        i += 4
                    }
                    else -> sb.append(e)
                }
            }
            return null
        }
    }
}
