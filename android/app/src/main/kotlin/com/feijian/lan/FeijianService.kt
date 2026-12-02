package com.feijian.lan

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat

/**
 * Keeps this app running -- and its sockets open -- while it is not on screen.
 *
 * design.md section 7.1: Android freezes a background app after a few minutes,
 * sockets included, so without a foreground service a message sent to a phone
 * in a pocket never arrives. The service does no work of its own; what it buys
 * is the process staying in the foreground state, so the Dart engine's sockets
 * keep receiving and the message becomes a notification.
 *
 * It cannot survive the process being killed: `START_STICKY` restarts the
 * service, but the Flutter engine that owns the network stack would not be
 * there. Reception resumes with the app.
 */
class FeijianService : Service() {

    override fun onCreate() {
        super.onCreate()
        ensureChannel(this)
        startForeground(
            SERVICE_NOTIFICATION_ID,
            buildNotification(stored(KEY_TITLE, DEFAULT_TITLE), stored(KEY_BODY, DEFAULT_BODY)),
        )
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // The text is passed in from Dart so the ongoing notification is in the
        // user's language. A restart the system performs on its own (`START_STICKY`
        // after the app was killed) arrives with no intent at all, and then the
        // last text this device showed is better than the English default.
        val title = intent?.getStringExtra(EXTRA_TITLE)?.also { remember(KEY_TITLE, it) }
            ?: stored(KEY_TITLE, DEFAULT_TITLE)
        val body = intent?.getStringExtra(EXTRA_BODY)?.also { remember(KEY_BODY, it) }
            ?: stored(KEY_BODY, DEFAULT_BODY)
        getSystemService(NotificationManager::class.java)
            .notify(SERVICE_NOTIFICATION_ID, buildNotification(title, body))
        return START_STICKY
    }

    private fun stored(key: String, fallback: String): String =
        getSharedPreferences(PREFS, MODE_PRIVATE).getString(key, fallback) ?: fallback

    private fun remember(key: String, value: String) {
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().putString(key, value).apply()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Swiping the app away is the user saying they are done. A service left
        // behind would hold a permanent notification with no engine to receive
        // through it, which is the worst of both.
        stopSelf()
    }

    private fun buildNotification(title: String, body: String): Notification {
        val open = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val pending = PendingIntent.getActivity(
            this,
            0,
            open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_feijian)
            .setContentTitle(title)
            .setContentText(body)
            .setOngoing(true)
            .setShowWhen(false)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setContentIntent(pending)
            .build()
    }

    companion object {
        const val SERVICE_NOTIFICATION_ID = 1
        const val CHANNEL_ID = "feijian_service"
        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"
        private const val PREFS = "feijian"
        private const val KEY_TITLE = "service_title"
        private const val KEY_BODY = "service_body"
        private const val DEFAULT_TITLE = "Feijian"
        private const val DEFAULT_BODY = "Staying online to receive files"

        /**
         * Creates the low-importance channel the ongoing notification needs.
         *
         * A new user in Settings: low, because this notification says the app is
         * running rather than that something happened, and a badge for it would
         * be noise on top of the message badge.
         */
        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val manager = context.getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    "Background service",
                    NotificationManager.IMPORTANCE_LOW,
                ).apply {
                    description = "Keeps Feijian reachable while it is not on screen."
                    setShowBadge(false)
                },
            )
        }
    }
}
