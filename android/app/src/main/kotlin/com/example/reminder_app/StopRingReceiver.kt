package com.example.reminder_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Used by the notification buttons, which run in the background (no app screen)
 * and so cannot use the Flutter channel.
 *  - STOP_RING   (Done / Snooze): stops the ringing alarm sound.
 *  - SNOOZE_RING (Snooze): also schedules the sound alarm again at a later time.
 */
class StopRingReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        if (intent.action == "com.example.reminder_app.SNOOZE_RING") {
            val id = intent.getIntExtra("id", -1)
            val at = intent.getStringExtra("at")?.toLongOrNull()
            val uri = intent.getStringExtra("uri")?.takeIf { it.isNotEmpty() }
            val seconds = intent.getIntExtra("seconds", 60)
            if (id >= 0 && at != null) {
                RingScheduler.schedule(app, id, at, uri, seconds, 0L)
            }
            return
        }
        if (intent.action == "com.example.reminder_app.CANCEL_RING") {
            val id = intent.getIntExtra("id", -1)
            if (id >= 0) RingScheduler.cancel(app, id)
            return
        }
        RingService.stop(app)
    }
}
