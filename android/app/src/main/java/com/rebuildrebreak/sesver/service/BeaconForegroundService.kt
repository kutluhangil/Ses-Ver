package com.rebuildrebreak.sesver.service

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.os.BatteryManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.os.IBinder
import android.os.PowerManager
import com.rebuildrebreak.sesver.R
import com.rebuildrebreak.sesver.core.BeaconSession
import com.rebuildrebreak.sesver.core.SignalSpec
import com.rebuildrebreak.sesver.ui.MainActivity
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow

/**
 * Arka planda akustik ve BLE yayını yürüten Ön Plan Servisi.
 */
class BeaconForegroundService : Service() {

    companion object {
        const val CHANNEL_ID = "sesver_beacon_channel"
        const val NOTIFICATION_ID = 1001

        const val ACTION_START = "com.rebuildrebreak.sesver.START"
        const val ACTION_STOP = "com.rebuildrebreak.sesver.STOP"
        const val ACTION_HERE = "com.rebuildrebreak.sesver.HERE"

        private val state = MutableStateFlow(BeaconStatus.STOPPED)
        val status = state.asStateFlow()

        fun startService(context: Context) {
            val intent = Intent(context, BeaconForegroundService::class.java).apply {
                action = ACTION_START
            }
            try {
                context.startForegroundService(intent)
            } catch (_: RuntimeException) {
                if (!state.value.running) state.value = BeaconStatus.FAILED
            }
        }

        fun stopService(context: Context) {
            val intent = Intent(context, BeaconForegroundService::class.java).apply {
                action = ACTION_STOP
            }
            context.startService(intent)
        }
    }

    private var wakeLock: PowerManager.WakeLock? = null
    private lateinit var bleAdvertiser: BLEAdvertiserService
    private val main = Handler(Looper.getMainLooper())
    private var session: BeaconSession? = null
    private var loopThread: Thread? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()

        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = powerManager.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "SesVer:BeaconWakeLock").apply {
            setReferenceCounted(false)
        }

        bleAdvertiser = BLEAdvertiserService(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopBeacon()
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_HERE -> {
                if (session == null) {
                    stopSelf()
                    return START_NOT_STICKY
                }
                session?.lastTouchMs = SystemClock.elapsedRealtime()
            }
            ACTION_START, null -> if (session == null) {
                try {
                    startBeacon()
                } catch (_: RuntimeException) {
                    stopBeacon(BeaconStatus.FAILED)
                    stopSelf()
                    return START_NOT_STICKY
                }
            }
        }
        return START_STICKY
    }

    private fun startBeacon() {
        startForeground(NOTIFICATION_ID, buildNotification())
        wakeLock?.acquire(72 * 3600 * 1000L)
        val active = BeaconSession(SystemClock.elapsedRealtime())
        session = active
        loopThread = Thread({ play(active) }, "SesVer-Audio").apply { start() }
    }

    private fun play(active: BeaconSession) {
        val audio = AudioPlaybackEngine(SignalSpec.V1)
        try {
            val battery = getSystemService(BatteryManager::class.java)
            val manager = getSystemService(AudioManager::class.java)
            audio.initAudioTrack()
            while (!Thread.currentThread().isInterrupted) {
                val now = SystemClock.elapsedRealtime()
                val percent = battery.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
                    .takeIf { it in 0..100 } ?: 0
                val payload = active.frame(now, percent)
                audio.playFrame(payload)
                val output = audio.outputStatus(manager)
                main.post {
                    if (session === active) {
                        state.value = output
                        bleAdvertiser.startAdvertising(payload)
                    }
                }
                val interval = active.schedule.nextInterval(now, percent.toDouble())
                Thread.sleep((interval * 1000).toLong())
            }
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        } catch (_: RuntimeException) {
            main.post {
                if (session === active) {
                    stopBeacon(BeaconStatus.FAILED)
                    stopSelf()
                }
            }
        } finally {
            audio.stop()
        }
    }

    private fun stopBeacon(result: BeaconStatus = BeaconStatus.STOPPED) {
        session = null
        state.value = result
        loopThread?.interrupt()
        loopThread = null

        bleAdvertiser.stopAdvertising()

        if (wakeLock?.isHeld == true) {
            wakeLock?.release()
        }
        stopForeground(STOP_FOREGROUND_REMOVE)
    }

    override fun onDestroy() {
        if (session != null) stopBeacon()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun createNotificationChannel() {
        val channel = NotificationChannel(
            CHANNEL_ID,
            getString(R.string.notification_channel_name),
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = getString(R.string.notification_channel_desc)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(channel)
    }

    private fun buildNotification(): Notification {
        val launchIntent = Intent(this, MainActivity::class.java)
        val pendingIntent = PendingIntent.getActivity(
            this, 0, launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        return Notification.Builder(this, CHANNEL_ID)
            .setContentTitle(getString(R.string.notification_title))
            .setContentText(getString(R.string.notification_text))
            .setSmallIcon(android.R.drawable.ic_dialog_alert)
            .setContentIntent(pendingIntent)
            .setOngoing(true)
            .build()
    }
}
