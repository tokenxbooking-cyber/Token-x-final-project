package com.tokenx.app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.os.Build
import android.os.SystemClock

/**
 * Manages TokenX Android system notification bar alerts and background
 * inactivity ("funny") reminder scheduling.
 *
 * Important architectural boundary: inactivity nudges posted here stay strictly
 * in the Android OS notification bar and are never persisted to the in-app
 * notifications feed or database.
 */
object TokenXNotificationHelper {
    private const val PREFS_NAME = "tokenx_notif_prefs"
    private const val KEY_PUSH_ENABLED = "push_enabled"
    private const val KEY_APP_IN_FOREGROUND = "app_in_foreground"
    private const val KEY_LAST_ACTIVE_MS = "last_active_ms"
    private const val KEY_IDLE_STAGE = "idle_stage"
    private const val KEY_IDLE_MSG_INDEX = "idle_msg_index"

    const val CHANNEL_ALERTS_ID = "tokenx_alerts"
    private const val CHANNEL_ALERTS_NAME = "TokenX Live Alerts"
    private const val CHANNEL_ALERTS_DESC =
        "Booking confirmations, live queue turn calls, payment updates, and account alerts"

    const val CHANNEL_NUDGES_ID = "tokenx_nudges"
    private const val CHANNEL_NUDGES_NAME = "TokenX Fun Reminders"
    private const val CHANNEL_NUDGES_DESC =
        "Light-hearted reminders when you have not opened TokenX in a while"

    private const val IDLE_ALARM_REQUEST_CODE = 44019
    private const val IDLE_NOTIFICATION_ID = 900900

    private val IDLE_STAGE_DELAYS_MS = longArrayOf(
        12L * 60L * 60L * 1000L, // 12 hours of inactivity
        36L * 60L * 60L * 1000L, // +36 hours
        72L * 60L * 60L * 1000L, // +3 days
        168L * 60L * 60L * 1000L // +7 days repeating
    )

    private val FUNNY_IDLE_MESSAGES: List<Pair<String, String>> = listOf(
        "Missing your favorite barber? ✂️" to
            "Even waiting rooms miss you—mostly because you haven't booked a cut yet. Grab a TokenX slot in 5 seconds!",
        "Your token feels lonely today 🎟️" to
            "Standing in crowded queues is so 2019. Tap to book your turn from the couch instead!",
        "Doctor said take a chill pill 🩺" to
            "Skip the clinic waiting-room drama. Let TokenX hold your place while you finish your chai!",
        "Queue Check: Zero sweat 😅" to
            "Why stand like an NPC in a long line when you can track your exact token turn live?",
        "Knock knock... Who's next? 👀" to
            "It could be you—without losing half your afternoon on a plastic lobby chair. Explore nearby pros!",
        "Message from Future You ⏰" to
            "Future You says thank you for booking a TokenX slot instead of arriving 2 hours early. Just saying!",
        "Chai break > Waiting line ☕" to
            "Your time is too expensive for crowded lobbies. Check real-time wait times around you in one tap!",
        "Zero awkward eye contact 🛡️" to
            "Verified clinics, salons, and repair pros near you are open on TokenX—no waiting room staring contests required.",
        "Breaking News from the Lobby 📰" to
            "Local resident saves 45 minutes by checking live TokenX queue status before leaving home. Be that legend!",
        "Still waiting somewhere? 😬" to
            "Next time, check TokenX first! Book your slot, relax at home, and walk in only when it's your turn."
    )

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun isPushEnabled(context: Context): Boolean =
        prefs(context).getBoolean(KEY_PUSH_ENABLED, true)

    fun setPushEnabled(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(KEY_PUSH_ENABLED, enabled).apply()
        if (!enabled) {
            cancelIdleAlarm(context)
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.cancelAll()
        } else if (!prefs(context).getBoolean(KEY_APP_IN_FOREGROUND, false)) {
            scheduleNextIdleAlarm(context)
        }
    }

    fun onAppForeground(context: Context) {
        val now = System.currentTimeMillis()
        prefs(context).edit()
            .putBoolean(KEY_APP_IN_FOREGROUND, true)
            .putLong(KEY_LAST_ACTIVE_MS, now)
            .putInt(KEY_IDLE_STAGE, 0)
            .apply()
        cancelIdleAlarm(context)
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        nm?.cancel(IDLE_NOTIFICATION_ID)
    }

    fun onAppBackground(context: Context) {
        val now = System.currentTimeMillis()
        prefs(context).edit()
            .putBoolean(KEY_APP_IN_FOREGROUND, false)
            .putLong(KEY_LAST_ACTIVE_MS, now)
            .apply()
        if (isPushEnabled(context)) {
            scheduleNextIdleAlarm(context)
        }
    }

    fun ensureRescheduledOnBoot(context: Context) {
        if (!isPushEnabled(context)) return
        val p = prefs(context)
        p.edit().putBoolean(KEY_APP_IN_FOREGROUND, false).apply()
        if (p.getLong(KEY_LAST_ACTIVE_MS, 0L) <= 0L) {
            p.edit().putLong(KEY_LAST_ACTIVE_MS, System.currentTimeMillis()).apply()
        }
        scheduleNextIdleAlarm(context)
    }

