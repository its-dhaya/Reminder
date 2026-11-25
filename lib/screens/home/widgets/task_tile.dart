import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

    final details = StringBuffer('${task.timeLabel} · ${task.repeatLabel}');
    if (task.hasSubtasks) {
      final ticked =
          task.subtasks.where((s) => record.subtasksDone.contains(s.id)).length;
      if (dueToday) details.write(' · $ticked/${task.subtasks.length} steps');
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        onTap: () => _open(context),
        child: Row(
          children: [
            // Simple tasks can be ticked right here; tasks with steps open their page.
            GestureDetector(
              onTap: () {
                if (dueToday && !task.hasSubtasks) {
                  ref.read(recordsProvider.notifier).setDone(task, !done);
                } else {
                  _open(context);
                }
              },
              child: Icon(
                done ? Icons.check_circle : Icons.radio_button_unchecked,
                color: done ? context.pal.accent : context.pal.muted,
                size: 28,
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
      ),
    );
  }
}
