// IMPORTANT: keep the first line (package ...) from YOUR existing MainActivity.kt.
// File location: android/app/src/main/kotlin/<your/package/path>/MainActivity.kt
package com.example.reminder_app

import android.app.Activity
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.PowerManager
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var pendingContent: String = ""

    companion object {
        private const val REQ_SYSTEM = 7101
        private const val REQ_FILE = 7102
        private const val REQ_SAVE = 7103
        private const val REQ_OPEN = 7104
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

                // ---- device helpers ----
                if (call.method == "batteryRestricted") {
                    val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                    result.success(!pm.isIgnoringBatteryOptimizations(packageName))
                    return@setMethodCallHandler
                }
                if (call.method == "openBatterySettings") {
                    openBatterySettings()
                    result.success(null)
                    return@setMethodCallHandler
                }
                if (call.method == "openFullScreenSettings") {
                    openFullScreenSettings()
                    result.success(null)
                    return@setMethodCallHandler
                }
                if (call.method == "toBack") {
                    moveTaskToBack(true)
                    result.success(null)
                    return@setMethodCallHandler
                }

                // ---- pickers and file save / open (one at a time) ----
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
                    "saveFile" -> {
                        pending = result
                        pendingContent = call.argument<String>("content") ?: ""
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "application/json"
                            putExtra(
                                Intent.EXTRA_TITLE,
                                call.argument<String>("name") ?: "reminder-backup.json"
                            )
                        }
                        startActivityForResult(intent, REQ_SAVE)
                    }
                    "openFile" -> {
                        pending = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }
                        startActivityForResult(intent, REQ_OPEN)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** Asks to exempt the app from battery optimisation; falls back to the settings lists. */
    private fun openBatterySettings() {
        val pkg = Uri.parse("package:$packageName")
        val attempts = listOf(
            Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, pkg),
            Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS),
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkg)
        )
        for (intent in attempts) {
            try {
                startActivity(intent)
                return
            } catch (e: Exception) {
                // try the next one
            }
        }
    }

    /** Android 14+: "Allow full-screen notifications" page; otherwise the app's info page. */
    private fun openFullScreenSettings() {
        val pkg = Uri.parse("package:$packageName")
        val attempts = mutableListOf<Intent>()
        if (Build.VERSION.SDK_INT >= 34) {
            attempts.add(Intent("android.settings.MANAGE_APP_USE_FULL_SCREEN_INTENT", pkg))
        }
        attempts.add(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkg))
        for (intent in attempts) {
            try {
                startActivity(intent)
                return
            } catch (e: Exception) {
                // try the next one
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_SYSTEM && requestCode != REQ_FILE &&
            requestCode != REQ_SAVE && requestCode != REQ_OPEN
        ) return
        val result = pending ?: return
        pending = null

        if (resultCode != Activity.RESULT_OK || data == null) {
            result.success(null) // cancelled
            return
        }
        try {
            when (requestCode) {
                REQ_SYSTEM -> {
                    val uri = pickedUri(data)
                    if (uri == null) {
                        result.success(null)
                        return
                    }
                    val title = RingtoneManager.getRingtone(this, uri)?.getTitle(this) ?: "Ringtone"
                    result.success(mapOf("uri" to uri.toString(), "name" to title))
                }
                REQ_FILE -> {
                    val source = data.data
                    if (source == null) {
                        result.success(null)
                        return
                    }
                    result.success(importToAlarms(source))
                }
                REQ_SAVE -> {
                    val target = data.data
                    if (target == null) {
                        result.success(null)
                        return
                    }
                    contentResolver.openOutputStream(target, "wt")?.use {
                        it.write(pendingContent.toByteArray(Charsets.UTF_8))
                    } ?: throw IllegalStateException("Could not write the backup file")
                    pendingContent = ""
                    result.success(true)
                }
                REQ_OPEN -> {
                    val source = data.data
                    if (source == null) {
                        result.success(null)
                        return
                    }
                    val text = contentResolver.openInputStream(source)
                        ?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }
                        ?: throw IllegalStateException("Could not read the file")
                    result.success(text)
                }
            }
        } catch (e: Exception) {
            result.error("failed", e.message ?: "That did not work", null)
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
