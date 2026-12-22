package com.example.tomayaken_app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.util.Log

/**
 * 画面を閉じている間も、現在地の定期送信を続けるためのフォアグラウンドサービス。
 *
 * 測位と送信は Dart の LocationTracker が行う。このサービスは通知を出して、
 * アプリのプロセスと位置情報の利用を保つだけ。アプリの表示中に始めるので、
 * 「アプリの使用中のみ許可」のままでも、画面を閉じた後に測位できる。
 */
class LocationSharingService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        try {
            val notification = buildNotification()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            acquireWakeLock()
        } catch (e: RuntimeException) {
            // 許可が取り消された直後など。画面を閉じると送信が止まるだけにする。
            Log.w(TAG, "Failed to start in foreground", e)
            stopSelf()
        }
        // プロセスが終わると Dart 側も止まるので、サービスだけを再起動させない。
        return START_NOT_STICKY
    }

    /** アプリを履歴から消したら、通知だけが残らないように止める。 */
    override fun onTaskRemoved(rootIntent: Intent?) = stopSelf()

    override fun onDestroy() {
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
        super.onDestroy()
    }

    /** 画面が消えても、約2分おきのタイマーが動くようにする。止めるのは onDestroy。 */
    @SuppressLint("WakelockTimeout")
    private fun acquireWakeLock() {
        if (wakeLock != null) return
        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = powerManager
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "tomayaken:location-sharing")
            .apply {
                setReferenceCounted(false)
                acquire()
            }
    }

    private fun buildNotification(): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    "現在地の送信",
                    NotificationManager.IMPORTANCE_LOW,
                ),
            )
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val openApp = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java)
                .setAction(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_LAUNCHER),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        return builder
            .setSmallIcon(android.R.drawable.ic_menu_mylocation)
            .setContentTitle("到着予測のために現在地を送信しています")
            .setContentText("止めるには、アプリを開いてOFFにしてください")
            .setContentIntent(openApp)
            .setOngoing(true)
            .build()
    }

    companion object {
        private const val TAG = "LocationSharingService"
        private const val CHANNEL_ID = "location_sharing"
        private const val NOTIFICATION_ID = 4401

        /** 始められたら true。位置情報の許可がない、または背景からは始められない。 */
        fun start(context: Context): Boolean {
            val granted = listOf(
                Manifest.permission.ACCESS_FINE_LOCATION,
                Manifest.permission.ACCESS_COARSE_LOCATION,
            ).any { context.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }
            if (!granted) return false
            return try {
                context.startService(Intent(context, LocationSharingService::class.java)) != null
            } catch (e: IllegalStateException) {
                Log.w(TAG, "Failed to start from background", e)
                false
            }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, LocationSharingService::class.java))
        }
    }
}
