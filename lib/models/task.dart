import 'dart:math' as math;

import '../core/date_utils.dart';
import 'day_record.dart';
import 'subtask.dart';

enum Repeat { once, daily, weekdays, monthly, yearly }

/// A normal task, an event (Events tab), or a birthday (older events that show an age).
enum TaskType { task, birthday, event }

class Task {
  const Task({
    required this.id,
    required this.title,
    required this.hour,
    required this.minute,
    required this.repeat,
    this.days = const {},
    this.date,
    required this.createdOn,
    this.subtasks = const [],
    this.soundUri,
    this.soundName,
    this.ringSeconds = 120,
    this.type = TaskType.task,
    this.birthYear,
    this.headsUp = false,
    this.icon,
    this.pausedFrom,
    this.pausedUntil,
    this.target = 1,
    this.extraTimes = const [],
    this.pinned = false,
  });

  final int id;
  final String title;
  final int hour;
  final int minute;
  final Repeat repeat;

  /// Weekdays (1 = Mon … 7 = Sun) when [repeat] is [Repeat.weekdays].
  final Set<int> days;

  /// The single date when [repeat] is [Repeat.once].
  final DateTime? date;

  /// Day the task was created; days before this are never "missed".
  final DateTime createdOn;

  final List<Subtask> subtasks;

  /// Alarm sound as an Android content URI. null = the phone's default alarm sound.
  final String? soundUri;

  /// Display name of [soundUri].
  final String? soundName;

  /// How long the alarm rings before it stops by itself.
  final int ringSeconds;

  final TaskType type;

  /// Birthdays only: the year of birth, so the age can be shown. null = hidden.
  final int? birthYear;

  /// Events only: also send a quiet notification the evening before (8 PM).
  final bool headsUp;

  /// Key into taskIcons (core/task_icons.dart). null = no icon picked.
  final String? icon;

  /// Pause (holiday / sick days): from [pausedFrom] to [pausedUntil], both
  /// included. In that range the task is not scheduled, so nothing rings and
  /// the streak neither grows nor breaks.
  final DateTime? pausedFrom;
  final DateTime? pausedUntil;

  /// Times it must be done per day. 1 = a normal task, more = a counted habit
  /// (8 glasses of water).
  final int target;

  /// More reminder times each day, as minutes after midnight (daily / custom days only).
  final List<int> extraTimes;

  bool get isCounted => target > 1;

  /// Pinned tasks are listed first on Home.
  final bool pinned;

  Task withPinned(bool value) => Task(
        id: id,
        title: title,
        hour: hour,
        minute: minute,
        repeat: repeat,
        days: days,
        date: date,
        createdOn: createdOn,
        subtasks: subtasks,
        soundUri: soundUri,
        soundName: soundName,
        ringSeconds: ringSeconds,
        type: type,
        birthYear: birthYear,
        headsUp: headsUp,
        icon: icon,
        pausedFrom: pausedFrom,
        pausedUntil: pausedUntil,
        target: target,
        extraTimes: extraTimes,
        pinned: value,
      );

  bool isPausedOn(DateTime day) {
    final a = pausedFrom, b = pausedUntil;
    if (a == null || b == null) return false;
    final d = dateOnly(day);
    return !d.isBefore(dateOnly(a)) && !d.isAfter(dateOnly(b));
  }

  /// Paused today or in the future.
  bool get hasActivePause {
    final b = pausedUntil;
    return b != null && !dateOnly(b).isBefore(dateOnly(DateTime.now()));
  }

  /// Copy with a new pause range (null, null = resume).
  Task withPause(DateTime? from, DateTime? until) => Task(
        id: id,
        title: title,
        hour: hour,
        minute: minute,
        repeat: repeat,
        days: days,
        date: date,
        createdOn: createdOn,
        subtasks: subtasks,
        soundUri: soundUri,
        soundName: soundName,
        ringSeconds: ringSeconds,
        type: type,
        birthYear: birthYear,
        headsUp: headsUp,
        icon: icon,
        pausedFrom: from,
        pausedUntil: until,
        target: target,
        extraTimes: extraTimes,
        pinned: pinned,
      );

  /// Everything created on the Events tab (one-time, monthly or yearly).
  bool get isEvent =>
      type != TaskType.task ||
      repeat == Repeat.monthly ||
      repeat == Repeat.yearly;

  /// Age turned on [day], or null when no birth year is stored.
  int? ageOn(DateTime day) => birthYear == null ? null : day.year - birthYear!;

  bool get hasSubtasks => subtasks.isNotEmpty;

  String get timeLabel => formatClock(hour, minute);

