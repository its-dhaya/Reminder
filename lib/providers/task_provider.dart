import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/task.dart';
import 'records_provider.dart';
import 'services_provider.dart';
import 'timer_provider.dart';

final tasksProvider =
    NotifierProvider<TasksNotifier, List<Task>>(TasksNotifier.new);

class TasksNotifier extends Notifier<List<Task>> {
  @override
  List<Task> build() => ref.read(storageProvider).loadTasks();

  Future<int> newId() => ref.read(storageProvider).nextId();

  /// Adds a new task or replaces the one with the same id, then (re)schedules its alarms.
  Future<void> save(Task task) async {
    final exists = state.any((t) => t.id == task.id);
    state = exists
        ? [for (final t in state) t.id == task.id ? task : t]
        : [...state, task];
    await ref.read(storageProvider).saveTasks(state);
    await ref.read(alarmServiceProvider).scheduleTask(task);

    // Added a subtask to a task already completed today: it is no longer complete.
    final records = ref.read(recordsProvider.notifier);
    final today = records.recordOn(task.id, DateTime.now());
    if (today.done && !task.allSubtasksDone(today)) {
      await records.setDone(task, false);
    }
    // Removed the subtask whose timer is running: stop that timer.
    await ref.read(timerProvider.notifier).discardIfMissing(task);
  }

  /// Deletes the task and returns a function that brings it back (alarms and history too).
  Future<Future<void> Function()> removeUndoable(Task task) async {
    final saved = ref.read(recordsProvider.notifier).forTask(task.id);
    await remove(task);
    return () async {
      await save(task);
      await ref.read(recordsProvider.notifier).restoreRecords(saved);
    };
  }

  Future<void> remove(Task task) async {
    await ref.read(timerProvider.notifier).discardForTask(task.id);
    state = state.where((t) => t.id != task.id).toList();
    await ref.read(storageProvider).saveTasks(state);
    await ref.read(alarmServiceProvider).removeTask(task.id);
    await ref.read(recordsProvider.notifier).clearTask(task.id);
  }
}