    fun showAlertNotification(
        context: Context,
        id: Int,
        title: String,
        body: String
    ): Boolean {
        return showBarNotification(
            context = context,
            id = id,
            title = title,
            body = body,
            channelId = CHANNEL_ALERTS_ID,
            channelName = CHANNEL_ALERTS_NAME,
            channelDesc = CHANNEL_ALERTS_DESC,
            highPriority = true
        )
    }

    fun postNextFunnyIdleNotification(context: Context) {
        val p = prefs(context)
        if (!isPushEnabled(context)) return
        if (p.getBoolean(KEY_APP_IN_FOREGROUND, false)) return

        val lastActive = p.getLong(KEY_LAST_ACTIVE_MS, 0L)
        val stage = p.getInt(KEY_IDLE_STAGE, 0).coerceAtLeast(0)
        val minElapsed = IDLE_STAGE_DELAYS_MS[0] / 2L
        if (lastActive > 0L && (System.currentTimeMillis() - lastActive) < minElapsed) {
            scheduleNextIdleAlarm(context)
            return
        }

        val idx = p.getInt(KEY_IDLE_MSG_INDEX, -1)
        val nextIdx = (idx + 1) % FUNNY_IDLE_MESSAGES.size
        val (title, body) = FUNNY_IDLE_MESSAGES[nextIdx]

        p.edit()
            .putInt(KEY_IDLE_MSG_INDEX, nextIdx)
            .putInt(KEY_IDLE_STAGE, stage + 1)
            .apply()

        showBarNotification(
            context = context,
            id = IDLE_NOTIFICATION_ID,
            title = title,
            body = body,
            channelId = CHANNEL_NUDGES_ID,
            channelName = CHANNEL_NUDGES_NAME,
            channelDesc = CHANNEL_NUDGES_DESC,
            highPriority = false
        )

        scheduleNextIdleAlarm(context)
    }

    fun scheduleNextIdleAlarm(context: Context, delayOverrideMs: Long? = null) {
        if (!isPushEnabled(context)) return
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return

        val stage = prefs(context).getInt(KEY_IDLE_STAGE, 0).coerceAtLeast(0)
        val delayMs = delayOverrideMs ?: IDLE_STAGE_DELAYS_MS[
            stage.coerceAtMost(IDLE_STAGE_DELAYS_MS.lastIndex)
        ]

        val intent = Intent(context.applicationContext, TokenXIdleNotificationReceiver::class.java)
        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pi = PendingIntent.getBroadcast(
            context.applicationContext,
            IDLE_ALARM_REQUEST_CODE,
            intent,
            pendingFlags
        )

        val triggerAtElapsed = SystemClock.elapsedRealtime() + delayMs
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(
                    AlarmManager.ELAPSED_REALTIME_WAKEUP,
                    triggerAtElapsed,
                    pi
                )
            } else {
                alarmManager.set(
                    AlarmManager.ELAPSED_REALTIME_WAKEUP,
                    triggerAtElapsed,
                    pi
                )
            }
        } catch (_: Throwable) {
            // Never crash app lifecycle if device OEM blocks background alarms.
        }
    }

    fun cancelIdleAlarm(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val intent = Intent(context.applicationContext, TokenXIdleNotificationReceiver::class.java)
        val pendingFlags = PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        val existing = PendingIntent.getBroadcast(
            context.applicationContext,
            IDLE_ALARM_REQUEST_CODE,
            intent,
            pendingFlags
        )
        if (existing != null) {
            alarmManager.cancel(existing)
            existing.cancel()
        }
    }

    private fun showBarNotification(
        context: Context,
        id: Int,
        title: String,
        body: String,
        channelId: String,
        channelName: String,
        channelDesc: String,
        highPriority: Boolean
    ): Boolean {
        if (!isPushEnabled(context)) return false
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return false

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && !nm.areNotificationsEnabled()) {
            return false
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val importance = if (highPriority) {
                NotificationManager.IMPORTANCE_HIGH
            } else {
                NotificationManager.IMPORTANCE_DEFAULT
            }
            val channel = NotificationChannel(channelId, channelName, importance).apply {
                description = channelDesc
                enableVibration(highPriority)
            }
            nm.createNotificationChannel(channel)
        }

        val launchIntent = Intent(context.applicationContext, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val contentIntent = PendingIntent.getActivity(
            context.applicationContext,
            id,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context.applicationContext, channelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context.applicationContext)
        }

        builder
            .setContentTitle(title)
            .setContentText(body)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setAutoCancel(true)
            .setContentIntent(contentIntent)
            .setStyle(Notification.BigTextStyle().bigText(body))

        try {
            val largeIcon = BitmapFactory.decodeResource(context.resources, R.mipmap.ic_launcher)
            if (largeIcon != null) {
                builder.setLargeIcon(largeIcon)
            }
        } catch (_: Throwable) {}

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            builder.setPriority(
                if (highPriority) Notification.PRIORITY_HIGH else Notification.PRIORITY_DEFAULT
            )
            @Suppress("DEPRECATION")
            builder.setDefaults(Notification.DEFAULT_ALL)
        }

        nm.notify(id, builder.build())
        return true
    }
}