  String get repeatLabel {
    switch (repeat) {
      case Repeat.once:
        final d = date;
        return d == null
            ? 'Once'
            : 'Once · ${d.day} ${monthNames[d.month - 1]}';
      case Repeat.daily:
        return 'Every day';
      case Repeat.weekdays:
        final sorted = days.toList()..sort();
        return sorted.map((d) => weekdayShort[d - 1]).join(', ');
      case Repeat.monthly:
        final d = date;
        return d == null ? 'Every month' : 'Every month · ${ordinal(d.day)}';
      case Repeat.yearly:
        final d = date;
        return d == null
            ? 'Every year'
            : 'Every year · ${d.day} ${monthNames[d.month - 1]}';
    }
  }

  /// Is this task due on [day]?
  bool isScheduledOn(DateTime day) {
    final d = dateOnly(day);
    if (d.isBefore(dateOnly(createdOn))) return false;
    if (isPausedOn(d)) return false;
    switch (repeat) {
      case Repeat.once:
        final when = date;
        return when != null && dateOnly(when) == d;
      case Repeat.daily:
        return true;
      case Repeat.weekdays:
        return days.contains(d.weekday);
      case Repeat.monthly:
        final a = date;
        if (a == null || d.isBefore(dateOnly(a))) return false;
        return d.day == math.min(a.day, daysInMonth(d.year, d.month));
      case Repeat.yearly:
        final a = date;
        if (a == null || d.isBefore(dateOnly(a)) || d.month != a.month) {
          return false;
        }
        // 29 Feb falls back to 28 Feb in years that have no leap day.
        final day =
            (a.month == 2 && a.day == 29 && !isLeapYear(d.year)) ? 28 : a.day;
        return d.day == day;
    }
  }

  /// The next [count] moments (after [now]) this task is due.
  List<DateTime> upcoming(DateTime now, {int count = 3}) {
    final out = <DateTime>[];
    var d = dateOnly(now);
    for (var i = 0; i < 1200 && out.length < count; i++) {
      if (isScheduledOn(d)) {
        final at = DateTime(d.year, d.month, d.day, hour, minute);
        if (at.isAfter(now)) out.add(at);
      }
      d = nextDay(d);
    }
    return out;
  }

  /// True when every subtask is ticked in [record] (also true with no subtasks).
  bool allSubtasksDone(DayRecord record) =>
      subtasks.every((s) => record.subtasksDone.contains(s.id));

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'hour': hour,
        'minute': minute,
        'repeat': repeat.name,
        'days': days.toList(),
        'date': date?.toIso8601String(),
        'createdOn': createdOn.toIso8601String(),
        'subtasks': subtasks.map((s) => s.toJson()).toList(),
        'soundUri': soundUri,
        'soundName': soundName,
        'ringSeconds': ringSeconds,
        'type': type.name,
        'birthYear': birthYear,
        'headsUp': headsUp,
        'icon': icon,
        'pausedFrom': pausedFrom?.toIso8601String(),
        'pausedUntil': pausedUntil?.toIso8601String(),
        'target': target,
        'extraTimes': extraTimes,
        'pinned': pinned,
      };

  factory Task.fromJson(Map<String, dynamic> j) => Task(
        id: j['id'] as int,
        title: j['title'] as String,
        hour: j['hour'] as int,
        minute: j['minute'] as int,
        repeat: Repeat.values.byName(j['repeat'] as String),
        days: (j['days'] as List).map((e) => e as int).toSet(),
        date: j['date'] == null ? null : DateTime.parse(j['date'] as String),
        createdOn: DateTime.parse(j['createdOn'] as String),
        subtasks: (j['subtasks'] as List)
            .map((e) => Subtask.fromJson(e as Map<String, dynamic>))
            .toList(),
        soundUri: j['soundUri'] as String?,
        soundName: j['soundName'] as String?,
        ringSeconds: (j['ringSeconds'] as int?) ?? 120,
        type: TaskType.values.asNameMap()[j['type']] ?? TaskType.task,
        birthYear: j['birthYear'] as int?,
        headsUp: (j['headsUp'] as bool?) ?? false,
        icon: j['icon'] as String?,
        pausedFrom: j['pausedFrom'] == null
            ? null
            : DateTime.parse(j['pausedFrom'] as String),
        pausedUntil: j['pausedUntil'] == null
            ? null
            : DateTime.parse(j['pausedUntil'] as String),
        target: (j['target'] as int?) ?? 1,
        extraTimes: ((j['extraTimes'] as List?) ?? const [])
            .map((e) => e as int)
            .toList(),
        pinned: (j['pinned'] as bool?) ?? false,
      );
}

/// Finds a task by id, or null if it was deleted.
Task? taskById(List<Task> tasks, int id) {
  for (final t in tasks) {
    if (t.id == id) return t;
  }
  return null;
}
