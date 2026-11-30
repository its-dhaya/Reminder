import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/day_record.dart';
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
    await _put(
        task.id, d, rec.copyWith(done: value, skipped: value ? false : null));
  }

  /// "Miss today": the day counts as missed straight away. Undo with [value] false.
  Future<void> setSkipped(Task task, bool value, {DateTime? day}) async {
    final d = day ?? DateTime.now();
    final rec = recordOn(task.id, d);
    await _put(task.id, d,
        rec.copyWith(skipped: value, done: value ? false : rec.done));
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
  }
}
