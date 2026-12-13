package com.dhanpath.tracker

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.view.WindowManager
import androidx.activity.enableEdgeToEdge
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import org.xml.sax.Attributes
import org.xml.sax.helpers.DefaultHandler
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.util.Locale
import java.util.zip.ZipInputStream
import javax.xml.parsers.SAXParserFactory
import kotlin.math.sqrt

class MainActivity : FlutterFragmentActivity() {

    companion object {
        const val GENERAL_VOICE_CHANNEL = "com.dhanpath.tracker/general_voice"
        const val PUSH_NOTIF_CHANNEL = "com.dhanpath.tracker/push_notifications"
        const val DEEP_LINK_CHANNEL = "com.dhanpath.tracker/deep_link"
        const val WIDGETS_CHANNEL = "com.dhanpath.tracker/widgets"
        /** Launcher shortcut action (shortcut intents cannot carry booleans). */
        const val ACTION_SPEAK_EXPENSE = "com.dhanpath.tracker.SPEAK_EXPENSE"
        const val ACTION_ADD_TRANSACTION = "com.dhanpath.tracker.action.ADD_TRANSACTION"

        @Volatile
        var isUiForeground: Boolean = false

        fun wantsVoice(intent: Intent?): Boolean =
            intent != null && (intent.getBooleanExtra("trigger_voice_ai", false) ||
                intent.action == ACTION_SPEAK_EXPENSE)

        fun extractDeepLink(intent: Intent?): String? {
            if (intent == null) return null
            val data = intent.data
            if (data != null && data.scheme == "dhanpath") {
                return data.toString()
            }
            if (intent.action == ACTION_ADD_TRANSACTION) {
                return "dhanpath://add"
            }
            return null
        }
    }

    private var generalVoiceChannel: MethodChannel? = null
    private var pushNotifChannel: MethodChannel? = null
    private var deepLinkChannel: MethodChannel? = null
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

    override fun onResume() {
        super.onResume()
        isUiForeground = true
        PushNotificationInterceptorService.rebindIfNeeded(applicationContext)
    }

    override fun onPause() {
        isUiForeground = false
        super.onPause()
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
        // A new engine: nothing claimed by an earlier one will be finished.
        BackgroundIngest.release(BackgroundIngest.OWNER_UI)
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
                        result.success(BackgroundIngest.claim(this@MainActivity, BackgroundIngest.OWNER_UI))
                    }
                    "ackPendingNotifications" -> {
                        BackgroundIngest.ack(this@MainActivity, call.arguments<List<String>>() ?: emptyList())
                        result.success(true)
                    }
                    "clearPendingNotifications" -> {
                        BackgroundIngest.clear(this@MainActivity)
                        result.success(true)
                    }
                    "getDiagnosticLogs" -> {
                        val logs = synchronized(PushNotificationInterceptorService.recentInterceptedNotifications) {
                            ArrayList(PushNotificationInterceptorService.recentInterceptedNotifications)
                        }
                        result.success(logs)
                    }
                    "readSmsInbox" -> {
                        val since = call.argument<Number>("sinceMs")?.toLong() ?: 0L
                        // Off the main thread: an inbox can hold thousands of messages.
                        Thread {
                            val outcome = runCatching { SmsInbox.read(applicationContext, since) }
                            runOnUiThread {
                                outcome.fold(
                                    { result.success(it) },
                                    { result.error("SMS_READ_FAILED", it.message, null) }
                                )
                            }
                        }.start()
                    }
                    "getDeliveryStatus" -> result.success(DeliveryStatus.read(this@MainActivity))
                    "openNotificationSettings" -> {
                        DeliveryStatus.openNotificationSettings(this@MainActivity)
                        result.success(true)
                    }
                    "openAutostartSettings" -> {
                        DeliveryStatus.openAutostartSettings(this@MainActivity)
                        result.success(true)
                    }
                    "isBatteryOptimizationIgnored" -> {
                        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
                        val ignored = pm?.isIgnoringBatteryOptimizations(packageName) ?: true
                        result.success(ignored)
                    }
                    "openAppBatterySettings" -> {
                        try {
                            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = Uri.fromParts("package", packageName, null)
                                flags = Intent.FLAG_ACTIVITY_NEW_TASK
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }

        // Listen for real-time push notification broadcast
        val notifFilter = IntentFilter(PushNotificationInterceptorService.ACTION_NOTIFICATION_RECEIVED)
        pushNotifReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                // The item itself waits in BackgroundIngest; Dart collects it.
                pushNotifChannel?.invokeMethod("onNotificationReceived", null)
            }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(pushNotifReceiver, notifFilter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(pushNotifReceiver, notifFilter)
        }

