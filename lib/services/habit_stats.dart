import '../core/date_utils.dart';
import '../models/day_record.dart';
import '../models/task.dart';

/// Pure habit-tracking logic (no Flutter imports).

enum DayStatus {
  /// Not scheduled that day.
  none,

  /// Scheduled in the future.
  upcoming,

  /// Scheduled today, not finished yet.
  pending,

  /// Fully completed (task + all subtasks).
  done,

  /// Scheduled in the past and not completed, or skipped with "Miss today".
  missed,
}

class HabitStats {
  const HabitStats({
    required this.current,
    required this.best,
    required this.missed,
    required this.completed,
  });

  final int current;
  final int best;
  final int missed;
  final int completed;
}

DayStatus statusOn(
  Task task,
  Map<String, DayRecord> records,
  DateTime day,
  DateTime today,
) {
  if (!task.isScheduledOn(day)) return DayStatus.none;
  final rec = records[recordKey(task.id, day)];
  if (rec?.done ?? false) return DayStatus.done;
  if (rec?.skipped ?? false) return DayStatus.missed;
  final d = dateOnly(day);
  final t = dateOnly(today);
  if (d.isBefore(t)) return DayStatus.missed;
  if (d == t) return DayStatus.pending;
  return DayStatus.upcoming;
}

/// Walks from the day the task was created up to [today].
/// - a completed scheduled day extends the streak
/// - a missed scheduled day resets it
/// - days the task isn't scheduled, and a still-pending today, don't affect it
HabitStats computeStats(
  Task task,
  Map<String, DayRecord> records,
  DateTime today,
) {
  var run = 0;
  var best = 0;
  var missed = 0;
  var completed = 0;
  final last = dateOnly(today);

  for (var d = dateOnly(task.createdOn); !d.isAfter(last); d = nextDay(d)) {
    switch (statusOn(task, records, d, today)) {
      case DayStatus.done:
        run++;
        completed++;
        if (run > best) best = run;
      case DayStatus.missed:
        run = 0;
        missed++;
      case DayStatus.none:
      case DayStatus.pending:
      case DayStatus.upcoming:
        break;
    }
  }
  return HabitStats(
      current: run, best: best, missed: missed, completed: completed);
}

/// How many of the day's tasks (events excluded) were finished.
class DayTally {
  const DayTally(this.done, this.scheduled);

  final int done;
  final int scheduled;

  double get fraction => scheduled == 0 ? 0 : done / scheduled;
}

DayTally tallyOn(
  List<Task> tasks,
  Map<String, DayRecord> records,
  DateTime day,
  DateTime today,
) {
  var done = 0;
  var scheduled = 0;
  final d = dateOnly(day);
  for (final t in tasks) {
    if (t.isEvent) continue;
    if (d.isBefore(dateOnly(t.createdOn))) continue;
    final s = statusOn(t, records, d, today);
    if (s == DayStatus.none) continue;
    scheduled++;
    if (s == DayStatus.done) done++;
  }
  return DayTally(done, scheduled);
}

/// Days in a row on which every scheduled task was finished.
/// Days with nothing scheduled are skipped; a still-open today does not break it.
int dayStreak(
  List<Task> tasks,
  Map<String, DayRecord> records,
  DateTime today,
) {
  var run = 0;
  var d = dateOnly(today);
  for (var i = 0; i < 400; i++) {
    final t = tallyOn(tasks, records, d, today);
    if (t.scheduled > 0) {
      if (t.done == t.scheduled) {
        run++;
      } else if (i > 0) {
        break;
      }
    }
    d = DateTime(d.year, d.month, d.day - 1);
  }
  return run;
}
