package tn.supcom.phishguard

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Run with: cd app/android && ./gradlew :app:testDebugUnitTest */
class IncomingTextTest {
    private fun send(
        text: String?,
        type: String? = "text/plain",
        subject: String? = null,
        fromHistory: Boolean = false,
    ) = IncomingText.fromIntent(
        action = IncomingText.ACTION_SEND,
        mimeType = type,
        text = text,
        subject = subject,
        processText = null,
        sourceApp = "com.whatsapp",
        launchedFromHistory = fromHistory,
    )

    @Test
    fun sharedTextIsHandedOverWithItsSource() {
        val result = send("  Votre colis est bloqué  ") as IncomingText.Text
        assertEquals("Votre colis est bloqué", result.text)
        assertEquals("com.whatsapp", result.sourceApp)
        assertEquals("share", result.via)
        assertEquals(false, result.truncated)
    }

    @Test
    fun subjectIsAddedOnceBeforeTheBody() {
        val withSubject = send("Cliquez ici", subject = "Compte bloqué") as IncomingText.Text
        assertEquals("Compte bloqué\nCliquez ici", withSubject.text)
        val alreadyInBody = send("Compte bloqué : cliquez ici", subject = "Compte bloqué") as IncomingText.Text
        assertEquals("Compte bloqué : cliquez ici", alreadyInBody.text)
    }

    @Test
    fun windowsLineEndingsAreNormalised() {
        assertEquals("a\nb", (send("a\r\nb") as IncomingText.Text).text)
    }

    @Test
    fun emptyOrNonTextSharesAreReportedNotDropped() {
        assertEquals(IncomingText.Unsupported("noText", "com.whatsapp"), send("   "))
        assertEquals(IncomingText.Unsupported("noText", "com.whatsapp"), send(null))
        assertEquals(IncomingText.Unsupported("notText", "com.whatsapp"), send("x", type = "image/png"))
    }

    @Test
    fun anOldShareReplayedFromRecentAppsIsIgnored() {
        assertNull(send("Votre colis est bloqué", fromHistory = true))
    }

    @Test
    fun aNormalLaunchIsNotAShare() {
        assertNull(
            IncomingText.fromIntent("android.intent.action.MAIN", null, null, null, null, null, false),
        )
    }

    @Test
    fun selectedTextComesThroughTheSelectionMenu() {
        val result = IncomingText.fromIntent(
            IncomingText.ACTION_PROCESS_TEXT, "text/plain", null, null, "https://poste-tn.top", "com.android.chrome", false,
        ) as IncomingText.Text
        assertEquals("https://poste-tn.top", result.text)
        assertEquals("selection", result.via)
    }

    @Test
    fun longTextIsCutToTheServerLimitWithoutSplittingACharacter() {
        val long = "a".repeat(IncomingText.MAX_LENGTH - 1) + "😀" + "b".repeat(10)
        val result = send(long) as IncomingText.Text
        assertTrue(result.truncated)
        assertTrue(result.text.length <= IncomingText.MAX_LENGTH)
        assertTrue(!Character.isHighSurrogate(result.text.last()))
    }

    @Test
    fun mapSentToFlutterHasTheExpectedKeys() {
        val map = (send("hello") as IncomingText.Text).toMap()
        assertEquals(setOf("text", "sourceApp", "via", "truncated"), map.keys)
        assertEquals(setOf("unsupported", "sourceApp"), IncomingText.Unsupported("noText", null).toMap().keys)
    }
}
