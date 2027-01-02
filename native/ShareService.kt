package com.personal.personal_file_manager

import android.app.*
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Keeps Wi-Fi sharing alive in the background and with the screen off. */
class ShareService : Service() {
    companion object {
        private var channel: MethodChannel? = null

        fun register(context: Context, messenger: BinaryMessenger) {
            channel = MethodChannel(messenger, "files/share").apply {
                setMethodCallHandler { call, result ->
                    try {
                        val intent = Intent(context, ShareService::class.java)
                        if (call.method == "start") {
                            intent.putExtra("text", call.argument<String>("text"))
                            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent)
                            else context.startService(intent)
                        } else {
                            context.stopService(intent)
                        }
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("share", e.message, null)
                    }
                }
            }
        }
    }

    private var wake: PowerManager.WakeLock? = null
    private var wifi: WifiManager.WifiLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == "stop") {
            channel?.invokeMethod("stopped", null)
            stopSelf()
            return START_NOT_STICKY
        }
        val manager = getSystemService(NotificationManager::class.java)
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel("share", "Wi-Fi sharing", NotificationManager.IMPORTANCE_LOW))
            Notification.Builder(this, "share")
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val mutable = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        val stop = PendingIntent.getService(this, 1, Intent(this, ShareService::class.java).setAction("stop"), mutable)
        val open = PendingIntent.getActivity(this, 2, packageManager.getLaunchIntentForPackage(packageName), mutable)
        @Suppress("DEPRECATION")
        val notification = builder
            .setContentTitle("Wi-Fi sharing is on")
            .setContentText(intent?.getStringExtra("text") ?: "")
            .setSmallIcon(android.R.drawable.stat_sys_upload)
            .setContentIntent(open)
            .setOngoing(true)
            .addAction(Notification.Action.Builder(android.R.drawable.ic_menu_close_clear_cancel, "Turn off", stop).build())
            .build()
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(7, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        } else {
            startForeground(7, notification)
        }
        if (wake == null) {
            wake = (getSystemService(Context.POWER_SERVICE) as PowerManager)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "folderly:share").apply { acquire() }
            @Suppress("DEPRECATION")
            wifi = (applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager)
                .createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "folderly:share").apply { acquire() }
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        wake?.let { if (it.isHeld) it.release() }
        wifi?.let { if (it.isHeld) it.release() }
        super.onDestroy()
    }
}
