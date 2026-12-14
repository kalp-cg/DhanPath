package com.dhanpath.tracker

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.provider.Telephony
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Live bank SMS. goAsync() keeps Android from freezing or killing the process
 * until the transaction is saved and its alert is posted.
 */
class BankSmsReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return

        // A long SMS arrives in parts; one broadcast can only hold one message
        // per sender.
        val messages = parts.filterNotNull()
            .filter { !it.originatingAddress.isNullOrBlank() }
            .groupBy { it.originatingAddress!! }
            .map { (sender, p) ->
                mapOf<String, Any>(
                    "kind" to "sms",
                    "sender" to sender,
                    "body" to p.joinToString("") { it.messageBody ?: "" },
                    "postTime" to p.minOf { it.timestampMillis }
                )
            }
            .filter { isWorthReading(it["sender"] as String, it["body"] as String) }
        if (messages.isEmpty()) return

        val pending = goAsync()
        val finished = AtomicBoolean(false)
        val finish = { if (finished.compareAndSet(false, true)) pending.finish() }
        // Android kills a receiver that runs over 10 s. The item is already on
        // disk, so finishing early loses nothing.
        Handler(Looper.getMainLooper()).postDelayed(finish, 9_000L)

        var left = messages.size
        messages.forEach { message ->
            BackgroundIngest.submit(context, message) { if (--left == 0) finish() }
        }
    }

    companion object {
        private val PERSONAL = Regex("""^\+?\d{10,13}$""")

        /**
         * Cheap check before starting an engine: personal chats and texts with
         * no digits can never be a bank transaction. Dart makes the decision.
         */
        fun isWorthReading(sender: String, body: String): Boolean =
            !PERSONAL.matches(sender.replace(Regex("[\\s-]"), "")) && body.any { it.isDigit() }
    }
}
