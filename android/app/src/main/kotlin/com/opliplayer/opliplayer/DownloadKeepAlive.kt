package com.opliplayer.opliplayer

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
import android.os.PowerManager

/**
 * Lets a download go on while the app is in the background (TEL-01). The
 * download itself runs in the app; this only tells Android to leave it alone.
 */
class DownloadKeepAlive : Service() {
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val notification = notification(this, intent?.getStringExtra(TITLE) ?: "", intent?.getIntExtra(PERCENT, -1) ?: -1)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(ID, notification)
        }
        if (wakeLock == null) {
            wakeLock = (getSystemService(Context.POWER_SERVICE) as PowerManager)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "iptvreader:download")
                .apply { acquire(6 * 60 * 60 * 1000L) }
        }
        running = true
        // Without the app there is nothing to keep alive.
        return START_NOT_STICKY
    }

    /** Android 15 grants 6 hours a day; the download resumes with the app. */
    override fun onTimeout(startId: Int, fgsType: Int) = stopSelf()

    override fun onTaskRemoved(rootIntent: Intent?) = stopSelf()

    override fun onDestroy() {
        running = false
        wakeLock?.takeIf { it.isHeld }?.release()
        wakeLock = null
        super.onDestroy()
    }

    companion object {
        private const val ID = 0x4456
        private const val CHANNEL = "downloads"
        private const val TITLE = "title"
        private const val PERCENT = "percent"

        @Volatile
        private var running = false

        fun show(context: Context, title: String, percent: Int, channelName: String) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                manager.createNotificationChannel(
                    NotificationChannel(CHANNEL, channelName, NotificationManager.IMPORTANCE_LOW),
                )
            }
            if (running) {
                manager.notify(ID, notification(context, title, percent))
                return
            }
            val intent = Intent(context, DownloadKeepAlive::class.java).putExtra(TITLE, title).putExtra(PERCENT, percent)
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (e: IllegalStateException) {
                // Not allowed from the background: the download goes on for as
                // long as Android lets the app live.
            }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, DownloadKeepAlive::class.java))
        }

        private fun notification(context: Context, title: String, percent: Int): Notification {
            val open = PendingIntent.getActivity(
                context,
                0,
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE,
            )
            @Suppress("DEPRECATION")
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, CHANNEL)
            } else {
                Notification.Builder(context)
            }
            return builder
                .setSmallIcon(android.R.drawable.stat_sys_download)
                .setContentTitle(title)
                .setContentIntent(open)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setProgress(100, percent.coerceAtLeast(0), percent < 0)
                .build()
        }
    }
}