        // ── 3. XLSX Reader Channel (ZipInputStream + SAXParser) ──
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.dhanpath.tracker/statement_xlsx")
            .setMethodCallHandler { call, result ->
                if (call.method == "extractXlsxRows") {
                    val path = call.argument<String>("filePath")
                    if (path.isNullOrEmpty()) {
                        result.error("INVALID_ARGS", "Missing filePath", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            val rows = parseXlsxFileNative(path)
                            runOnUiThread { result.success(rows) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("XLSX_ERROR", e.message, null) }
                        }
                    }.start()
                } else {
                    result.notImplemented()
                }
            }

        // ── 4. Receipt Image Downscaler Channel ──
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.dhanpath.tracker/receipts")
            .setMethodCallHandler { call, result ->
                if (call.method == "downscaleImage") {
                    val src = call.argument<String>("sourcePath")
                    val dst = call.argument<String>("destPath")
                    val maxDim = call.argument<Int>("maxDimension") ?: 1600
                    if (src.isNullOrEmpty() || dst.isNullOrEmpty()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    Thread {
                        val ok = downscaleBitmapNative(src, dst, maxDim)
                        runOnUiThread { result.success(ok) }
                    }.start()
                } else {
                    result.notImplemented()
                }
            }

        // ── 5. Shake-to-Hide Accelerometer EventChannel ──
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.dhanpath.tracker/shake_events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                private var sensorManager: SensorManager? = null
                private var listener: SensorEventListener? = null
                private var lastShakeMs = 0L

                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    val sm = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
                    val accel = sm?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
                    if (sm == null || accel == null || events == null) return

                    sensorManager = sm
                    listener = object : SensorEventListener {
                        override fun onSensorChanged(event: SensorEvent) {
                            val gX = event.values[0] / SensorManager.GRAVITY_EARTH
                            val gY = event.values[1] / SensorManager.GRAVITY_EARTH
                            val gZ = event.values[2] / SensorManager.GRAVITY_EARTH
                            val gForce = sqrt((gX * gX + gY * gY + gZ * gZ).toDouble())
                            if (gForce > 2.35) {
                                val now = System.currentTimeMillis()
                                if (now - lastShakeMs > 1200) {
                                    lastShakeMs = now
                                    events.success(true)
                                }
                            }
                        }

                        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
                    }
                    sm.registerListener(listener, accel, SensorManager.SENSOR_DELAY_UI)
                }

