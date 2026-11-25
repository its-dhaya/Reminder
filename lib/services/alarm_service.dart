import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/subtask.dart';
import '../models/task.dart';
import 'ringtone_picker.dart';

/// [actionId] is 'done' or 'snooze' when a notification button was tapped, else null.
typedef ResponseHandler = void Function(String payload, String? actionId);

/// Every alarm has two parts that fire at the same time:
///  1. a silent full-screen notification (opens the alarm page over the lock screen)
///  2. a native alarm that plays the sound for the task's ring duration
///     (AlarmSound -> RingAlarm.kt), so the sound is never cut short by Android.
///
/// Alarm id = taskId * 10 + slot
///   slot 0     once / daily alarm
///   slot 1..7  custom weekday alarms (1 = Mon … 7 = Sun)
///   slot 8     snooze / "reschedule today" one-off
///   slot 9     subtask timer finished
///
/// Payloads: 'alarm:<taskId>' and 'timer:<taskId>:<subtaskId>'.
class AlarmService {
  final _plugin = FlutterLocalNotificationsPlugin();

  static const _snoozeSlot = 8;
  static const _timerSlot = 9;
  static const _dayMs = 24 * 60 * 60 * 1000;
  static const _weekMs = 7 * _dayMs;

  int _id(int taskId, int slot) => taskId * 10 + slot;

  // ---------------------------------------------------------------- setup

