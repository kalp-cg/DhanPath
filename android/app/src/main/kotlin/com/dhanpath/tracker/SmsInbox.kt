package com.dhanpath.tracker

import android.content.Context
import android.provider.Telephony

/** Reads the SMS inbox for a sync. Live messages come through [BankSmsReceiver]. */
object SmsInbox {
    /** Messages received after [sinceMs], newest first. Needs READ_SMS. */
    fun read(context: Context, sinceMs: Long): List<Map<String, Any>> {
        val messages = mutableListOf<Map<String, Any>>()
        context.contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE),
            "${Telephony.Sms.DATE} > ?",
            arrayOf(sinceMs.toString()),
            "${Telephony.Sms.DATE} DESC"
        )?.use { rows ->
            while (rows.moveToNext()) {
                val sender = rows.getString(0) ?: continue
                val body = rows.getString(1) ?: continue
                messages.add(mapOf("sender" to sender, "body" to body, "date" to rows.getLong(2)))
            }
        }
        return messages
    }
}
