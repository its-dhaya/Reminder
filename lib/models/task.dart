import '../core/date_utils.dart';
import 'day_record.dart';
import 'subtask.dart';

enum Repeat { once, daily, weekdays }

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
    }
  }

  /// Is this task due on [day]?
  bool isScheduledOn(DateTime day) {
    final d = dateOnly(day);
    if (d.isBefore(dateOnly(createdOn))) return false;
    switch (repeat) {
      case Repeat.once:
        final when = date;
        return when != null && dateOnly(when) == d;
      case Repeat.daily:
        return true;
      case Repeat.weekdays:
        return days.contains(d.weekday);
    }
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
      );
}

/// Finds a task by id, or null if it was deleted.
Task? taskById(List<Task> tasks, int id) {
  for (final t in tasks) {
    if (t.id == id) return t;
  }
  return null;
}
