package com.dhanpath.tracker

import android.app.Notification
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

class PushNotificationInterceptorService : NotificationListenerService() {

    companion object {
        private const val TAG = "PushInterceptor"
        const val ACTION_NOTIFICATION_RECEIVED = "com.dhanpath.tracker.PUSH_NOTIFICATION_RECEIVED"
        private const val PREFS_NAME = "dhanpath_push_storage"
        private const val KEY_PENDING_NOTIFS = "pending_notifications"
        private val queueLock = Any()

        @Volatile
        var instance: PushNotificationInterceptorService? = null

        // In-memory buffer of recent financial notifications (last 25) for diagnostics
        val recentInterceptedNotifications = mutableListOf<Map<String, Any>>()

        // Allowlist: only payment and bank apps may become transactions. Any
        // other app can post "Rs 5,000 credited" without money moving.
        // Keep in sync with lib/core/trusted_payment_apps.dart (a Dart test
        // compares the two lists).
        private val TRUSTED_PACKAGES = setOf(
            "com.google.android.apps.nbu.paisa.user",
            "com.phonepe.app",
            "net.one97.paytm",
            "in.org.npci.upiapp",
            "com.dreamplug.androidapp",
            "com.mobikwik_new",
            "com.freecharge.android",
            "com.fampay.in",
            "com.naviapp",
            "money.super.payments",
            "com.epifi.paisa",
            "money.jupiter",
            "indwin.c3.shareapp",
            "com.enstage.wibmo.hdfc",
            "com.sbi.lotusintouch",
            "com.sbi.SBIFreedomPlus",
            "com.sbi.upi",
            "com.snapwork.hdfc",
            "com.csam.icici.bank.imobile",
            "com.axis.mobile",
            "com.msf.kbank.mobile",
            "com.bankofbaroda.mconnect",
            "com.canarabank.mobility",
            "com.idfcfirstbank.optimus"
        )
        private val TRUSTED_PREFIXES = listOf("com.navi.", "com.sbi.")

        fun isTrustedPackage(pkg: String): Boolean =
            pkg in TRUSTED_PACKAGES || TRUSTED_PREFIXES.any { pkg.startsWith(it) }

        fun isPermissionGranted(context: Context): Boolean {
            val enabledListeners = Settings.Secure.getString(
                context.contentResolver,
                "enabled_notification_listeners"
            ) ?: return false
            val myPackage = context.packageName
            return enabledListeners.split(":").any {
                it.contains(myPackage)
            }
        }

        /** Cheap native pre-filter; the Dart parser makes the final decision. */
        fun isFinancialNotification(pkg: String, title: String, text: String, subText: String): Boolean {
            if (!isTrustedPackage(pkg)) return false
            val lower = "$title $text $subText".lowercase()
            return lower.contains("₹") || lower.contains("rs") ||
                lower.contains("inr") || lower.contains("rupee")
        }

        /** Title and text, read as CharSequence: styled titles are Spannable and getString() returns null for them. */
        fun readContent(sbn: StatusBarNotification): Triple<String, String, String>? {
            val n = sbn.notification ?: return null
            // A group summary repeats its children; reading it double-counts.
            if ((n.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return null
            val extras = n.extras ?: return null
            val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
            val big = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
            val text = if (!big.isNullOrBlank()) big
                else extras.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: ""
            val subText = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString() ?: ""
            return Triple(title, text, subText)
        }

        fun enqueuePendingNotification(context: Context, item: Map<String, Any>) {
            synchronized(queueLock) {
                try {
                    val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    val raw = prefs.getString(KEY_PENDING_NOTIFS, "[]") ?: "[]"
                    val array = JSONArray(raw)
                    val obj = JSONObject()
                    item.forEach { (k, v) -> obj.put(k, v) }
                    array.put(obj)
                    prefs.edit().putString(KEY_PENDING_NOTIFS, array.toString()).commit()
                    Log.i(TAG, "Persisted notification to SharedPreferences. Total in queue: ${array.length()}")
                } catch (e: Exception) {
                    Log.e(TAG, "Error persisting notification to SharedPreferences: ${e.message}")
                }
            }
        }

        fun drainPendingNotifications(context: Context): List<Map<String, Any>> {
            val result = mutableListOf<Map<String, Any>>()
            synchronized(queueLock) {
                try {
                    val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    val raw = prefs.getString(KEY_PENDING_NOTIFS, "[]") ?: "[]"
                    val array = JSONArray(raw)
                    for (i in 0 until array.length()) {
                        val obj = array.getJSONObject(i)
                        val map = mutableMapOf<String, Any>()
                        val keys = obj.keys()
                        while (keys.hasNext()) {
                            val key = keys.next()
                            map[key] = obj.get(key)
                        }
                        result.add(map)
                    }
                    // Clear drained items synchronously under lock
                    prefs.edit().remove(KEY_PENDING_NOTIFS).commit()
                    Log.i(TAG, "Drained ${result.size} pending notifications from SharedPreferences")
                } catch (e: Exception) {
                    Log.e(TAG, "Error draining pending notifications: ${e.message}")
                }
            }
            return result
        }

        fun getActiveBankingNotifications(): List<Map<String, Any>> {
            val service = instance ?: return emptyList()
            val result = mutableListOf<Map<String, Any>>()
            try {
                val active = service.activeNotifications ?: return emptyList()
                for (sbn in active) {
                    val pkg = sbn.packageName ?: continue
                    val (title, text, subText) = readContent(sbn) ?: continue

                    if (isFinancialNotification(pkg, title, text, subText)) {
                        result.add(mapOf(
                            "package" to pkg,
                            "title" to title,
                            "text" to text,
                            "subText" to subText,
                            "postTime" to sbn.postTime
                        ))
                    }
                }
            } catch (e: Exception) {
                Log.e(TAG, "Error querying active notifications: ${e.message}")
            }
            return result
        }

        fun addDiagnosticLog(item: Map<String, Any>) {
            synchronized(recentInterceptedNotifications) {
                if (recentInterceptedNotifications.size >= 25) {
                    recentInterceptedNotifications.removeAt(0)
                }
                recentInterceptedNotifications.add(item)
            }
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var backgroundEngine: FlutterEngine? = null
    private var backgroundTimeoutRunnable: Runnable? = null
    private var rerunBackgroundDrain = false

    private fun scheduleBackgroundDrain() {
        mainHandler.post {
            if (backgroundEngine != null) {
                rerunBackgroundDrain = true
                return@post
            }
            startBackgroundEngine()
        }
    }

    private fun startBackgroundEngine() {
        val appCtx = applicationContext
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(appCtx)
            loader.ensureInitializationComplete(appCtx, null)

            val engine = FlutterEngine(appCtx)
            backgroundEngine = engine

            MethodChannel(engine.dartExecutor.binaryMessenger, MainActivity.PUSH_NOTIF_CHANNEL)
                .setMethodCallHandler { call, result ->
                    when (call.method) {
                        "drainPendingNotifications" -> {
                            result.success(drainPendingNotifications(appCtx))
                        }
                        "isPermissionGranted" -> {
                            result.success(isPermissionGranted(appCtx))
                        }
                        "syncActiveNotifications" -> {
                            result.success(getActiveBankingNotifications())
                        }
                        "finishBackgroundPushSync" -> {
                            result.success(true)
                            destroyBackgroundEngineAndMaybeRerun()
                        }
                        else -> result.notImplemented()
                    }
                }

            val timeout = Runnable {
                Log.w(TAG, "Background push sync timed out; cleaning up engine")
                destroyBackgroundEngineAndMaybeRerun()
            }
            backgroundTimeoutRunnable = timeout
            mainHandler.postDelayed(timeout, 25000L)

            val entrypoint = DartExecutor.DartEntrypoint(
                loader.findAppBundlePath(),
                "backgroundPushEntrypoint"
            )
            engine.dartExecutor.executeDartEntrypoint(entrypoint)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to run background push engine: ${e.message}")
            destroyBackgroundEngineAndMaybeRerun()
        }
    }

    private fun destroyBackgroundEngineAndMaybeRerun() {
        backgroundTimeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        backgroundTimeoutRunnable = null

        val engine = backgroundEngine
        backgroundEngine = null
        if (engine != null) {
            try {
                engine.destroy()
            } catch (e: Exception) {
                Log.e(TAG, "Error destroying background engine: ${e.message}")
            }
        }

        if (rerunBackgroundDrain) {
            rerunBackgroundDrain = false
            startBackgroundEngine()
        }
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        instance = this
        Log.i(TAG, "PushNotificationInterceptorService connected & ready")
    }

    override fun onListenerDisconnected() {
        instance = null
        super.onListenerDisconnected()
        Log.i(TAG, "PushNotificationInterceptorService disconnected")
    }

    override fun onDestroy() {
        mainHandler.post {
            rerunBackgroundDrain = false
            destroyBackgroundEngineAndMaybeRerun()
        }
        super.onDestroy()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        super.onNotificationPosted(sbn)
        if (sbn == null) return

        val pkg = sbn.packageName ?: return
        val (title, text, subText) = readContent(sbn) ?: return

        if (!isFinancialNotification(pkg, title, text, subText)) return

        // Never log notification content in release: it holds amounts and payees.
        if ((applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0) {
            Log.d(TAG, "Intercepted financial push from $pkg")
        }

        val itemData = mapOf(
            "package" to pkg,
            "title" to title,
            "text" to text,
            "subText" to subText,
            "postTime" to sbn.postTime
        )

        // 1. In-memory diagnostic log
        addDiagnosticLog(itemData)

        // 2. Persist to offline SharedPreferences queue (guaranteed delivery even if app killed)
        enqueuePendingNotification(applicationContext, itemData)

        if (MainActivity.isUiForeground) {
            // 3a. App UI is visible: deliver immediately to foreground channel
            val intent = Intent(ACTION_NOTIFICATION_RECEIVED).apply {
                setPackage(packageName)
                putExtra("package", pkg)
                putExtra("title", title)
                putExtra("text", text)
                putExtra("subText", subText)
                putExtra("postTime", sbn.postTime)
            }
            sendBroadcast(intent)
        } else {
            // 3b. App is backgrounded or closed: wake headless Dart isolate right now
            // so the transaction is saved and DhanPath posts its notification panel alert immediately.
            scheduleBackgroundDrain()
        }
    }
}
