import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/date_utils.dart';
import '../../core/task_icons.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/day_record.dart';
import '../../models/task.dart';
import '../../providers/records_provider.dart';
import '../../providers/services_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/task_provider.dart';
import '../../services/device_bridge.dart';
import '../../services/ringtone_picker.dart';
import '../task_detail/task_detail_screen.dart';

/// Opens when a task is due. Actions: Done, Snooze, Set another time today, Miss today.
/// The sound keeps ringing until one of them is chosen (back button is blocked).
class AlarmScreen extends ConsumerStatefulWidget {
  const AlarmScreen({super.key, required this.taskId});

  final int taskId;

  @override
  ConsumerState<AlarmScreen> createState() => _AlarmScreenState();
}

class _AlarmScreenState extends ConsumerState<AlarmScreen> {
  late int _snoozeMinutes = ref.read(settingsProvider).snoozeMinutes;

  /// The sound is played by the native alarm service. Leaving this page
  /// (Done / Snooze / Set another time) silences it.
  @override
  void dispose() {
    AlarmSound.stop();
    super.dispose();
  }

  /// Back to Home, then send the app to the background so it does not stay open
  /// over the lock screen after the alarm has been handled.
  void _close() {
    Navigator.of(context).popUntil((r) => r.isFirst);
    DeviceBridge.moveToBack();
  }

  /// Done: finishes simple tasks right away. Tasks with subtasks open their
  /// checklist, since every subtask has to be completed first.
  Future<void> _done(Task task) async {
    await ref.read(alarmServiceProvider).dismiss(task);
    final record =
        ref.read(recordsProvider)[recordKey(task.id, DateTime.now())] ??
            const DayRecord();

    if (task.allSubtasksDone(record)) {
      await ref.read(recordsProvider.notifier).setDone(task, true);
      if (mounted) _close();
    } else if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          settings: RouteSettings(name: 'detail:${task.id}'),
          builder: (_) => TaskDetailScreen(taskId: task.id),
        ),
      );
    }
  }

  Future<void> _snooze(Task task) async {
    final messenger = ScaffoldMessenger.of(context);
    final alarms = ref.read(alarmServiceProvider);
    await alarms.dismiss(task);
    await alarms.snooze(task, _snoozeMinutes);
    if (!mounted) return;
    _close();
    messenger.showSnackBar(
        SnackBar(content: Text('Snoozed for $_snoozeMinutes minutes')));
  }

  /// Same task, another time later today.
  Future<void> _reschedule(Task task) async {
    final messenger = ScaffoldMessenger.of(context);
    final alarms = ref.read(alarmServiceProvider);
    final now = DateTime.now();

    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(minutes: 30))),
    );
    if (picked == null) return;

    final when =
        DateTime(now.year, now.month, now.day, picked.hour, picked.minute);
    if (!when.isAfter(now)) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Pick a later time today')));
      return;
    }

    await alarms.dismiss(task);
    await alarms.rescheduleAt(task, when);
    if (!mounted) return;
    _close();
    messenger.showSnackBar(SnackBar(
        content: Text('Moved to ${formatClock(picked.hour, picked.minute)}')));
  }

  /// Can't do it today: the day counts as missed and the alarm stops.
  Future<void> _missToday(Task task) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Miss today?'),
        content: const Text(
            'Today will count as missed for this habit and the streak resets.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.missed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Miss today'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final messenger = ScaffoldMessenger.of(context);
    await ref.read(alarmServiceProvider).dismiss(task);
    await ref.read(recordsProvider.notifier).setSkipped(task, true);
    if (!mounted) return;
    _close();
    messenger
        .showSnackBar(const SnackBar(content: Text('Marked as missed today')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final task = taskById(ref.watch(tasksProvider), widget.taskId);

    if (task == null) {
      return Scaffold(
        body: Center(
          child: FilledButton(onPressed: _close, child: const Text('Close')),
        ),
      );
    }

    final icon = pickedIconOf(task) ?? Icons.alarm;
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight - 40),
                child: FadeSlideIn(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      HeroCard(
                        padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
                        child: Column(
                          children: [
                            PulseRing(
                              size: 150,
                              child: Container(
                                width: 84,
                                height: 84,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: context.pal.surface.withAlpha(220),
                                ),
                                child: Icon(icon,
                                    size: 40, color: context.pal.accent),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(task.timeLabel,
                                style: theme.textTheme.displayMedium
                                    ?.copyWith(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 6),
                            Text(task.title,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.headlineSmall),
                            if (task.type == TaskType.birthday) ...[
                              const SizedBox(height: 8),
                              Text(
                                task.ageOn(DateTime.now()) != null
                                    ? 'Turns ${task.ageOn(DateTime.now())} today'
                                    : 'Birthday today',
                                style: TextStyle(color: context.pal.muted),
                              ),
                            ],
                            if (task.hasSubtasks) ...[
                              const SizedBox(height: 8),
                              Text('${task.subtasks.length} subtasks to finish',
                                  style: TextStyle(color: context.pal.muted)),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      Column(
                        children: [
                          // 1. Done
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(60)),
                            onPressed: () => _done(task),
                            icon: const Icon(Icons.check),
                            label: const Text('Done'),
                          ),
                          const SizedBox(height: 16),
                          // 2. Snooze (5 or 10 minutes)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (final m in const [5, 10, 15])
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 4),
                                  child: SoftPill(
                                    label: '$m min',
                                    selected: _snoozeMinutes == m,
                                    onTap: () =>
                                        setState(() => _snoozeMinutes = m),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            style: softButtonStyle(context).merge(
                                FilledButton.styleFrom(
                                    minimumSize: const Size.fromHeight(54))),
                            onPressed: () => _snooze(task),
                            icon: const Icon(Icons.snooze),
                            label: Text('Snooze $_snoozeMinutes min'),
                          ),
                          const SizedBox(height: 10),
                          // 3. Another time today
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(54)),
                            onPressed: () => _reschedule(task),
                            icon: const Icon(Icons.schedule),
                            label: const Text('Set another time today'),
                          ),
                          if (!task.isEvent) ...[
                            const SizedBox(height: 10),
                            // 4. Miss today (red)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(54),
                                foregroundColor: AppColors.missed,
                                backgroundColor: AppColors.missedSoft,
                                side: const BorderSide(color: AppColors.missed),
                              ),
                              onPressed: () => _missToday(task),
                              icon: const Icon(Icons.event_busy),
                              label: const Text('Miss today'),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
