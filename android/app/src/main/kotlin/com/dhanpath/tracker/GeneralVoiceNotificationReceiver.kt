package com.dhanpath.tracker

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.app.NotificationManager

class GeneralVoiceNotificationReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_STOP) return

        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        manager?.cancel(GeneralWakeWordService.NOTIFICATION_ID)
        context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .edit()
            .putBoolean("flutter.general_voice_enabled", false)
            .apply()
    }

    companion object {
        const val ACTION_STOP = "com.dhanpath.tracker.STOP_VOICE_NOTIFICATION"
    }
}
