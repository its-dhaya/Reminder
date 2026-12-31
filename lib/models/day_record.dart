import '../core/date_utils.dart';

/// What was completed for one task on one day.
class DayRecord {
  const DayRecord({
    this.subtasksDone = const {},
    this.done = false,
    this.skipped = false,
    this.count = 0,
    this.note = '',
  });

  final Set<String> subtasksDone;

  /// The task itself was marked complete for the day.
  final bool done;

  /// The user chose "Miss today": counts as missed right away (resets the streak).
  final bool skipped;

  /// Counted tasks (goal above 1): how many times it was done that day.
  final int count;

  /// Optional note for the day ("skipped, was sick").
  final String note;

  DayRecord copyWith({Set<String>? subtasksDone, bool? done, bool? skipped, int? count, String? note}) =>
      DayRecord(
        subtasksDone: subtasksDone ?? this.subtasksDone,
        done: done ?? this.done,
        skipped: skipped ?? this.skipped,
        count: count ?? this.count,
        note: note ?? this.note,
      );

  Map<String, dynamic> toJson() => {
        'subtasksDone': subtasksDone.toList(),
        'done': done,
        'skipped': skipped,
        'count': count,
        if (note.isNotEmpty) 'note': note,
      };

  factory DayRecord.fromJson(Map<String, dynamic> j) => DayRecord(
        subtasksDone:
            (j['subtasksDone'] as List).map((e) => e as String).toSet(),
        done: j['done'] as bool,
        skipped: (j['skipped'] as bool?) ?? false,
        count: (j['count'] as int?) ?? 0,
        note: (j['note'] as String?) ?? '',
      );
}

/// Storage key for a task's record on a given day.
String recordKey(int taskId, DateTime day) => '${taskId}_${dayKey(day)}';
