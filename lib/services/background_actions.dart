import 'dart:ui';

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../models/day_record.dart';
import 'alarm_service.dart';
import 'storage_service.dart';

/// Runs when "Done" is tapped on an alarm notification of a task WITHOUT subtasks.
/// The app is not opened (also works from the lock screen): the day is marked
/// done and the alarm sound is stopped. The notification itself is dismissed by
/// the button (cancelNotification).
///
/// Tasks with subtasks use a "Done" button that opens the app instead, so the
/// checklist can be ticked (see AlarmService._details and app.dart).
@pragma('vm:entry-point')
Future<void> notificationBackground(NotificationResponse response) async {
  final action = response.actionId;
  if (action != 'done' && action != 'snooze') return;
  final parts = (response.payload ?? '').split(':');
  if (parts.length < 2 || parts[0] != 'alarm') return;
  final taskId = int.tryParse(parts[1]);
  if (taskId == null) return;

  DartPluginRegistrant.ensureInitialized();

  // Silence the alarm first (StopRingReceiver.kt -> RingService.stop).
  try {
    await const AndroidIntent(
      action: 'com.example.reminder_app.STOP_RING',
      package: 'com.example.reminder_app',
    ).sendBroadcast();
  } catch (_) {
    // The sound still ends by itself after the ring duration.
  }

  final storage = await StorageService.open();
  await storage.reload();
  final tasks = storage.loadTasks();
  final matches = tasks.where((t) => t.id == taskId);
  if (matches.isEmpty) return;
  final task = matches.first;

  if (action == 'snooze') {
    // Silent snooze: ring again in N minutes, app stays closed.
    final minutes = storage.snoozeMinutes;
    final when = DateTime.now().add(Duration(minutes: minutes));
    try {
      // Native sound alarm (StopRingReceiver.kt -> RingScheduler).
      await AndroidIntent(
        action: 'com.example.reminder_app.SNOOZE_RING',
        package: 'com.example.reminder_app',
        componentName: 'com.example.reminder_app.StopRingReceiver',
        arguments: {
          'id': task.id * 10 + 8,
          'at': '${when.millisecondsSinceEpoch}',
          'uri': task.soundUri ?? '',
          'seconds': task.ringSeconds,
        },
      ).sendBroadcast();
    } catch (_) {}
    // The full-screen notification for that moment.
    final alarms = AlarmService()..snoozeMinutes = minutes;
    await alarms.init(onResponse: (_, __) {});
    await alarms.rescheduleAt(task, when);
    return;
  }

  if (task.hasSubtasks) return; // needs the app to tick the subtasks

  // Finished: a snooze that is still waiting must not ring again.
  try {
    await AndroidIntent(
      action: 'com.example.reminder_app.CANCEL_RING',
      package: 'com.example.reminder_app',
      componentName: 'com.example.reminder_app.StopRingReceiver',
      arguments: {'id': task.id * 10 + 8},
    ).sendBroadcast();
    final alarms = AlarmService();
    await alarms.init(onResponse: (_, __) {});
    await alarms.cancelSnooze(task.id);
  } catch (_) {}

  final records = storage.loadRecords();
  final key = recordKey(taskId, DateTime.now());
  final rec = records[key] ?? const DayRecord();
  await storage.saveRecords({
    ...records,
    key: rec.copyWith(
      done: true,
      skipped: false,
      count: task.isCounted ? task.target : rec.count,
    ),
  });
}
