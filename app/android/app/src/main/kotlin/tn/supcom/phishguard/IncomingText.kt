package tn.supcom.phishguard

/**
 * Turns what Android hands to PhishGuard (the share menu, or the menu shown on
 * selected text) into what Flutter receives on the "phishguard/share" channel.
 *
 * Pure Kotlin, without Android classes, so it is unit-tested on the JVM
 * (see src/test). MainActivity reads the Intent and calls [fromIntent].
 */
object IncomingText {
    /** Same limit as the server (models.py: MaskedMessage.text max_length). */
    const val MAX_LENGTH = 5000

    const val ACTION_SEND = "android.intent.action.SEND"
    const val ACTION_PROCESS_TEXT = "android.intent.action.PROCESS_TEXT"

    sealed interface Result {
        fun toMap(): Map<String, Any?>
    }

    /** A text to put in the message field. [via]: "share" or "selection". */
    data class Text(
        val text: String,
        val sourceApp: String?,
        val via: String,
        val truncated: Boolean,
    ) : Result {
        override fun toMap(): Map<String, Any?> =
            mapOf("text" to text, "sourceApp" to sourceApp, "via" to via, "truncated" to truncated)
    }

    /** Something was shared, but no text PhishGuard can check. [reason]: "noText" or "notText". */
    data class Unsupported(val reason: String, val sourceApp: String?) : Result {
        override fun toMap(): Map<String, Any?> = mapOf("unsupported" to reason, "sourceApp" to sourceApp)
    }

    /**
     * Returns null when the app was not opened by a share or a selection
     * (normal launch), or when Android re-delivers an old share because the
     * user came back to the app from the recent apps screen.
     */
    fun fromIntent(
        action: String?,
        mimeType: String?,
        text: CharSequence?,
        subject: CharSequence?,
        processText: CharSequence?,
        sourceApp: String?,
        launchedFromHistory: Boolean,
    ): Result? {
        if (launchedFromHistory) return null
        return when (action) {
            ACTION_PROCESS_TEXT -> {
                val selected = clean(processText)
                if (selected.isEmpty()) Unsupported("noText", sourceApp) else build(selected, sourceApp, "selection")
            }
            ACTION_SEND -> {
                if (mimeType?.startsWith("text/") != true) return Unsupported("notText", sourceApp)
                val body = clean(text)
                if (body.isEmpty()) return Unsupported("noText", sourceApp)
                // E-mail apps put the subject apart; it often carries the bait ("Your account is locked").
                val title = clean(subject)
                val full = if (title.isEmpty() || body.contains(title)) body else "$title\n$body"
                build(full, sourceApp, "share")
            }
            else -> null
        }
    }

    private fun clean(value: CharSequence?): String =
        value?.toString()?.replace("\r\n", "\n")?.replace('\r', '\n')?.trim().orEmpty()

    private fun build(text: String, sourceApp: String?, via: String): Text {
        if (text.length <= MAX_LENGTH) return Text(text, sourceApp, via, truncated = false)
        // Never cut a character in two (emoji and some scripts use two UTF-16 units).
        var end = MAX_LENGTH
        if (Character.isHighSurrogate(text[end - 1])) end -= 1
        return Text(text.substring(0, end).trimEnd(), sourceApp, via, truncated = true)
    }
}
