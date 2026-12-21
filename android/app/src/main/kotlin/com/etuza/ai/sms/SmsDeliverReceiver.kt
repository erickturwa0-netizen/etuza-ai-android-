package com.etuza.ai.sms

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony

class SmsDeliverReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_DELIVER_ACTION) return
        val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent)
        if (messages.isEmpty()) return
        val sender = messages.firstOrNull()?.originatingAddress ?: return
        val body = messages.joinToString(separator = "") { it.messageBody.orEmpty() }
        val timestamp = messages.minOfOrNull { it.timestampMillis } ?: System.currentTimeMillis()
        SmsMessageStore(context.applicationContext).use { store ->
            store.insert(sender, body, timestamp, incoming = true)
        }
    }
}

/**
 * MMS delivery is deliberately not implemented yet. This receiver is registered
 * only as a role-eligibility placeholder; do not claim MMS support until parsing,
 * storage, download and display have been implemented and tested.
 */
class MmsDeliverReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // Intentionally no-op. The SMS assistant must disclose that MMS is not
        // supported in this foundation build.
    }
}
