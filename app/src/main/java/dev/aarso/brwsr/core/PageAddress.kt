package dev.aarso.brwsr.core

/**
 * The address a page is shown under. Pure, so the rule is tested on the JVM: an address the user
 * asked for shows at once, but when a page sends itself somewhere, the address stays with the page
 * that is on the screen until the new one has arrived.
 */
data class PageAddress(
    /** The page that is really there. Null before anything has arrived. */
    val arrived: String? = null,
    /** What the user asked for and is waiting on. */
    val asked: String? = null,
) {
    val shown: String? get() = asked ?: arrived

    /** Typed, picked from the wall, tried again, or handed over by another app. */
    fun asking(url: String) = copy(asked = url)

    /** The page is sending itself elsewhere. A server passing on what the user asked for is still that. */
    fun leaving(isRedirect: Boolean) = if (isRedirect) this else copy(asked = null)

    /** A page, or a new address within the same page, is now the one on the screen. */
    fun arriving(url: String) = PageAddress(arrived = url)

    /** Nothing came of it: a file, an empty answer, or a load that was stopped. */
    fun settled() = copy(asked = null)

    companion object {
        fun same(a: String?, b: String?): Boolean =
            a != null && b != null && a.trimEnd('/').equals(b.trimEnd('/'), ignoreCase = true)
    }
}
