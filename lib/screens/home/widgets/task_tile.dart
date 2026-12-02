import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/haptics.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../models/day_record.dart';
import '../../../models/task.dart';
import '../../../providers/records_provider.dart';
import '../../task_detail/task_detail_screen.dart';

/// One row on the home page.
/// [dueToday] false = the task exists but isn't scheduled today (shown dimmed).
class TaskTile extends ConsumerWidget {
  const TaskTile({
    super.key,
    required this.task,
    required this.record,
    required this.dueToday,
  });

  final Task task;
  final DayRecord record;
  final bool dueToday;

  void _open(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TaskDetailScreen(taskId: task.id)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final done = dueToday && record.done;
    final skipped = dueToday && record.skipped;

    final details = StringBuffer('${task.timeLabel} · ${task.repeatLabel}');
    if (skipped) details.write(' · Missed today');
    if (task.hasSubtasks) {
      final ticked =
          task.subtasks.where((s) => record.subtasksDone.contains(s.id)).length;
      if (dueToday) details.write(' · $ticked/${task.subtasks.length} steps');
    }

    final panel = Panel(
        onTap: () => _open(context),
        child: Row(
          children: [
            // Simple tasks can be ticked right here; tasks with steps open their page.
            GestureDetector(
              onTap: () {
                if (dueToday && !task.hasSubtasks && !skipped) {
                  Haptics.confirm();
                  ref.read(recordsProvider.notifier).setDone(task, !done);
                } else {
                  _open(context);
                }
              },
              // The icon pops when the state changes (done / missed / open).
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (child, anim) =>
                    ScaleTransition(scale: anim, child: child),
                child: Icon(
                  skipped
                      ? Icons.cancel
                      : (done ? Icons.check_circle : Icons.radio_button_unchecked),
                  key: ValueKey(skipped ? 'missed' : (done ? 'done' : 'open')),
                  color: skipped
                      ? AppColors.missed
                      : (done ? context.pal.accent : context.pal.muted),
                  size: 28,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: dueToday ? null : context.pal.muted,
                      decoration: done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    details.toString(),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: context.pal.muted),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: context.pal.muted),
          ],
        ),
      );

    // Tasks not due today can't be swiped.
    if (!dueToday) {
      return Padding(padding: const EdgeInsets.only(bottom: 10), child: panel);
    }

    // Swipe right = done (tasks with steps must be finished on their page),
    // swipe left = miss today. The card springs back; an Undo bar appears.
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Dismissible(
        key: ValueKey('swipe-${task.id}'),
        // Steps must be finished on the task page; events can't be "missed".
        direction: task.isEvent
            ? DismissDirection.startToEnd
            : (task.hasSubtasks
                ? DismissDirection.endToStart
                : DismissDirection.horizontal),
        background: _SwipeBackground(
          color: context.pal.accent,
          icon: done ? Icons.undo : Icons.check,
          label: done ? 'Undo' : 'Done',
          alignment: Alignment.centerLeft,
        ),
        secondaryBackground: _SwipeBackground(
          color: AppColors.missed,
          icon: skipped ? Icons.undo : Icons.event_busy,
          label: skipped ? 'Undo miss' : 'Miss today',
          alignment: Alignment.centerRight,
        ),
        confirmDismiss: (direction) async {
          final records = ref.read(recordsProvider.notifier);
          final messenger = ScaffoldMessenger.of(context);
          Haptics.confirm();
          if (direction == DismissDirection.startToEnd) {
            if (done) {
              await records.setDone(task, false);
            } else {
              await records.setDone(task, true);
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(
                  content: Text('"${task.title}" done'),
                  action: SnackBarAction(
                    label: 'Undo',
                    onPressed: () => records.setDone(task, false),
                  ),
                ));
            }
          } else {
            if (skipped) {
              await records.setSkipped(task, false);
            } else {
              await records.setSkipped(task, true);
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(
                  content: Text('"${task.title}" missed today'),
                  action: SnackBarAction(
                    label: 'Undo',
                    onPressed: () => records.setSkipped(task, false),
                  ),
                ));
            }
          }
          return false; // never remove the card; it just updates
        },
        child: panel,
      ),
    );
  }
}

class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({
    required this.color,
    required this.icon,
    required this.label,
    required this.alignment,
  });

  final Color color;
  final IconData icon;
  final String label;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final onColor = color.computeLuminance() > 0.5 ? Colors.black : Colors.white;
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: onColor),
          const SizedBox(width: 8),
          Text(label,
              style: TextStyle(color: onColor, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
