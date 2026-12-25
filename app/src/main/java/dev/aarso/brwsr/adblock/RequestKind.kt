package dev.aarso.brwsr.adblock

/**
 * What a request is for, as a set of bits. Android hands over the address and the headers but not
 * the kind, so this is read from `Accept` and the file ending. When they don't settle it, every
 * kind it could be is set, and a rule limited to some kinds applies only if it covers them all.
 */
object RequestKind {
    const val SCRIPT = 1
    const val IMAGE = 2
    const val STYLE = 4
    const val FETCH = 8
    const val FRAME = 16
    const val MEDIA = 32
    const val FONT = 64
    const val OBJECT = 128
    const val PING = 256
    const val SOCKET = 512
    const val OTHER = 1024
    const val ANY = 2047

    /** A request that accepts anything: never a picture, a style sheet or a frame, which say so. */
    private const val PLAIN = ANY and (IMAGE or STYLE or FRAME).inv()

    private val ENDINGS = mapOf(
        "js" to SCRIPT, "mjs" to SCRIPT, "json" to FETCH,
        "woff" to FONT, "woff2" to FONT, "ttf" to FONT, "otf" to FONT,
        "mp4" to MEDIA, "webm" to MEDIA, "mp3" to MEDIA, "m4a" to MEDIA, "ogg" to MEDIA,
        "css" to STYLE, "gif" to IMAGE, "png" to IMAGE, "jpg" to IMAGE, "jpeg" to IMAGE,
        "webp" to IMAGE, "avif" to IMAGE, "svg" to IMAGE, "ico" to IMAGE,
    )

    fun of(accept: String?, url: String): Int {
        val a = accept.orEmpty().trim().lowercase()
        return when {
            a.startsWith("text/css") -> STYLE
            a.startsWith("image/") -> IMAGE
            a.startsWith("text/html,application/xhtml+xml") -> FRAME
            // A page's own code can ask for whatever it likes; nothing else names other types.
            a.isNotEmpty() && a != "*/*" -> FETCH
            else -> {
                val path = url.substringBefore('#').substringBefore('?').substringAfter("://").substringAfter('/', "")
                val possible = if (a.isEmpty()) ANY else PLAIN
                val named = ENDINGS[path.substringAfterLast('/').substringAfterLast('.', "").lowercase()] ?: possible
                (named and possible).takeIf { it != 0 } ?: possible
            }
        }
    }

    /** The bits for a filter option's name, or null when it isn't a kind of request. */
    fun named(option: String): Int? = when (option) {
        "script" -> SCRIPT
        "image" -> IMAGE
        "stylesheet", "css" -> STYLE
        "xmlhttprequest", "xhr" -> FETCH
        "subdocument", "frame" -> FRAME
        "media" -> MEDIA
        "font" -> FONT
        "object", "object-subrequest" -> OBJECT
        "ping", "beacon" -> PING
        "websocket", "webrtc" -> SOCKET
        "other" -> OTHER
        else -> null
    }
}
