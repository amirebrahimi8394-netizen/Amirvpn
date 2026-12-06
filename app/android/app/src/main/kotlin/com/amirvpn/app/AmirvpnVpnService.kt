package com.amirvpn.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.VpnService
import android.os.Build
import java.io.File
import java.util.TimeZone

/**
 * Android VpnService hosting the gomobile Go core (core.aar) and
 * hev-socks5-tunnel with strict DNS leak protection and Split Tunneling.
 */
class AmirvpnVpnService : VpnService() {
    companion object {
        private const val CHANNEL_ID = "amirvpn_vpn_channel"
        private const val NOTIFICATION_ID = 1001
        private const val DEFAULT_MTU = 1500
        private const val TUN_IPV4 = "198.18.0.1"
        private const val TUN_DNS = "198.18.0.2"

        const val ACTION_START = "com.amirvpn.app.START_VPN"
        const val ACTION_STOP = "com.amirvpn.app.STOP_VPN"

        @Volatile
        private var excludedApps: Set<String> = emptySet()

        fun dataDir(context: Context): File = File(context.filesDir, "amirvpn-core")

        fun readLocalToken(context: Context): String {
            val file = File(dataDir(context), "local-api.token")
            return if (file.exists()) file.readText().trim() else ""
        }

        fun startCore(context: Context, on: Boolean): Boolean {
            val tz = TimeZone.getDefault()
            mobile.Mobile.setTimeZone(tz.id, tz.rawOffset / 1000)
            val dir = dataDir(context)
            dir.mkdirs()
            return try {
                if (!mobile.Mobile.running()) {
                    mobile.Mobile.start(dir.absolutePath, on)
                }
                true
            } catch (_: Throwable) {
                false
            }
        }

        fun setExcludedApps(packages: List<String>) {
            excludedApps = packages.map { it.trim() }.filter { it.isNotEmpty() }.toSet()
        }

        fun startVpn(context: Context) {
            val intent = Intent(context, AmirvpnVpnService::class.java).apply {
                action = ACTION_START
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stopVpn(context: Context) {
            val intent = Intent(context, AmirvpnVpnService::class.java).apply {
                action = ACTION_STOP
            }
            context.startService(intent)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopTunnel()
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_START -> {
                startForegroundCompat()
                startTunnel()
                return START_STICKY
            }
        }
        return START_NOT_STICKY
    }

    private fun startTunnel() {
        startCore(this, on = true)
        mobile.Mobile.setOn(true)

        val mtu = mobile.Mobile.tunMTU().let { if (it > 0) it else DEFAULT_MTU }
        val tunConfigPath = mobile.Mobile.tunConfig(mtu)

        val builder = Builder()
            .setSession("Amirvpn")
            .setMtu(mtu)
            .addAddress(TUN_IPV4, 24)
            .addRoute("0.0.0.0", 0)
            // Route all DNS queries into the tunnel to prevent DNS leaks.
            .addDnsServer(TUN_DNS)

        // Exclude Amirvpn itself so core sockets never loop into TUN.
        try {
            builder.addDisallowedApplication(packageName)
        } catch (_: Throwable) {}

        // Apply user-configured Split Tunneling excluded Android apps.
        for (pkg in excludedApps) {
            try {
                builder.addDisallowedApplication(pkg)
            } catch (_: Throwable) {}
        }

        val tunFd = builder.establish() ?: return
        Tun2Socks.start(tunConfigPath, tunFd)
    }

    private fun stopTunnel() {
        Tun2Socks.stop()
        if (mobile.Mobile.running()) {
            mobile.Mobile.setOn(false)
        }
        stopForeground(STOP_FOREGROUND_REMOVE)
    }

    override fun onDestroy() {
        stopTunnel()
        super.onDestroy()
    }

    private fun startForegroundCompat() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            val channel = NotificationChannel(
                CHANNEL_ID,
                getString(R.string.vpn_notification_channel),
                NotificationManager.IMPORTANCE_LOW,
            )
            manager.createNotificationChannel(channel)
        }

        val launchIntent = Intent(this, MainActivity::class.java)
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            launchIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
            .setContentTitle(getString(R.string.app_name))
            .setContentText(getString(R.string.vpn_notification_connected))
            .setSmallIcon(android.R.drawable.ic_lock_lock)
            .setContentIntent(pendingIntent)
            .setOngoing(true)

        val notification = builder.build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }
}
