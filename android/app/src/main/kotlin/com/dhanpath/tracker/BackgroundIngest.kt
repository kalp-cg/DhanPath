package com.dhanpath.tracker

import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/**
 * One path for everything that can become a transaction while nobody is
 * looking: bank SMS ([BankSmsReceiver]) and payment-app alerts
 * ([PushNotificationInterceptorService]).
 *
 * An item is written to disk first and deleted only after Dart says it was
 * handled, so a killed process loses nothing. Delivery is at-least-once; the
 * Dart side drops duplicates.
 */
object BackgroundIngest {
    private const val TAG = "BackgroundIngest"
    private const val PREFS_NAME = "dhanpath_push_storage"
    private const val KEY_PENDING = "pending_notifications"
    private const val KEY_ID = "id"
    private const val KEY_ATTEMPTS = "attempts"
    private const val MAX_ATTEMPTS = 5
    private const val MAX_QUEUE = 500
    private const val ENGINE_TIMEOUT_MS = 25_000L

    const val OWNER_UI = "ui"
    private const val OWNER_BACKGROUND = "background"

    private val lock = Any()
    /** Item id -> engine working on it. In memory only: a new process starts clean. */
    private val claimed = mutableMapOf<String, String>()

    private val mainHandler = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var timeout: Runnable? = null
    private var rerun = false
    private val onDone = mutableListOf<() -> Unit>()

    /**
     * Stores [item] and gets it processed now: by the open app, or by a
     * headless engine. [done] runs once, on the main thread, when no more
     * work is pending.
     */
    fun submit(context: Context, item: Map<String, Any>, done: () -> Unit = {}) {
        val app = context.applicationContext
        enqueue(app, item)
        if (MainActivity.isUiForeground) {
            app.sendBroadcast(
                Intent(PushNotificationInterceptorService.ACTION_NOTIFICATION_RECEIVED)
                    .setPackage(app.packageName)
            )
            done()
            return
        }
        mainHandler.post {
            onDone.add(done)
            if (engine != null) rerun = true else startEngine(app)
        }
    }

    // ── Queue ──

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    private fun read(context: Context): List<JSONObject> = try {
        val array = JSONArray(prefs(context).getString(KEY_PENDING, "[]") ?: "[]")
        (0 until array.length()).map { i ->
            // Items queued by versions before 2.1 have no id.
            array.getJSONObject(i).apply { if (!has(KEY_ID)) put(KEY_ID, UUID.randomUUID().toString()) }
        }
    } catch (e: Exception) {
        Log.e(TAG, "Unreadable queue: ${e.message}")
        emptyList()
    }

    private fun write(context: Context, items: List<JSONObject>) {
        // commit, not apply: the process may be frozen right after this.
        prefs(context).edit().putString(KEY_PENDING, JSONArray(items).toString()).commit()
    }

    private fun enqueue(context: Context, item: Map<String, Any>) = synchronized(lock) {
        val obj = JSONObject(item).put(KEY_ID, UUID.randomUUID().toString()).put(KEY_ATTEMPTS, 0)
        write(context, (read(context) + obj).takeLast(MAX_QUEUE))
    }

    /** Hands every unclaimed item to [owner]; they stay on disk until [ack]. */
    fun claim(context: Context, owner: String): List<Map<String, Any>> = synchronized(lock) {
        val items = read(context)
        val result = mutableListOf<Map<String, Any>>()
        val kept = mutableListOf<JSONObject>()
        for (obj in items) {
            val id = obj.getString(KEY_ID)
            if (id in claimed) { kept.add(obj); continue }
            val attempts = obj.optInt(KEY_ATTEMPTS) + 1
            // An item that killed the engine every time must not block the rest.
            if (attempts > MAX_ATTEMPTS) continue
            obj.put(KEY_ATTEMPTS, attempts)
            kept.add(obj)
            claimed[id] = owner
            result.add(obj.keys().asSequence().associateWith { obj.get(it) })
        }
        write(context, kept)
        result
    }

    fun ack(context: Context, ids: Collection<String>) = synchronized(lock) {
        if (ids.isEmpty()) return@synchronized
        write(context, read(context).filterNot { it.getString(KEY_ID) in ids })
        ids.forEach { claimed.remove(it) }
    }

    /** [owner] is gone: whatever it did not finish can be claimed again. */
    fun release(owner: String) = synchronized(lock) {
        claimed.values.removeAll { it == owner }
        Unit
    }

    fun clear(context: Context) = synchronized(lock) {
        prefs(context).edit().remove(KEY_PENDING).commit()
        claimed.clear()
    }

    // ── Headless engine ──

    private fun startEngine(app: Context) {
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(app)
            loader.ensureInitializationComplete(app, null)

            val started = FlutterEngine(app)
            engine = started
            MethodChannel(started.dartExecutor.binaryMessenger, MainActivity.PUSH_NOTIF_CHANNEL)
                .setMethodCallHandler { call, result ->
                    when (call.method) {
                        "drainPendingNotifications" -> result.success(claim(app, OWNER_BACKGROUND))
                        "ackPendingNotifications" -> {
                            ack(app, call.arguments<List<String>>() ?: emptyList())
                            result.success(true)
                        }
                        "finishBackgroundPushSync" -> {
                            result.success(true)
                            // Let the reply leave before the engine goes away.
                            mainHandler.post { if (engine === started) stopEngine(app) }
                        }
                        else -> result.notImplemented()
                    }
                }
            timeout = Runnable {
                Log.w(TAG, "Background processing timed out")
                stopEngine(app)
            }.also { mainHandler.postDelayed(it, ENGINE_TIMEOUT_MS) }

            started.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "backgroundPushEntrypoint")
            )
        } catch (e: Exception) {
            Log.e(TAG, "Could not start the background engine: ${e.message}")
            rerun = false
            stopEngine(app)
        }
    }

    private fun stopEngine(app: Context) {
        timeout?.let { mainHandler.removeCallbacks(it) }
        timeout = null
        try { engine?.destroy() } catch (e: Exception) { Log.e(TAG, "Engine cleanup: ${e.message}") }
        engine = null
        release(OWNER_BACKGROUND)
        if (rerun) {
            rerun = false
            startEngine(app)
            return
        }
        val waiting = onDone.toList()
        onDone.clear()
        waiting.forEach { it() }
    }
}
