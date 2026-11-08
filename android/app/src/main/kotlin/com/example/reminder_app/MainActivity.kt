// IMPORTANT: keep the first line (package ...) from YOUR existing MainActivity.kt.
// File location: android/app/src/main/kotlin/<your/package/path>/MainActivity.kt
package com.example.reminder_app

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null

    companion object {
        private const val REQ_SYSTEM = 7101
        private const val REQ_FILE = 7102
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "reminder/ringtone")
            .setMethodCallHandler { call, result ->
                // ---- alarm sound (played by RingService) ----
                if (call.method == "scheduleRing") {
                    val id = call.argument<Int>("id")
                    val at = call.argument<Number>("at")?.toLong()
                    if (id == null || at == null) {
                        result.error("bad_args", "id and at are required", null)
                        return@setMethodCallHandler
                    }
                    RingScheduler.schedule(
                        applicationContext, id, at,
                        call.argument<String>("uri"),
                        call.argument<Int>("seconds") ?: 60,
                        call.argument<Number>("repeat")?.toLong() ?: 0L
                    )
                    result.success(null)
                    return@setMethodCallHandler
                }
                if (call.method == "cancelRing") {
                    val id = call.argument<Int>("id")
                    if (id != null) RingScheduler.cancel(applicationContext, id)
                    result.success(null)
                    return@setMethodCallHandler
                }
                if (call.method == "stop") {
                    RingService.stop(applicationContext)
                    result.success(null)
                    return@setMethodCallHandler
                }

                // ---- pickers ----
                if (pending != null) {
                    result.error("busy", "A picker is already open", null)
                    return@setMethodCallHandler
                }
                when (call.method) {
                    "pickSystem" -> {
                        pending = result
                        val intent = Intent(RingtoneManager.ACTION_RINGTONE_PICKER).apply {
                            putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_ALARM)
                            putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
                            putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
                            putExtra(RingtoneManager.EXTRA_RINGTONE_TITLE, "Alarm sound")
                            call.argument<String>("current")?.let {
                                putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, Uri.parse(it))
                            }
                        }
                        startActivityForResult(intent, REQ_SYSTEM)
                    }
                    "pickFile" -> {
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                            result.error("unsupported", "Choosing a file needs Android 10 or newer", null)
                            return@setMethodCallHandler
                        }
                        pending = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "audio/*"
                        }
                        startActivityForResult(intent, REQ_FILE)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_SYSTEM && requestCode != REQ_FILE) return
        val result = pending ?: return
        pending = null

        if (resultCode != Activity.RESULT_OK || data == null) {
            result.success(null) // cancelled
            return
        }
        try {
            if (requestCode == REQ_SYSTEM) {
                val uri = pickedUri(data)
                if (uri == null) {
                    result.success(null)
                    return
                }
                val title = RingtoneManager.getRingtone(this, uri)?.getTitle(this) ?: "Ringtone"
                result.success(mapOf("uri" to uri.toString(), "name" to title))
            } else {
                val source = data.data
                if (source == null) {
                    result.success(null)
                    return
                }
                result.success(importToAlarms(source))
            }
        } catch (e: Exception) {
            result.error("failed", e.message ?: "Could not use that sound", null)
        }
    }

    @Suppress("DEPRECATION")
    private fun pickedUri(data: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= 33) {
            data.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI, Uri::class.java)
        } else {
            data.getParcelableExtra<Uri>(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
        }

    /**
     * Copies the chosen audio file into Alarms/Reminder through MediaStore (no storage
     * permission needed) so it stays readable even when the original file is moved.
     */
    private fun importToAlarms(source: Uri): Map<String, String> {
        var name = "Custom sound"
        contentResolver.query(source, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { c -> if (c.moveToFirst()) name = c.getString(0) ?: name }
        val mime = contentResolver.getType(source) ?: "audio/mpeg"

        val values = ContentValues().apply {
            put(MediaStore.Audio.Media.DISPLAY_NAME, name)
            put(MediaStore.Audio.Media.MIME_TYPE, mime)
            put(MediaStore.Audio.Media.RELATIVE_PATH, Environment.DIRECTORY_ALARMS + "/Reminder")
            put(MediaStore.Audio.Media.IS_ALARM, 1)
            put(MediaStore.Audio.Media.IS_PENDING, 1)
        }
        val collection = MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val dest = contentResolver.insert(collection, values)
            ?: throw IllegalStateException("Could not create the sound file")

        val input = contentResolver.openInputStream(source)
            ?: throw IllegalStateException("Could not read the chosen file")
        val output = contentResolver.openOutputStream(dest)
            ?: throw IllegalStateException("Could not write the sound file")
        input.use { i -> output.use { o -> i.copyTo(o) } }

        values.clear()
        values.put(MediaStore.Audio.Media.IS_PENDING, 0)
        contentResolver.update(dest, values, null, null)

        return mapOf("uri" to dest.toString(), "name" to name.substringBeforeLast('.'))
    }
}