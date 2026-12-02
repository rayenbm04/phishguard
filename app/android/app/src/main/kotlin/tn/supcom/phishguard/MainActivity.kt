package tn.supcom.phishguard

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Receives text from the Android share menu ("Share" -> PhishGuard) and from the
 * menu shown on selected text ("Check with PhishGuard"), and hands it to Flutter
 * through the "phishguard/share" channel. Nothing is analysed here: Flutter puts
 * the text in the message field and waits for the user to tap Check.
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    /** The share that opened the app, kept until Flutter asks for it once. */
    private var initialShared: Map<String, Any?>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // A recreated activity (savedInstanceState != null) already handed its share over.
        if (savedInstanceState == null) initialShared = consume(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "getInitialSharedText") {
                    result.success(initialShared)
                    initialShared = null // Handed over once, never twice.
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    /** A share while the app is already open (launchMode singleTop). */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        consume(intent)?.let { channel?.invokeMethod("onSharedText", it) }
    }

    /** Reads the share, then clears it from the intent so it cannot be read again. */
    private fun consume(intent: Intent?): Map<String, Any?>? {
        if (intent == null) return null
        val result = IncomingText.fromIntent(
            action = intent.action,
            mimeType = intent.type,
            text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT),
            subject = intent.getCharSequenceExtra(Intent.EXTRA_SUBJECT),
            processText = intent.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT),
            sourceApp = referrer?.host,
            launchedFromHistory = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0,
        ) ?: return null
        intent.action = Intent.ACTION_MAIN
        intent.removeExtra(Intent.EXTRA_TEXT)
        intent.removeExtra(Intent.EXTRA_SUBJECT)
        intent.removeExtra(Intent.EXTRA_PROCESS_TEXT)
        return result.toMap()
    }

    private companion object {
        const val CHANNEL = "phishguard/share"
    }
}
