package com.dhanpath.tracker

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import java.util.Locale
import androidx.activity.enableEdgeToEdge
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {

    companion object {
        const val GENERAL_VOICE_CHANNEL = "com.dhanpath.tracker/general_voice"
        const val PUSH_NOTIF_CHANNEL = "com.dhanpath.tracker/push_notifications"
        /** Launcher shortcut action (shortcut intents cannot carry booleans). */
        const val ACTION_SPEAK_EXPENSE = "com.dhanpath.tracker.SPEAK_EXPENSE"

        fun wantsVoice(intent: Intent?): Boolean =
            intent != null && (intent.getBooleanExtra("trigger_voice_ai", false) ||
                intent.action == ACTION_SPEAK_EXPENSE)
    }

    private var generalVoiceChannel: MethodChannel? = null
    private var pushNotifChannel: MethodChannel? = null
    private var wakeWordReceiver: BroadcastReceiver? = null
    private var pushNotifReceiver: BroadcastReceiver? = null
    private var tts: TextToSpeech? = null
    /** null while the engine starts, then whether it is usable. */
    private var ttsReady: Boolean? = null
    private val ttsWaiting = mutableListOf<(Boolean) -> Unit>()
    /** Awaaz waits for each sentence to finish before opening the mic. */
    private val speechResults = mutableMapOf<String, MethodChannel.Result>()
    private var utteranceCounter = 0

    private fun withTts(action: (Boolean) -> Unit) {
        val ready = ttsReady
        if (ready != null) { action(ready); return }
        ttsWaiting.add(action)
        if (tts != null) return
        tts = TextToSpeech(this) { status ->
            runOnUiThread {
                val ok = status == TextToSpeech.SUCCESS
                ttsReady = ok
                if (ok) tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(utteranceId: String?) {}
                    override fun onDone(utteranceId: String?) = finishSpeech(utteranceId, true)
                    @Deprecated("Deprecated in Java")
                    override fun onError(utteranceId: String?) = finishSpeech(utteranceId, false)
                    override fun onError(utteranceId: String?, errorCode: Int) = finishSpeech(utteranceId, false)
                    override fun onStop(utteranceId: String?, interrupted: Boolean) = finishSpeech(utteranceId, true)
                })
                val waiting = ttsWaiting.toList()
                ttsWaiting.clear()
                waiting.forEach { it(ok) }
            }
        }
    }

    private fun finishSpeech(id: String?, ok: Boolean) {
        if (id == null) return
        runOnUiThread { speechResults.remove(id)?.success(ok) }
    }

    private fun finishAllSpeech() {
        val pending = speechResults.values.toList()
        speechResults.clear()
        pending.forEach { it.success(true) }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // ── 0. Screen privacy (FLAG_SECURE while App Lock is on) ──
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.dhanpath.tracker/privacy")
            .setMethodCallHandler { call, result ->
                if (call.method == "setSecureScreen") {
                    val secure = call.arguments as? Boolean ?: false
                    runOnUiThread {
                        if (secure) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }

        // ── 1. General Voice Wake-Word Channel ──
        generalVoiceChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, GENERAL_VOICE_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "startGeneralService" -> {
                        try {
                            val intent = Intent(this@MainActivity, GeneralWakeWordService::class.java)
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                startForegroundService(intent)
                            } else {
                                startService(intent)
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "Error starting GeneralWakeWordService: ${e.message}")
                            result.success(false)
                        }
                    }
                    "stopGeneralService" -> {
                        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                        manager?.cancel(GeneralWakeWordService.NOTIFICATION_ID)
                        try {
                            val intent = Intent(this@MainActivity, GeneralWakeWordService::class.java)
                            stopService(intent)
                        } catch (_: Exception) {}
                        result.success(true)
                    }
                    "isGeneralServiceRunning" -> {
                        result.success(GeneralWakeWordService.isRunning)
                    }
                    "testTriggerWakeWord" -> {
                        try {
                            val intent = Intent(this@MainActivity, GeneralWakeWordService::class.java).apply {
                                putExtra("test_trigger", true)
                            }
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                startForegroundService(intent)
                            } else {
                                startService(intent)
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    "getInitialVoiceTrigger" -> {
                        val trigger = wantsVoice(intent)
                        val query = intent?.getStringExtra("initial_voice_query")
                        if (trigger) {
                            // Consume so a later resume does not reopen voice.
                            intent?.putExtra("trigger_voice_ai", false)
                            intent?.action = Intent.ACTION_MAIN
                        }
                        result.success(
                            if (trigger) mapOf("trigger" to true, "initialQuery" to (query ?: "")) else null
                        )
                    }
                    "speakAssistantGreeting" -> {
                        val message = call.argument<String>("message") ?: "Hey boss, what's the expense today?"
                        withTts { ok ->
                            if (ok) try {
                                tts?.language = Locale("en", "IN")
                                tts?.speak(message, TextToSpeech.QUEUE_FLUSH, null, "greeting")
                            } catch (_: Exception) {}
                        }
                        result.success(true)
                    }
                    // Speaks in the given language; resolves true when the
                    // sentence ends, false if this phone has no voice for it.
                    "speak" -> {
                        val message = call.argument<String>("message") ?: ""
                        val tag = call.argument<String>("language") ?: "en-IN"
                        withTts { ok ->
                            val engine = tts
                            if (!ok || engine == null || message.isBlank()) {
                                result.success(false); return@withTts
                            }
                            val support = engine.setLanguage(Locale.forLanguageTag(tag))
                            if (support == TextToSpeech.LANG_MISSING_DATA ||
                                support == TextToSpeech.LANG_NOT_SUPPORTED) {
                                result.success(false); return@withTts
                            }
                            finishAllSpeech()
                            val id = "awaaz-${utteranceCounter++}"
                            speechResults[id] = result
                            if (engine.speak(message, TextToSpeech.QUEUE_FLUSH, null, id) != TextToSpeech.SUCCESS) {
                                speechResults.remove(id)?.success(false)
                            }
                        }
                    }
                    "stopSpeaking" -> {
                        try { tts?.stop() } catch (_: Exception) {}
                        finishAllSpeech()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        // Listen for internal wake-word broadcast from service
        val voiceFilter = IntentFilter(GeneralWakeWordService.ACTION_WAKE_WORD_DETECTED)
        wakeWordReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                val query = intent?.getStringExtra("initial_voice_query")
                val args = if (!query.isNullOrEmpty()) mapOf("initialQuery" to query) else null
                generalVoiceChannel?.invokeMethod("onWakeWordDetected", args)
            }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(wakeWordReceiver, voiceFilter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(wakeWordReceiver, voiceFilter)
        }

        // ── 2. Push Notification Interceptor Channel ──
        pushNotifChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PUSH_NOTIF_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "isPermissionGranted" -> {
                        val granted = PushNotificationInterceptorService.isPermissionGranted(this@MainActivity)
                        result.success(granted)
                    }
                    "requestPermission" -> {
                        val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                            flags = Intent.FLAG_ACTIVITY_NEW_TASK
                        }
                        startActivity(intent)
                        result.success(true)
                    }
                    "syncActiveNotifications" -> {
                        val items = PushNotificationInterceptorService.getActiveBankingNotifications()
                        result.success(items)
                    }
                    "drainPendingNotifications" -> {
                        val items = PushNotificationInterceptorService.drainPendingNotifications(this@MainActivity)
                        result.success(items)
                    }
                    "getDiagnosticLogs" -> {
                        val logs = synchronized(PushNotificationInterceptorService.recentInterceptedNotifications) {
                            ArrayList(PushNotificationInterceptorService.recentInterceptedNotifications)
                        }
                        result.success(logs)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        // Listen for real-time push notification broadcast
        val notifFilter = IntentFilter(PushNotificationInterceptorService.ACTION_NOTIFICATION_RECEIVED)
        pushNotifReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent == null) return
                val data = mapOf(
                    "package" to (intent.getStringExtra("package") ?: ""),
                    "title" to (intent.getStringExtra("title") ?: ""),
                    "text" to (intent.getStringExtra("text") ?: ""),
                    "subText" to (intent.getStringExtra("subText") ?: ""),
                    "postTime" to intent.getLongExtra("postTime", System.currentTimeMillis())
                )
                pushNotifChannel?.invokeMethod("onNotificationReceived", data)
            }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(pushNotifReceiver, notifFilter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(pushNotifReceiver, notifFilter)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (wantsVoice(intent)) {
            val query = intent.getStringExtra("initial_voice_query")
            val args = if (!query.isNullOrEmpty()) mapOf("initialQuery" to query) else null
            generalVoiceChannel?.invokeMethod("onWakeWordDetected", args)
        }
    }

    override fun onDestroy() {
        finishAllSpeech()
        try {
            tts?.stop()
            tts?.shutdown()
            tts = null
        } catch (_: Exception) {}
        if (wakeWordReceiver != null) {
            try {
                unregisterReceiver(wakeWordReceiver)
            } catch (_: Exception) {}
        }
        if (pushNotifReceiver != null) {
            try {
                unregisterReceiver(pushNotifReceiver)
            } catch (_: Exception) {}
        }
        super.onDestroy()
    }
}
