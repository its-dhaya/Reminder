import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/date_utils.dart';
import '../../core/task_icons.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/day_record.dart';
import '../../models/subtask.dart';
import '../../models/task.dart';
import '../../providers/records_provider.dart';
import '../../providers/task_provider.dart';
import '../../providers/timer_provider.dart';
import '../add_task/add_task_screen.dart';
import '../events/add_event_screen.dart';
import 'widgets/ringing_banner.dart';

/// Today's checklist for one task: run each subtask's timer, then complete the task.
class TaskDetailScreen extends ConsumerWidget {
  const TaskDetailScreen({super.key, required this.taskId});

  final int taskId;

  Future<void> _delete(BuildContext context, WidgetRef ref, Task task) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete task?'),
        content: Text('"${task.title}" and its history will be removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final undo = await ref.read(tasksProvider.notifier).removeUndoable(task);
    if (context.mounted) Navigator.of(context).pop();
    showUndoDelete(messenger, task.title, undo);
  }

  Future<void> _editNote(BuildContext context, WidgetRef ref, Task task,
      DayRecord record) async {
    final c = TextEditingController(text: record.note);
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Note for today'),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLines: 3,
          maxLength: 200,
          decoration: const InputDecoration(hintText: 'e.g. skipped, was sick'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(c.text),
              child: const Text('Save')),
        ],
      ),
    );
    c.dispose();
    if (text == null) return;
    await ref.read(recordsProvider.notifier).setNote(task, text);
  }

  /// Saves a copy (own id, fresh subtask ids) and opens it for renaming.
  Future<void> _duplicate(BuildContext context, WidgetRef ref, Task task) async {
    final notifier = ref.read(tasksProvider.notifier);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final copy = Task(
      id: await notifier.newId(),
      title: '${task.title} (copy)',
      hour: task.hour,
      minute: task.minute,
      repeat: task.repeat,
      days: task.days,
      date: task.date,
      createdOn: dateOnly(DateTime.now()),
      subtasks: [
        for (var i = 0; i < task.subtasks.length; i++)
          Subtask(
            id: '${stamp}_$i',
            name: task.subtasks[i].name,
            seconds: task.subtasks[i].seconds,
          ),
      ],
      soundUri: task.soundUri,
      soundName: task.soundName,
      ringSeconds: task.ringSeconds,
      icon: task.icon,
      target: task.target,
      extraTimes: task.extraTimes,
    );
    await notifier.save(copy);
    if (!context.mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AddTaskScreen(existing: copy)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final task = taskById(ref.watch(tasksProvider), taskId);
    if (task == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This task no longer exists.')),
      );
    }

    final now = DateTime.now();
    final record = ref.watch(recordsProvider)[recordKey(task.id, now)] ??
        const DayRecord();
    final timer = ref.watch(timerProvider);
    final dueToday = task.isScheduledOn(now);
    final canComplete = dueToday && task.allSubtasksDone(record);

    // The subtask of this task whose timer is counting down right now (if any).
    Subtask? activeSub;
    if (timer.active?.taskId == task.id) {
      for (final s in task.subtasks) {
        if (s.id == timer.active?.subtaskId) activeSub = s;
      }
    }

    String? hint;
    if (task.isPausedOn(now)) {
      hint = 'Paused for now. Resume it from the Habits tab.';
    } else if (!dueToday) {
      hint = 'This task is not scheduled for today.';
    } else if (record.skipped) {
      hint = 'Marked as missed today.';
    } else if (!record.done && !task.allSubtasksDone(record)) {
      hint = 'Finish all subtasks to complete the task.';
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(task.title),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => task.isEvent
                    ? AddEventScreen(existing: task)
                    : AddTaskScreen(existing: task),
              ),
            ),
          ),
          if (!task.isEvent)
            IconButton(
              tooltip: task.pinned ? 'Unpin' : 'Pin to top',
              icon: Icon(task.pinned ? Icons.push_pin : Icons.push_pin_outlined),
              onPressed: () => ref
                  .read(tasksProvider.notifier)
                  .save(task.withPinned(!task.pinned)),
            ),
          if (!task.isEvent)
            IconButton(
              tooltip: 'Duplicate',
              icon: const Icon(Icons.copy_outlined),
              onPressed: () => _duplicate(context, ref, task),
            ),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(context, ref, task),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const RingingBanner(),
          HeroCard(
            child: Row(
              children: [
                if (pickedIconOf(task) != null) ...[
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: context.pal.surface.withAlpha(210),
                    ),
                    child: Icon(pickedIconOf(task), color: hueFor(task.id)),
                  ),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(task.timeLabel,
                          style: theme.textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(task.repeatLabel,
                          style: TextStyle(color: context.pal.muted)),
                    ],
                  ),
                ),
                if (task.hasSubtasks)
                  RingProgress(
                    size: 72,
                    stroke: 8,
                    value: record.subtasksDone
                            .where((id) => task.subtasks.any((s) => s.id == id))
                            .length /
                        task.subtasks.length,
                    child: Text(
                      '${record.subtasksDone.where((id) => task.subtasks.any((s) => s.id == id)).length}/${task.subtasks.length}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
              ],
            ),
          ),
          if (!task.isEvent) ...[
            const SizedBox(height: 12),
            Panel(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _editNote(context, ref, task, record),
                child: Row(
                  children: [
                    Icon(Icons.edit_note, color: context.pal.muted),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        record.note.isEmpty ? 'Add a note for today' : record.note,
                        style: TextStyle(
                            color: record.note.isEmpty
                                ? context.pal.muted
                                : theme.colorScheme.onSurface),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (task.isCounted) ...[
            const SizedBox(height: 12),
            Panel(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton.outlined(
                    onPressed: dueToday && record.count > 0
                        ? () => ref
                            .read(recordsProvider.notifier)
                            .setCount(task, record.count - 1)
                        : null,
                    icon: const Icon(Icons.remove),
                  ),
                  Column(
                    children: [
                      Text('${record.count} / ${task.target}',
                          style: theme.textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.w800)),
                      Text('today', style: TextStyle(color: context.pal.muted)),
                    ],
                  ),
                  IconButton.filled(
                    onPressed: dueToday && record.count < task.target
                        ? () => ref
                            .read(recordsProvider.notifier)
                            .setCount(task, record.count + 1)
                        : null,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ),
          ],
          if (activeSub != null) ...[
            const SizedBox(height: 12),
            _TimerHero(sub: activeSub, remaining: timer.remaining),
          ],
          if (task.hasSubtasks) ...[
            const SectionLabel('Subtasks'),
            for (final sub in task.subtasks)
              _SubtaskRow(
                task: task,
                sub: sub,
                done: record.subtasksDone.contains(sub.id),
                timer: timer,
              ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hint != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(hint,
                      style: TextStyle(color: context.pal.muted)),
                ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52)),
                icon: Icon(record.done ? Icons.check_circle : Icons.check),
                label: Text(record.done ? 'Completed today' : 'Mark task complete'),
                onPressed: (!record.done && !record.skipped && canComplete)
                    ? () async {
                        await ref
                            .read(recordsProvider.notifier)
                            .setDone(task, true);
                        if (context.mounted) Navigator.of(context).pop();
                      }
                    : null,
              ),
              if (record.done)
                TextButton(
                  onPressed: () =>
                      ref.read(recordsProvider.notifier).setDone(task, false),
                  child: const Text('Undo'),
                ),
              if (dueToday && record.skipped)
                TextButton(
                  onPressed: () =>
                      ref.read(recordsProvider.notifier).setSkipped(task, false),
                  child: const Text('Undo miss'),
                ),
              if (dueToday && !record.done && !record.skipped)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: AppColors.missed),
                  onPressed: () =>
                      ref.read(recordsProvider.notifier).setSkipped(task, true),
                  child: const Text('Miss today'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubtaskRow extends ConsumerWidget {
  const _SubtaskRow({
    required this.task,
    required this.sub,
    required this.done,
    required this.timer,
  });

  final Task task;
  final Subtask sub;
  final bool done;
  final TimerState timer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final running =
        timer.active?.taskId == task.id && timer.active?.subtaskId == sub.id;
    final otherRunning = timer.active != null && !running;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
        // Plain subtasks can be ticked by tapping anywhere on the row.
        onTap: sub.hasTimer
            ? null
            : () => ref
                .read(recordsProvider.notifier)
                .setSubtask(task, sub.id, !done),
        child: Row(
          children: [
            Checkbox(
              value: done,
              onChanged: running
                  ? null
                  : (v) => ref
                      .read(recordsProvider.notifier)
                      .setSubtask(task, sub.id, v ?? false),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    sub.name,
                    style: theme.textTheme.titleMedium?.copyWith(
                      decoration: done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (sub.hasTimer) ...[
                    const SizedBox(height: 2),
                    Text(
                      running
                          ? '${formatDuration(timer.remaining)} left'
                          : formatDuration(sub.seconds),
                      style: running
                          ? theme.textTheme.titleMedium
                              ?.copyWith(color: context.pal.accent)
                          : TextStyle(color: context.pal.muted),
                    ),
                  ],
                ],
              ),
            ),
            if (running)
              FilledButton(
                style: softButtonStyle(context),
                onPressed: ref.read(timerProvider.notifier).stop,
                child: const Text('Stop'),
              )
            else if (sub.hasTimer)
              OutlinedButton(
                onPressed: (done || otherRunning)
                    ? null
                    : () => ref.read(timerProvider.notifier).start(task, sub),
                child: const Text('Start'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Big countdown ring for the running subtask timer.
class _TimerHero extends ConsumerWidget {
  const _TimerHero({required this.sub, required this.remaining});

  final Subtask sub;
  final int remaining;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final total = sub.seconds <= 0 ? 1 : sub.seconds;
    return HeroCard(
      child: Column(
        children: [
          Text(sub.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          RingProgress(
            size: 190,
            stroke: 14,
            value: remaining / total,
            duration: const Duration(milliseconds: 1000),
            curve: Curves.linear,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(formatDuration(remaining < 0 ? 0 : remaining),
                    style: theme.textTheme.displaySmall
                        ?.copyWith(fontWeight: FontWeight.w800)),
                Text('left', style: TextStyle(color: context.pal.muted)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
                style: softButtonStyle(context),
            onPressed: ref.read(timerProvider.notifier).stop,
            child: const Text('Finish early'),
          ),
        ],
      ),
    );
  }
}