  Future<void> init({required ResponseHandler onResponse}) async {
    tzdata.initializeTimeZones();
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(name));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }

    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        final action = response.actionId;
        if (payload != null) {
          onResponse(
              payload, (action == null || action.isEmpty) ? null : action);
        }
      },
    );
  }

  /// The alarm (and tapped button, if any) that cold-started the app.
  Future<({String payload, String? actionId})?> launchResponse() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp ?? false) {
      final response = details!.notificationResponse;
      final payload = response?.payload;
      if (payload != null) {
        final action = response?.actionId;
        return (
          payload: payload,
          actionId: (action == null || action.isEmpty) ? null : action,
        );
      }
    }
    return null;
  }

  Future<void> requestPermissions() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    await android?.requestExactAlarmsPermission();
  }

  // ------------------------------------------------------------ task alarms

  /// (Re)creates every alarm for [task]. Safe to call repeatedly.
  Future<void> scheduleTask(Task task) async {
    await _cancelTaskSlots(task.id);
    final payload = 'alarm:${task.id}';
    const body = 'Time for your task';

    switch (task.repeat) {
      case Repeat.once:
        final d = task.date;
        if (d == null) return;
        final when = DateTime(d.year, d.month, d.day, task.hour, task.minute);
        if (when.isAfter(DateTime.now())) {
          await _zoned(
            task: task,
            id: _id(task.id, 0),
            title: task.title,
            body: body,
            when: tz.TZDateTime.from(when, tz.local),
            payload: payload,
          );
        }
      case Repeat.daily:
        await _zoned(
          task: task,
          id: _id(task.id, 0),
          title: task.title,
          body: body,
          when: _nextOccurrence(task.hour, task.minute),
          payload: payload,
          match: DateTimeComponents.time,
          repeatMs: _dayMs,
        );
      case Repeat.weekdays:
        for (final weekday in task.days) {
          await _zoned(
            task: task,
            id: _id(task.id, weekday),
            title: task.title,
            body: body,
            when: _nextOccurrence(task.hour, task.minute, weekday: weekday),
            payload: payload,
            match: DateTimeComponents.dayOfWeekAndTime,
            repeatMs: _weekMs,
          );
        }
    }
  }

  /// One-time clean-up after an update: deletes the old sound-playing notification
  /// channels and rebuilds every task's alarms with the current scheme.
  Future<void> rebuildAll(List<Task> tasks) async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final channels = await android?.getNotificationChannels() ?? [];
    for (final c in channels) {
      if (c.id.startsWith('task_alarms') && c.id != 'task_alarms_silent') {
        await android?.deleteNotificationChannel(c.id);
      }
    }
    for (final t in tasks) {
      await scheduleTask(t);
    }
  }

  /// Clears the ringing notification and restores the task's normal schedule.
  /// (Cancelling by id would also drop the repeat, so we re-schedule.)
  /// The sound is stopped separately with [AlarmSound.stop].
  Future<void> dismiss(Task task) => scheduleTask(task);

  /// Rings again in [minutes].
  Future<void> snooze(Task task, int minutes) => rescheduleAt(
        task,
        DateTime.now().add(Duration(minutes: minutes)),
      );

  /// One-off alarm at [when] (used by snooze and "set another time today").
  Future<void> rescheduleAt(Task task, DateTime when) => _zoned(
        task: task,
        id: _id(task.id, _snoozeSlot),
        title: task.title,
        body: 'Time for your task',
        when: tz.TZDateTime.from(when, tz.local),
        payload: 'alarm:${task.id}',
      );

  /// Removes every alarm that belongs to a deleted task.
  Future<void> removeTask(int taskId) async {
    await _cancelTaskSlots(taskId);
    await cancelTimer(taskId);
  }

  Future<void> _cancelTaskSlots(int taskId) async {
    for (var slot = 0; slot <= _snoozeSlot; slot++) {
      await _plugin.cancel(_id(taskId, slot));
      await AlarmSound.cancel(_id(taskId, slot));
    }
  }

  // ----------------------------------------------------------- subtask timer

  Future<void> scheduleTimer(Task task, Subtask sub, DateTime endsAt) => _zoned(
        task: task,
        id: _id(task.id, _timerSlot),
        title: '${sub.name} finished',
        body: task.title,
        when: tz.TZDateTime.from(endsAt, tz.local),
        payload: 'timer:${task.id}:${sub.id}',
      );

  /// Cancels a pending timer alarm, or silences one that is ringing.
  Future<void> cancelTimer(int taskId) async {
    await _plugin.cancel(_id(taskId, _timerSlot));
    await AlarmSound.cancel(_id(taskId, _timerSlot));
    await AlarmSound.stop();
  }

  // ---------------------------------------------------------------- helpers

  tz.TZDateTime _nextOccurrence(int hour, int minute, {int? weekday}) {
    final now = tz.TZDateTime.now(tz.local);
    var t = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    while (!t.isAfter(now) || (weekday != null && t.weekday != weekday)) {
      t = tz.TZDateTime(tz.local, t.year, t.month, t.day + 1, hour, minute);
    }
    return t;
  }

  /// Silent on purpose: the sound is played by the native alarm (see class doc).
  NotificationDetails _details(Task task, {bool withActions = false}) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          'task_alarms_silent',
          'Task alarms',
          channelDescription: 'Shows when a task or timer is due',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          fullScreenIntent: true,
          visibility: NotificationVisibility.public,
          playSound: false,
          enableVibration: true,
          ongoing: true,
          autoCancel: false,
          // Disappears by itself after this task's ring duration.
          timeoutAfter: task.ringSeconds * 1000,
          // Buttons on the pop-up, so a task can be handled without opening the app.
          actions: withActions
              ? const [
                  AndroidNotificationAction('snooze', 'Snooze 5 min',
                      showsUserInterface: true),
                  AndroidNotificationAction('done', 'Done',
                      showsUserInterface: true),
                ]
              : null,
        ),
      );

  /// Schedules the notification (exact if allowed) and the native sound alarm.
  Future<void> _zoned({
    required Task task,
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime when,
    required String payload,
    DateTimeComponents? match,
    int repeatMs = 0,
  }) async {
    await AlarmSound.schedule(
      id: id,
      atMillis: when.millisecondsSinceEpoch,
      uri: task.soundUri,
      seconds: task.ringSeconds,
      repeatMs: repeatMs,
    );

    Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
          id,
          title,
          body,
          when,
          _details(task, withActions: payload.startsWith('alarm:')),
          androidScheduleMode: mode,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: match,
          payload: payload,
        );

    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } on PlatformException {
      await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }
}
