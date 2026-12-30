package dev.aarso.brwsr.data

import java.time.LocalDate

/** How many requests were blocked on one day. */
data class DayCount(val day: LocalDate, val count: Long) {
    override fun toString() = "$day $count"

    companion object {
        fun parse(text: String): DayCount? = runCatching {
            val (day, count) = text.split(' ')
            DayCount(LocalDate.parse(day), count.toLong()).takeIf { it.count > 0 }
        }.getOrNull()
    }
}

/**
 * Counts blocked requests for the latest day anything was blocked, and forgets the day before it.
 * Only a date and a number: never what was blocked, or on which site. Called from WebView's threads.
 */
class BlockedDay(saved: String, private val today: () -> LocalDate = LocalDate::now) {
    private var latest = DayCount.parse(saved)

    @Synchronized fun add() {
        val day = today()
        latest = DayCount(day, 1 + (latest?.takeIf { it.day == day }?.count ?: 0))
    }

    @Synchronized fun clear() { latest = null }

    @Synchronized fun text(): String = latest?.toString().orEmpty()
}
