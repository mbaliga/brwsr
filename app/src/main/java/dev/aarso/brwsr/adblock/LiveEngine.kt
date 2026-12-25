package dev.aarso.brwsr.adblock

import java.io.File
import java.io.Reader

/**
 * The engine in use. The built-in list is compiled as this is made, before any page can ask, and
 * the downloaded lists take over when [compile] has read them.
 */
class LiveEngine(private val builtin: () -> Reader) {
    @Volatile
    var engine: FilterEngine = build(emptyList())
        private set

    fun compile(lists: List<File>): FilterEngine = build(lists).also { engine = it }

    private fun build(lists: List<File>): FilterEngine {
        val b = FilterEngine.Builder()
        runCatching { builtin().useLines { it.forEach(b::addLine) } }
        for (f in lists) if (f.exists()) runCatching { f.bufferedReader().useLines { it.forEach(b::addLine) } }
        return b.build()
    }
}
