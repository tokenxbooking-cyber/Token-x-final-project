package com.tokenx.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Re-schedules inactivity notification bar reminders after device reboot or
 * app package replacement so background re-engagement survives restarts.
 */
class TokenXBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action == Intent.ACTION_BOOT_COMPLETED || action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            TokenXNotificationHelper.ensureRescheduledOnBoot(context)
        }
    }
}
