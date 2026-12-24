package com.skltn.aurora

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager

/**
 * Keeps Aurora's link to a browser on the same Wi-Fi alive while the phone's
 * app is in the background. It runs as a connected-device foreground service,
 * holds the phone awake only while a computer has Aurora open, and ends as
 * soon as the task is swiped away or the user turns it off.
 */
class ComputerLinkService : Service() {

    private val handler = Handler(Looper.getMainLooper())
    private var wakeLock: PowerManager.WakeLock? = null
    private var wifiLock: WifiManager.WifiLock? = null
    private var holdingLocks = false
    private var address: String? = null
    private var computer: String? = null
    private var open = false

    private val renewWake = object : Runnable {
        override fun run() {
            if (!holdingLocks) return
            try {
                wakeLock?.acquire(WAKE_TIMEOUT_MS)
                handler.postDelayed(this, WAKE_RENEW_MS)
            } catch (_: Exception) {
                releaseLocks()
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        createChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_TURN_OFF -> {
                ComputerChannel.notifyTurnOff()
                stopNow()
                return START_NOT_STICKY
            }
            else -> {
                address = intent?.getStringExtra(EXTRA_ADDRESS)
                open = intent?.getBooleanExtra(EXTRA_OPEN, false) ?: false
                computer = intent?.getStringExtra(EXTRA_COMPUTER)
                if (open) holdLocks() else releaseLocks()
                try {
                    showForeground()
                } catch (_: Exception) {
                    // Android refused it: the link must not stay on unseen.
                    ComputerChannel.notifyTurnOff()
                    stopNow()
                }
            }
        }
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        stopNow()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        releaseLocks()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun showForeground() {
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun stopNow() {
        releaseLocks()
        try {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } catch (_: Exception) {
            // Already stopped.
        }
        stopSelf()
    }

    private fun buildNotification(): Notification {
        val connected = open && !computer.isNullOrEmpty()
        val title =
            if (connected) "Aurora is open on your computer"
            else "Ready for your computer"
        val text =
            if (connected) "$computer, on your Wi-Fi"
            else if (address.isNullOrEmpty()) "Connect this phone to Wi-Fi first"
            else "Open $address in a browser there"
        val builder = Notification.Builder(this, NOTIFICATION_CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setCategory(Notification.CATEGORY_SERVICE)
            .setContentIntent(openSettings())
        if (!connected) {
            @Suppress("DEPRECATION")
            builder.addAction(0, "Show code", openSettings())
        }
        @Suppress("DEPRECATION")
        builder.addAction(0, "Turn off", turnOff())
        return builder.build()
    }

    private fun createChannel() {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channel = NotificationChannel(
            NOTIFICATION_CHANNEL,
            "Use on your computer",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "While this phone is ready for your computer"
            setSound(null, null)
            enableVibration(false)
            setShowBadge(false)
            lockscreenVisibility = Notification.VISIBILITY_PRIVATE
        }
        manager.createNotificationChannel(channel)
    }

    private fun openSettings(): PendingIntent {
        val intent = Intent(this, MainActivity::class.java).apply {
            action = MainActivity.ACTION_OPEN_CODE
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(MainActivity.EXTRA_ROUTE, "/settings?pane=web")
        }
        return PendingIntent.getActivity(
            this,
            REQUEST_OPEN,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun turnOff(): PendingIntent {
        val intent = Intent(this, ComputerLinkService::class.java).apply {
            action = ACTION_TURN_OFF
        }
        return PendingIntent.getService(
            this,
            REQUEST_TURN_OFF,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun holdLocks() {
        if (holdingLocks) return
        holdingLocks = true
        try {
            val power = getSystemService(Context.POWER_SERVICE) as PowerManager
            val lock = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, TAG)
            lock.setReferenceCounted(false)
            lock.acquire(WAKE_TIMEOUT_MS)
            wakeLock = lock
            handler.postDelayed(renewWake, WAKE_RENEW_MS)
        } catch (_: Exception) {
            wakeLock?.let { if (it.isHeld) it.release() }
            wakeLock = null
        }
        try {
            val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            // High performance is the one that also works with the screen off.
            // From Android 14 on it is only another name for low latency.
            @Suppress("DEPRECATION")
            val mode =
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
                    WifiManager.WIFI_MODE_FULL_LOW_LATENCY
                else
                    WifiManager.WIFI_MODE_FULL_HIGH_PERF
            val lock = wifi.createWifiLock(mode, TAG)
            lock.setReferenceCounted(false)
            lock.acquire()
            wifiLock = lock
        } catch (_: Exception) {
            wifiLock?.let { if (it.isHeld) it.release() }
            wifiLock = null
        }
    }

    private fun releaseLocks() {
        holdingLocks = false
        handler.removeCallbacks(renewWake)
        try {
            wakeLock?.let { if (it.isHeld) it.release() }
        } catch (_: Exception) {
            // Already released.
        }
        wakeLock = null
        try {
            wifiLock?.let { if (it.isHeld) it.release() }
        } catch (_: Exception) {
            // Already released.
        }
        wifiLock = null
    }

    companion object {
        const val NOTIFICATION_CHANNEL = "com.skltn.aurora/computer"
        private const val ACTION_TURN_OFF = "com.skltn.aurora.computer.TURN_OFF"
        private const val EXTRA_ADDRESS = "address"
        private const val EXTRA_OPEN = "open"
        private const val EXTRA_COMPUTER = "computer"
        private const val NOTIFICATION_ID = 4747
        private const val REQUEST_OPEN = 1
        private const val REQUEST_TURN_OFF = 2
        private const val TAG = "aurora:computer"
        private const val WAKE_TIMEOUT_MS = 20 * 60 * 1000L
        private const val WAKE_RENEW_MS = 10 * 60 * 1000L

        fun intent(
            context: Context,
            address: String?,
            open: Boolean,
            computer: String?,
        ): Intent = Intent(context, ComputerLinkService::class.java).apply {
            putExtra(EXTRA_ADDRESS, address)
            putExtra(EXTRA_OPEN, open)
            putExtra(EXTRA_COMPUTER, computer)
        }
    }
}
