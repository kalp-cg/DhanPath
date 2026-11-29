package com.dhanpath.tracker

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log
import androidx.core.app.NotificationCompat

/**
 * Posts the user-enabled quick voice-entry notification.
 *
 * Battery & Stability Architecture:
 * Speech recognition starts only after the user taps the notification action.
 * The foreground service exists only long enough to post the notification.
 */
class GeneralWakeWordService : Service() {

    companion object {
        const val CHANNEL_ID = "dhanpath_general_voice"
        const val NOTIFICATION_ID = 2049
        const val ACTION_WAKE_WORD_DETECTED = "com.dhanpath.tracker.WAKE_WORD_DETECTED"

        var isRunning = false
            private set
    }

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        try {
            val notification = buildForegroundNotification("Tap to record an expense")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SHORT_SERVICE)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            isRunning = false
            stopForeground(STOP_FOREGROUND_DETACH)
            Log.d("GeneralWakeWordService", "Quick voice-entry notification posted")

            if (intent?.getBooleanExtra("test_trigger", false) == true) {
                onWakeWordTriggered(intent.getStringExtra("initial_voice_query") ?: "")
            }
        } catch (e: Exception) {
            Log.e("GeneralWakeWordService", "Failed to post voice-entry notification: ${e.message}")
            isRunning = false
        } finally {
            stopSelf(startId)
        }
        return START_NOT_STICKY
    }

    /**
     * Called when assistant trigger or notification action is confirmed.
     * Triggers distinct haptic tick and brings up DhanPath Voice HUD.
     */
    fun onWakeWordTriggered(initialQuery: String = "") {
        triggerHaptic()

        // Broadcast intent to Flutter
        val broadcastIntent = Intent(ACTION_WAKE_WORD_DETECTED).apply {
            setPackage(packageName)
            if (initialQuery.isNotEmpty()) {
                putExtra("initial_voice_query", initialQuery)
            }
        }
        sendBroadcast(broadcastIntent)

        // Launch DhanPath to foreground with Voice Sheet flag
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("trigger_voice_ai", true)
            if (initialQuery.isNotEmpty()) {
                putExtra("initial_voice_query", initialQuery)
            }
        }
        if (launchIntent != null) {
            startActivity(launchIntent)
        }
    }

    private fun triggerHaptic() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vibratorManager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                vibratorManager?.defaultVibrator?.vibrate(
                    VibrationEffect.createWaveform(longArrayOf(0, 40, 60, 50), -1)
                )
            } else {
                @Suppress("DEPRECATION")
                val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator?.vibrate(
                        VibrationEffect.createWaveform(longArrayOf(0, 40, 60, 50), -1)
                    )
                } else {
                    @Suppress("DEPRECATION")
                    vibrator?.vibrate(100)
                }
            }
        } catch (_: Exception) {}
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "DhanPath Voice Assistant",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Quick expense action and assistant presence in notification shade"
                setShowBadge(false)
            }
            val manager = getSystemService(NotificationManager::class.java)
            manager?.createNotificationChannel(channel)
        }
    }

    private fun buildForegroundNotification(contentText: String): Notification {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val mainPendingIntent = PendingIntent.getActivity(
            this,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        // Action 1: Instant Speak Action button
        val speakIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("trigger_voice_ai", true)
        }
        val speakPendingIntent = PendingIntent.getActivity(
            this,
            101,
            speakIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        // Action 2: Stop Service Action button
        val stopIntent = Intent(this, GeneralVoiceNotificationReceiver::class.java).apply {
            action = GeneralVoiceNotificationReceiver.ACTION_STOP
        }
        val stopPendingIntent = PendingIntent.getBroadcast(
            this,
            102,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("DhanPath · Quick voice entry")
            .setContentText(contentText)
            .setSmallIcon(R.drawable.ic_stat_notify)
            .setContentIntent(mainPendingIntent)
            .addAction(android.R.drawable.ic_btn_speak_now, "Speak expense", speakPendingIntent)
            .addAction(0, "Turn Off", stopPendingIntent)
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .build()
    }

    override fun onDestroy() {
        isRunning = false
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
