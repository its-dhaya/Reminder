// NEW FILE. Put it next to MainActivity.kt and make the first line (package ...)
// identical to the package line in your MainActivity.kt.
package com.example.reminder_app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import org.json.JSONObject

/**
 * Native alarms that play the sound. A real alarm clock entry (setAlarmClock) fires
 * [RingReceiver], which starts [RingService]; the service loops the sound for the
 * chosen number of seconds. Alarms are saved so they survive a reboot.
 */
object RingScheduler {
    private const val PREFS = "ring_alarms"
    const val ACTION_RING = "reminder.RING"

    private fun alarmManager(ctx: Context) =
        ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun schedule(ctx: Context, id: Int, at: Long, uri: String?, seconds: Int, repeat: Long) {
        val intent = Intent(ctx, RingReceiver::class.java).apply {
            action = ACTION_RING
            putExtra("id", id)
            putExtra("at", at)
            putExtra("uri", uri)
            putExtra("seconds", seconds)
            putExtra("repeat", repeat)
        }
        val pending = PendingIntent.getBroadcast(
            ctx, id, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val show = PendingIntent.getActivity(
            ctx, 0, Intent(ctx, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE
        )
        alarmManager(ctx).setAlarmClock(AlarmManager.AlarmClockInfo(at, show), pending)

        val saved = JSONObject()
            .put("at", at)
            .put("uri", uri ?: JSONObject.NULL)
            .put("seconds", seconds)
            .put("repeat", repeat)
        prefs(ctx).edit().putString(id.toString(), saved.toString()).apply()
    }

    fun cancel(ctx: Context, id: Int) {
        val intent = Intent(ctx, RingReceiver::class.java).apply { action = ACTION_RING }
        val pending = PendingIntent.getBroadcast(
            ctx, id, intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        )
        if (pending != null) {
            alarmManager(ctx).cancel(pending)
            pending.cancel()
        }
        remove(ctx, id)
    }

    fun remove(ctx: Context, id: Int) {
        prefs(ctx).edit().remove(id.toString()).apply()
    }

    fun nextAfter(at: Long, repeat: Long, now: Long): Long {
        var next = at
        while (next <= now) next += repeat
        return next
    }

    /** Re-registers every saved alarm (after a reboot or app update). */
    fun restoreAll(ctx: Context) {
        val now = System.currentTimeMillis()
        for ((key, value) in prefs(ctx).all) {
            val id = key.toIntOrNull() ?: continue
            val saved = JSONObject(value as String)
            var at = saved.getLong("at")
            val repeat = saved.getLong("repeat")
            val uri = if (saved.isNull("uri")) null else saved.getString("uri")
            val seconds = saved.getInt("seconds")
            if (at <= now) {
                if (repeat > 0) {
                    at = nextAfter(at, repeat, now)
                } else {
                    remove(ctx, id)
                    continue
                }
            }
            schedule(ctx, id, at, uri, seconds, repeat)
        }
    }
}

class RingReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val id = intent.getIntExtra("id", -1)
        if (id < 0) return
        val at = intent.getLongExtra("at", 0L)
        val uri = intent.getStringExtra("uri")
        val seconds = intent.getIntExtra("seconds", 60)
        val repeat = intent.getLongExtra("repeat", 0L)

        Log.d("RingAlarm", "alarm fired id=$id seconds=$seconds uri=$uri repeat=$repeat")
        try {
            RingService.start(ctx, uri, seconds)
        } catch (e: Exception) {
            // Could not start the service; the notification is still shown.
            Log.e("RingAlarm", "could not start RingService", e)
        }

        if (repeat > 0) {
            val next = RingScheduler.nextAfter(at, repeat, System.currentTimeMillis())
            RingScheduler.schedule(ctx, id, next, uri, seconds, repeat)
        } else {
            RingScheduler.remove(ctx, id)
        }
    }
}

class RingBootReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        RingScheduler.restoreAll(ctx)
    }
}

/** Foreground service that loops the alarm sound until time runs out or it is stopped. */
class RingService : Service() {
    private var player: MediaPlayer? = null
    private val handler = Handler(Looper.getMainLooper())

    companion object {
        private const val CHANNEL = "ring_service"
        private const val NOTIFICATION_ID = 424242
        private const val ACTION_STOP = "reminder.STOP"

        fun start(ctx: Context, uri: String?, seconds: Int) {
            val intent = Intent(ctx, RingService::class.java)
                .putExtra("uri", uri)
                .putExtra("seconds", seconds)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                ctx.startForegroundService(intent)
            } else {
                ctx.startService(intent)
            }
        }

        fun stop(ctx: Context) {
            ctx.stopService(Intent(ctx, RingService::class.java))
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            Log.d("RingAlarm", "service stopped: Stop button")
            stopSelf()
            return START_NOT_STICKY
        }
        Log.d("RingAlarm", "service start: seconds=${intent?.getIntExtra("seconds", -1)}")
        goForeground()
        play(intent?.getStringExtra("uri"), intent?.getIntExtra("seconds", 60) ?: 60)
        return START_NOT_STICKY
    }

    private fun goForeground() {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Alarm ringing", NotificationManager.IMPORTANCE_LOW)
            )
        }
        val stopIntent = PendingIntent.getService(
            this, 1,
            Intent(this, RingService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL)
        } else {
            Notification.Builder(this)
        }
        val notification = builder
            .setContentTitle("Alarm ringing")
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setOngoing(true)
            .addAction(android.R.drawable.ic_media_pause, "Stop", stopIntent)
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID, notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun play(uri: String?, seconds: Int) {
        stopSound()
        try {
            val target = if (uri != null) Uri.parse(uri)
            else RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            val mp = MediaPlayer()
            mp.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
            )
            mp.setWakeMode(this, PowerManager.PARTIAL_WAKE_LOCK)
            mp.setDataSource(this, target)
            mp.isLooping = true
            mp.setOnPreparedListener {
                it.isLooping = true
                it.start()
                Log.d("RingAlarm", "playing, looping=${it.isLooping}, clip length ${it.duration} ms")
            }
            // Safety net: if a clip ever ends, start it again.
            mp.setOnCompletionListener {
                Log.d("RingAlarm", "clip ended, restarting")
                it.seekTo(0)
                it.start()
            }
            // A deleted / unreadable custom file falls back to the default alarm sound.
            mp.setOnErrorListener { _, what, extra ->
                Log.e("RingAlarm", "player error what=$what extra=$extra")
                if (uri != null) play(null, seconds) else stopSelf()
                true
            }
            mp.prepareAsync()
            player = mp
            handler.postDelayed({
                Log.d("RingAlarm", "service stopped: ring time over ($seconds s)")
                stopSelf()
            }, seconds * 1000L)
        } catch (e: Exception) {
            Log.e("RingAlarm", "could not play $uri", e)
            if (uri != null) play(null, seconds) else stopSelf()
        }
    }

    private fun stopSound() {
        handler.removeCallbacksAndMessages(null)
        player?.let {
            try {
                if (it.isPlaying) it.stop()
            } catch (e: Exception) {
                // already stopped
            }
            it.release()
        }
        player = null
    }

    override fun onDestroy() {
        Log.d("RingAlarm", "service destroyed")
        stopSound()
        super.onDestroy()
    }
}