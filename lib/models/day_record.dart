import '../core/date_utils.dart';

/// What was completed for one task on one day.
class DayRecord {
  const DayRecord({
    this.subtasksDone = const {},
    this.done = false,
    this.skipped = false,
  });

  final Set<String> subtasksDone;

  /// The task itself was marked complete for the day.
  final bool done;

  /// The user chose "Miss today": counts as missed right away (resets the streak).
  final bool skipped;

  DayRecord copyWith({Set<String>? subtasksDone, bool? done, bool? skipped}) =>
      DayRecord(
        subtasksDone: subtasksDone ?? this.subtasksDone,
        done: done ?? this.done,
        skipped: skipped ?? this.skipped,
      );

  Map<String, dynamic> toJson() => {
        'subtasksDone': subtasksDone.toList(),
        'done': done,
        'skipped': skipped,
      };

  factory DayRecord.fromJson(Map<String, dynamic> j) => DayRecord(
        subtasksDone:
            (j['subtasksDone'] as List).map((e) => e as String).toSet(),
        done: j['done'] as bool,
        skipped: (j['skipped'] as bool?) ?? false,
      );
}

/// Storage key for a task's record on a given day.
String recordKey(int taskId, DateTime day) => '${taskId}_${dayKey(day)}';
