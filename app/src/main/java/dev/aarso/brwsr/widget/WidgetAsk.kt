package dev.aarso.brwsr.widget

import java.security.MessageDigest

/** What a press on a home screen widget asks the app for. A fixed list: any other word is ignored. */
sealed interface WidgetAsk {
    val word: String

    /** The wall, with the address bar open. */
    data object Search : WidgetAsk { override val word = "search" }
    /** The wall. */
    data object Pages : WidgetAsk { override val word = "pages" }
    /** Settings, at Blocking. */
    data object Blocking : WidgetAsk { override val word = "blocking" }
    /** Settings, at Data. Clearing still asks there. */
    data object Data : WidgetAsk { override val word = "data" }
    data class Page(val id: String) : WidgetAsk { override val word get() = "page:$id" }
    data class Site(val id: String) : WidgetAsk { override val word get() = "site:$id" }

    companion object {
        private val ID = Regex("[0-9a-f]{16}")

        fun of(word: String): WidgetAsk? = when (word) {
            Search.word -> Search
            Pages.word -> Pages
            Blocking.word -> Blocking
            Data.word -> Data
            else -> word.substringAfter(':', "").takeIf(ID::matches)?.let { id ->
                when (word.substringBefore(':')) { "page" -> Page(id); "site" -> Site(id); else -> null }
            }
        }

        /** Tells one address from another without spelling it out, so no address is handed to the launcher. */
        fun idOf(address: String): String =
            MessageDigest.getInstance("SHA-256").digest(address.toByteArray()).take(8).joinToString("") { "%02x".format(it) }
    }
}
