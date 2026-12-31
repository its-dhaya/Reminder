import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/day_record.dart';
import '../core/date_utils.dart';
import '../models/task.dart';
import 'services_provider.dart';

final recordsProvider =
    NotifierProvider<RecordsNotifier, Map<String, DayRecord>>(
        RecordsNotifier.new);

/// Per-day completion state for every task.
class RecordsNotifier extends Notifier<Map<String, DayRecord>> {
  @override
  Map<String, DayRecord> build() => ref.read(storageProvider).loadRecords();

  DayRecord recordOn(int taskId, DateTime day) =>
      state[recordKey(taskId, day)] ?? const DayRecord();

  Future<void> setSubtask(Task task, String subtaskId, bool value,
      {DateTime? day}) async {
    final d = day ?? DateTime.now();
    final rec = recordOn(task.id, d);
    final ticked = {...rec.subtasksDone};
    if (value) {
      ticked.add(subtaskId);
    } else {
      ticked.remove(subtaskId);
    }
    // Un-ticking a subtask also un-completes the task for that day.
    await _put(task.id, d,
        rec.copyWith(subtasksDone: ticked, done: value ? rec.done : false));
  }

  /// Marks the task complete. Refused while any subtask is still open.
  Future<void> setDone(Task task, bool value, {DateTime? day}) async {
    final d = day ?? DateTime.now();
    final rec = recordOn(task.id, d);
    if (value && !task.allSubtasksDone(rec)) return;
    // Counted tasks: completing fills the counter; undoing takes one step back.
    int? count;
    if (task.isCounted) {
      count = value
          ? task.target
          : (rec.count >= task.target ? task.target - 1 : rec.count);
    }
    await _put(task.id, d,
        rec.copyWith(done: value, skipped: value ? false : null, count: count));
  }

  /// Counted tasks: sets today's count (0 … target). Reaching the target completes the day.
  Future<void> setCount(Task task, int value, {DateTime? day}) async {
    final d = day ?? DateTime.now();
    final rec = recordOn(task.id, d);
    final c = value.clamp(0, task.target).toInt();
    final full = c >= task.target && task.allSubtasksDone(rec);
    await _put(task.id, d,
        rec.copyWith(count: c, done: full, skipped: full ? false : null));
  }

  /// "Miss today": the day counts as missed straight away. Undo with [value] false.
  Future<void> setSkipped(Task task, bool value, {DateTime? day}) async {
    final d = day ?? DateTime.now();
    final rec = recordOn(task.id, d);
    await _put(task.id, d,
        rec.copyWith(skipped: value, done: value ? false : rec.done));
  }

  /// Every record of one task (kept so a deleted task can be brought back).
  Map<String, DayRecord> forTask(int taskId) {
    final prefix = '${taskId}_';
    return {
      for (final e in state.entries)
        if (e.key.startsWith(prefix)) e.key: e.value,
    };
  }

  Future<void> restoreRecords(Map<String, DayRecord> records) async {
    state = {...state, ...records};
    await ref.read(storageProvider).saveRecords(state);
  }

  /// Note for one day ('' removes it).
  Future<void> setNote(Task task, String text, {DateTime? day}) async {
    final d = day ?? DateTime.now();
    await _put(task.id, d, recordOn(task.id, d).copyWith(note: text.trim()));
  }

  Future<void> clearTask(int taskId) async {
    final prefix = '${taskId}_';
    state = {
      for (final e in state.entries)
        if (!e.key.startsWith(prefix)) e.key: e.value,
    };
    await ref.read(storageProvider).saveRecords(state);
  }

  Future<void> _put(int taskId, DateTime day, DayRecord rec) async {
    state = {...state, recordKey(taskId, day): rec};
    await ref.read(storageProvider).saveRecords(state);
    // Finished (or missed) today: a snooze still waiting must not ring any more.
    if ((rec.done || rec.skipped) &&
        dateOnly(day) == dateOnly(DateTime.now())) {
      try {
        await ref.read(alarmServiceProvider).cancelSnooze(taskId);
      } catch (_) {}
    }
  }
}
