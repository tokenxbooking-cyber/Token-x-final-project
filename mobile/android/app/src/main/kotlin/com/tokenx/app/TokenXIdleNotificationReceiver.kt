package com.tokenx.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Fires when a user has not opened TokenX for a configured idle window and
 * posts a light-hearted reminder strictly to the OS notification bar.
 */
class TokenXIdleNotificationReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        TokenXNotificationHelper.postNextFunnyIdleNotification(context)
    }
}
