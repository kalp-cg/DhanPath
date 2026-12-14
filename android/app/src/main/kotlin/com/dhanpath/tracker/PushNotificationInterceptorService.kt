package com.dhanpath.tracker

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.pm.ApplicationInfo
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log

class PushNotificationInterceptorService : NotificationListenerService() {

    companion object {
        private const val TAG = "PushInterceptor"
        private const val PREFS_NAME = "dhanpath_listener"
        private const val KEY_LAST_SEEN = "last_seen_post_time"
        const val ACTION_NOTIFICATION_RECEIVED = "com.dhanpath.tracker.PUSH_NOTIFICATION_RECEIVED"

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

        /** Asks Android to bind the listener again if access is on but it is not running. */
        fun rebindIfNeeded(context: Context) {
            if (instance != null || !isPermissionGranted(context)) return
            try {
                requestRebind(ComponentName(context, PushNotificationInterceptorService::class.java))
            } catch (e: Exception) {
                Log.w(TAG, "Rebind request failed: ${e.message}")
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

    override fun onListenerConnected() {
        super.onListenerConnected()
        instance = this
        Log.i(TAG, "PushNotificationInterceptorService connected & ready")
        catchUp()
    }

    /** Reads payment alerts that arrived while Android had this service unbound. */
    private fun catchUp() {
        try {
            val lastSeen = prefs().getLong(KEY_LAST_SEEN, 0L)
            activeNotifications.orEmpty()
                .filter { it.postTime > lastSeen }
                .sortedBy { it.postTime }
                .forEach(::capture)
        } catch (e: Exception) {
            Log.e(TAG, "Catch-up failed: ${e.message}")
        }
    }

    private fun prefs() = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    override fun onListenerDisconnected() {
        instance = null
        super.onListenerDisconnected()
        Log.i(TAG, "PushNotificationInterceptorService disconnected")
        // Some phones unbind the listener to save battery and never bind it
        // again, which silently ends UPI capture until a reboot.
        rebindIfNeeded(applicationContext)
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        super.onNotificationPosted(sbn)
        if (sbn != null) capture(sbn)
    }

    private fun capture(sbn: StatusBarNotification) {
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

        // 2. Saved to disk, then processed by the open app or a headless engine
        BackgroundIngest.submit(applicationContext, itemData)
        prefs().edit().putLong(KEY_LAST_SEEN, sbn.postTime).apply()
    }
}
