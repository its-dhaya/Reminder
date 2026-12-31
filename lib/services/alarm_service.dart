import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/date_utils.dart';
import '../models/subtask.dart';
import '../models/task.dart';
import 'background_actions.dart';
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

  /// Length of the notification's Snooze button (Settings changes it).
  int snoozeMinutes = 5;

  static const _snoozeSlot = 8;
  static const _timerSlot = 9;
  static const _dayMs = 24 * 60 * 60 * 1000;
  static const _weekMs = 7 * _dayMs;

  int _id(int taskId, int slot) => taskId * 10 + slot;

  /// Ids for the extra daily times: 500000000 + task * 100 + index * 8 + weekday
  /// (weekday 0 = every day). Up to 4 extra times.
  static const _maxExtra = 4;
  int _extraId(int taskId, int index, int weekday) =>
      500000000 + taskId * 100 + index * 8 + weekday;

  Future<void> _scheduleExtras(Task task) async {
    if (task.repeat != Repeat.daily && task.repeat != Repeat.weekdays) return;
    for (var i = 0; i < task.extraTimes.length && i < _maxExtra; i++) {
      final h = task.extraTimes[i] ~/ 60;
      final m = task.extraTimes[i] % 60;
      if (task.repeat == Repeat.daily) {
        await _zoned(
          task: task,
          id: _extraId(task.id, i, 0),
          title: task.title,
          body: 'Time for your task',
          when: _nextOccurrence(h, m),
          payload: 'alarm:${task.id}',
          match: DateTimeComponents.time,
          repeatMs: _dayMs,
        );
      } else {
        for (final wd in task.days) {
          await _zoned(
            task: task,
            id: _extraId(task.id, i, wd),
            title: task.title,
            body: 'Time for your task',
            when: _nextOccurrence(h, m, weekday: wd),
            payload: 'alarm:${task.id}',
            match: DateTimeComponents.dayOfWeekAndTime,
            repeatMs: _weekMs,
          );
        }
      }
    }
  }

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
          onResponse(payload, (action == null || action.isEmpty) ? null : action);
        }
      },
      // "Done" on a task without subtasks runs here, without opening the app.
      onDidReceiveBackgroundNotificationResponse: notificationBackground,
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

    // Paused (holiday): Android cannot skip days of a repeating alarm, so the
    // repeating alarms stay cancelled and only the first occurrence after the
    // pause is armed. Opening the app (or handling that alarm) re-arms the
    // normal repeating alarms.
    if (task.hasActivePause &&
        (task.repeat == Repeat.daily || task.repeat == Repeat.weekdays)) {
      final next = task.upcoming(DateTime.now(), count: 1);
      if (next.isNotEmpty) {
        await _zoned(
          task: task,
          id: _id(task.id, 0),
          title: task.title,
          body: body,
          when: tz.TZDateTime.from(next.first, tz.local),
          payload: payload,
        );
      }
      return;
    }

    await _scheduleExtras(task);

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
          // One-time events can also warn the evening before.
          if (task.isEvent && task.headsUp) {
            final eve = DateTime(when.year, when.month, when.day - 1, 20, 0);
            if (eve.isAfter(DateTime.now())) await _headsUp(task, 3, eve, when);
          }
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
      case Repeat.monthly:
      case Repeat.yearly:
        await _scheduleDated(task);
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

  // ----------------------------------------------------- monthly / yearly

  /// Android cannot repeat "every month" or "every year" by itself, so the next
  /// three occurrences are scheduled up front (slots 0-2) and topped up every
  /// time the app opens or an alarm is handled. Slots 3-4 hold the evening-before
  /// heads-up notifications for the next two occurrences.
  Future<void> _scheduleDated(Task task) async {
    for (var slot = 0; slot <= 4; slot++) {
      await _plugin.cancel(_id(task.id, slot));
      await AlarmSound.cancel(_id(task.id, slot));
    }
    final now = DateTime.now();
    final times = task.upcoming(now, count: 3);

    for (var i = 0; i < times.length; i++) {
      await _zoned(
        task: task,
        id: _id(task.id, i),
        title: task.title,
        body: _eventBody(task, times[i]),
        when: tz.TZDateTime.from(times[i], tz.local),
        payload: 'alarm:${task.id}',
      );
    }

    if (!task.headsUp) return;
    var slot = 3;
    for (final t in times.take(2)) {
      final eve = DateTime(t.year, t.month, t.day - 1, 20, 0);
      if (eve.isAfter(now)) await _headsUp(task, slot, eve, t);
      slot++;
    }
  }

  /// Re-checks every monthly / yearly event. Called each time the app starts.
  Future<void> refreshDated(List<Task> tasks) async {
    for (final t in tasks) {
      if (t.repeat == Repeat.monthly || t.repeat == Repeat.yearly) {
        await _scheduleDated(t);
      } else if (t.pausedUntil != null) {
        // Paused (or just resumed) tasks: arm the right alarms for today.
        await scheduleTask(t);
      }
    }
  }

  String _eventBody(Task task, DateTime at) {
    final age = task.ageOn(at);
    if (task.type == TaskType.birthday) {
      return age != null ? 'Turns $age today' : 'Birthday today';
    }
    return 'Reminder for today';
  }

  /// A quiet notification (no alarm, no full screen) the evening before.
  Future<void> _headsUp(Task task, int slot, DateTime when, DateTime event) async {
    final age = task.ageOn(event);
    final time = formatClock(task.hour, task.minute);
    final body = age != null ? 'Turns $age tomorrow · $time' : 'Tomorrow at $time';
    final at = tz.TZDateTime.from(when, tz.local);

    Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
          _id(task.id, slot),
          'Tomorrow: ${task.title}',
          body,
          at,
          const NotificationDetails(
            android: AndroidNotificationDetails(
              'event_heads_up',
              'Event heads-up',
              channelDescription: 'A quiet reminder the evening before an event',
              importance: Importance.high,
              priority: Priority.high,
            ),
          ),
          androidScheduleMode: mode,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: 'headsup:${task.id}',
        );

    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } on PlatformException {
      await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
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

  /// Rings a sample alarm in 10 seconds (Settings → Test alarm). It uses its own
  /// notification id and does nothing when tapped, so it never touches real tasks.
  Future<void> scheduleTest() async {
    final task = Task(
      id: 90000000,
      title: 'Test alarm',
      hour: 0,
      minute: 0,
      repeat: Repeat.once,
      createdOn: DateTime.now(),
      ringSeconds: 15,
    );
    await _zoned(
      task: task,
      id: 900000000,
      title: 'Test alarm',
      body: 'If you can hear this, your alarms work.',
      when: tz.TZDateTime.from(
          DateTime.now().add(const Duration(seconds: 10)), tz.local),
      payload: 'test',
    );
  }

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
    for (var i = 0; i < _maxExtra; i++) {
      for (var wd = 0; wd <= 7; wd++) {
        await _plugin.cancel(_extraId(taskId, i, wd));
        await AlarmSound.cancel(_extraId(taskId, i, wd));
      }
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
  /// Cancels a pending snooze (the task was finished before it rang again).
  Future<void> cancelSnooze(int taskId) async {
    await _plugin.cancel(_id(taskId, _snoozeSlot));
    await AlarmSound.cancel(_id(taskId, _snoozeSlot));
  }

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
          // Buttons on the pop-up. "Done" only opens the app when the task has
          // subtasks (so they can be ticked); otherwise it completes silently.
          actions: withActions
              ? [
                  // Silent: runs in the background (background_actions.dart).
                  AndroidNotificationAction('snooze', 'Snooze $snoozeMinutes min',
                      showsUserInterface: false, cancelNotification: true),
                  AndroidNotificationAction('done', 'Done',
                      showsUserInterface: task.hasSubtasks,
                      cancelNotification: true),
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