                override fun onCancel(arguments: Any?) {
                    listener?.let { sensorManager?.unregisterListener(it) }
                    listener = null
                    sensorManager = null
                }
            })

        // ── 6. Deep Link & QS Tile / Widget Add Channel ──
        deepLinkChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DEEP_LINK_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "getInitialDeepLink") {
                    val url = extractDeepLink(intent)
                    if (url != null) {
                        intent?.data = null
                        if (intent?.action == ACTION_ADD_TRANSACTION) {
                            intent?.action = Intent.ACTION_MAIN
                        }
                    }
                    result.success(url)
                } else {
                    result.notImplemented()
                }
            }
        }

        // ── 7. Khadi Home Screen Widgets Refresh Channel ──
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGETS_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "refreshWidgets") {
                    DhanPathWidgetUpdater.updateAll(this@MainActivity)
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun downscaleBitmapNative(src: String, dst: String, maxDim: Int): Boolean {
        return try {
            val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(src, opts)
            if (opts.outWidth <= 0 || opts.outHeight <= 0) return false
            var sample = 1
            while (opts.outWidth / sample > maxDim * 2 || opts.outHeight / sample > maxDim * 2) {
                sample *= 2
            }
            val decodeOpts = BitmapFactory.Options().apply { inSampleSize = sample }
            val decoded = BitmapFactory.decodeFile(src, decodeOpts) ?: return false
            val w = decoded.width
            val h = decoded.height
            val scale = minOf(1.0, maxDim.toDouble() / maxOf(w, h))
            val outBmp = if (scale < 1.0) {
                Bitmap.createScaledBitmap(decoded, (w * scale).toInt().coerceAtLeast(1), (h * scale).toInt().coerceAtLeast(1), true)
            } else {
                decoded
            }
            File(dst).parentFile?.mkdirs()
            FileOutputStream(dst).use { out ->
                outBmp.compress(Bitmap.CompressFormat.JPEG, 82, out)
            }
            if (outBmp != decoded) decoded.recycle()
            outBmp.recycle()
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun parseXlsxFileNative(filePath: String): List<List<String>> {
        val sharedStrings = mutableListOf<String>()
        var sheetXmlBytes: ByteArray? = null
        var sharedStringsBytes: ByteArray? = null

        ZipInputStream(FileInputStream(filePath)).use { zip ->
            var entry = zip.nextEntry
            while (entry != null) {
                val name = entry.name.lowercase()
                if (name == "xl/sharedstrings.xml") {
                    sharedStringsBytes = zip.readBytes()
                } else if (name == "xl/worksheets/sheet1.xml" || (sheetXmlBytes == null && name.startsWith("xl/worksheets/sheet") && name.endsWith(".xml"))) {
                    sheetXmlBytes = zip.readBytes()
                }
                zip.closeEntry()
                entry = zip.nextEntry
            }
        }

        val factory = SAXParserFactory.newInstance().apply {
            isNamespaceAware = true
        }

        sharedStringsBytes?.let { bytes ->
            val currentText = StringBuilder()
            var inSi = false
            factory.newSAXParser().parse(bytes.inputStream(), object : DefaultHandler() {
                override fun startElement(uri: String?, localName: String?, qName: String?, attributes: Attributes?) {
                    val tag = localName?.takeIf { it.isNotEmpty() } ?: qName ?: ""
                    if (tag == "si") {
                        inSi = true
                        currentText.setLength(0)
                    }
                }
                override fun characters(ch: CharArray, start: Int, length: Int) {
                    if (inSi) currentText.append(ch, start, length)
                }
                override fun endElement(uri: String?, localName: String?, qName: String?) {
                    val tag = localName?.takeIf { it.isNotEmpty() } ?: qName ?: ""
                    if (tag == "si") {
                        sharedStrings.add(currentText.toString())
                        inSi = false
                    }
                }
            })
        }

        val rows = mutableListOf<List<String>>()
        val targetSheet = sheetXmlBytes ?: return rows
        var currentRow = mutableListOf<String>()
        var cellType = ""
        var cellRef = ""
        var readingVal = false
        val valueBuf = StringBuilder()

        fun colIndexFromRef(ref: String): Int {
            var col = 0
            for (c in ref) {
                if (c in 'A'..'Z') col = col * 26 + (c - 'A' + 1)
                else if (c in 'a'..'z') col = col * 26 + (c - 'a' + 1)
                else break
            }
            return (col - 1).coerceAtLeast(0)
        }

        factory.newSAXParser().parse(targetSheet.inputStream(), object : DefaultHandler() {
            override fun startElement(uri: String?, localName: String?, qName: String?, attributes: Attributes?) {
                val tag = localName?.takeIf { it.isNotEmpty() } ?: qName ?: ""
                when (tag) {
                    "row" -> currentRow = mutableListOf()
                    "c" -> {
                        cellType = attributes?.getValue("t") ?: ""
                        cellRef = attributes?.getValue("r") ?: ""
                    }
                    "v", "t" -> {
                        readingVal = true
                        valueBuf.setLength(0)
                    }
                }
            }
            override fun characters(ch: CharArray, start: Int, length: Int) {
                if (readingVal) valueBuf.append(ch, start, length)
            }
            override fun endElement(uri: String?, localName: String?, qName: String?) {
                val tag = localName?.takeIf { it.isNotEmpty() } ?: qName ?: ""
                when (tag) {
                    "v", "t" -> readingVal = false
                    "c" -> {
                        val rawVal = valueBuf.toString()
                        val resolved = if (cellType == "s") {
                            val idx = rawVal.toIntOrNull()
                            if (idx != null && idx in sharedStrings.indices) sharedStrings[idx] else rawVal
                        } else rawVal
                        val targetIdx = if (cellRef.isNotEmpty()) colIndexFromRef(cellRef) else currentRow.size
                        while (currentRow.size < targetIdx) currentRow.add("")
                        if (targetIdx < currentRow.size) currentRow[targetIdx] = resolved
                        else currentRow.add(resolved)
                        valueBuf.setLength(0)
                    }
                    "row" -> {
                        if (currentRow.any { it.isNotBlank() }) rows.add(currentRow)
                    }
                }
            }
        })
        return rows
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (wantsVoice(intent)) {
            val query = intent.getStringExtra("initial_voice_query")
            val args = if (!query.isNullOrEmpty()) mapOf("initialQuery" to query) else null
            generalVoiceChannel?.invokeMethod("onWakeWordDetected", args)
            return
        }
        val url = extractDeepLink(intent)
        if (url != null) {
            intent.data = null
            if (intent.action == ACTION_ADD_TRANSACTION) {
                intent.action = Intent.ACTION_MAIN
            }
            deepLinkChannel?.invokeMethod("onDeepLink", url)
        }
    }

    override fun onDestroy() {
        isUiForeground = false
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
