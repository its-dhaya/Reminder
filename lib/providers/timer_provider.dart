import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/active_timer.dart';
import '../models/subtask.dart';
import '../models/task.dart';
import '../services/ringtone_picker.dart';
import 'records_provider.dart';
import 'services_provider.dart';
import 'task_provider.dart';

class TimerState {
  const TimerState({this.active, this.remaining = 0, this.ringing});

  /// Timer currently counting down.
  final ActiveTimer? active;
  final int remaining;

  /// A timer that just finished and whose alarm is still sounding.
  final ActiveTimer? ringing;
}

final timerProvider =
    NotifierProvider<TimerNotifier, TimerState>(TimerNotifier.new);

/// One subtask timer at a time. The end time is stored and an alarm is
/// scheduled for it, so it still rings if the app is in the background.
/// Finishing (or stopping early) marks the subtask done for today.
class TimerNotifier extends Notifier<TimerState> {
  Timer? _ticker;

  @override
  TimerState build() {
    ref.onDispose(() => _ticker?.cancel());

    final saved = ref.read(storageProvider).loadTimer();
    if (saved == null) return const TimerState();

    final left = _secondsLeft(saved);
    if (left > 0) {
      Future.microtask(_startTicker);
      return TimerState(active: saved, remaining: left);
    }
    // Finished while the app was closed: count it and silence any leftover alarm.
    Future.microtask(() => _finishSilently(saved));
    return const TimerState();
  }

  int _secondsLeft(ActiveTimer t) =>
      (t.endsAt.difference(DateTime.now()).inMilliseconds / 1000).ceil();

  Future<void> start(Task task, Subtask sub) async {
    if (state.active != null) return;
    await dismissRinging();
    final t = ActiveTimer(
      taskId: task.id,
      subtaskId: sub.id,
      endsAt: DateTime.now().add(Duration(seconds: sub.seconds)),
    );
    await ref.read(storageProvider).saveTimer(t);
    await ref.read(alarmServiceProvider).scheduleTimer(task, sub, t.endsAt);
    state = TimerState(active: t, remaining: sub.seconds);
    _startTicker();
  }

  /// Stop early: no alarm, and the subtask counts as done.
  Future<void> stop() async {
    final t = state.active;
    if (t == null) return;
    _ticker?.cancel();
    await ref.read(alarmServiceProvider).cancelTimer(t.taskId);
    await ref.read(storageProvider).saveTimer(null);
    state = const TimerState();
    await _markDone(t);
  }

  /// The running timer belongs to a subtask that was just removed from [task]:
  /// drop it quietly (no alarm, nothing counted).
  Future<void> discardIfMissing(Task task) async {
    final a = state.active;
    if (a == null || a.taskId != task.id) return;
    if (task.subtasks.any((s) => s.id == a.subtaskId)) return;
    await _discard(a);
  }

  /// The task was deleted while one of its timers was running.
  Future<void> discardForTask(int taskId) async {
    final a = state.active;
    if (a != null && a.taskId == taskId) await _discard(a);
  }

  Future<void> _discard(ActiveTimer a) async {
    _ticker?.cancel();
    await ref.read(alarmServiceProvider).cancelTimer(a.taskId);
    await ref.read(storageProvider).saveTimer(null);
    state = TimerState(ringing: state.ringing);
  }

  /// Silences the alarm of a timer that ran out.
  Future<void> dismissRinging() async {
    final r = state.ringing;
    if (r == null) return;
    await AlarmSound.stop();
    await ref.read(alarmServiceProvider).cancelTimer(r.taskId);
    state = TimerState(active: state.active, remaining: state.remaining);
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    final t = state.active;
    if (t == null) return;
    final left = _secondsLeft(t);
    if (left > 0) {
      state = TimerState(active: t, remaining: left, ringing: state.ringing);
    } else {
      _finish(t);
    }
  }

  /// Time ran out: the scheduled alarm sounds; the user silences it from the banner.
  Future<void> _finish(ActiveTimer t) async {
    _ticker?.cancel();
    await ref.read(storageProvider).saveTimer(null);
    state = TimerState(ringing: t);
    await _markDone(t);
  }

  Future<void> _finishSilently(ActiveTimer t) async {
    await ref.read(storageProvider).saveTimer(null);
    await ref.read(alarmServiceProvider).cancelTimer(t.taskId);
    await _markDone(t);
  }

  Future<void> _markDone(ActiveTimer t) async {
    final task = taskById(ref.read(tasksProvider), t.taskId);
    if (task == null) return;
    await ref.read(recordsProvider.notifier).setSubtask(task, t.subtaskId, true);
  }
}
