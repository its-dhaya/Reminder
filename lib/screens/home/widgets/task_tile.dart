import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/haptics.dart';
import '../../../core/task_icons.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../models/day_record.dart';
import '../../../models/task.dart';
import '../../../providers/records_provider.dart';
import '../../task_detail/task_detail_screen.dart';

/// One card on the home page, tinted with the task's own pastel colour.
/// [dueToday] false = no swipe / quick tick (another day, or a task not due today).
/// [dimmed] defaults to "not dueToday"; pass false to show a past or future
/// day in full colour.
class TaskTile extends ConsumerWidget {
  const TaskTile({
    super.key,
    required this.task,
    required this.record,
    required this.dueToday,
    this.dimmed,
  });

  final Task task;
  final DayRecord record;
  final bool dueToday;
  final bool? dimmed;

  void _open(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TaskDetailScreen(taskId: task.id)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ink = scheme.onSurface;
    final paper = scheme.surface;
    final done = record.done;
    final skipped = record.skipped;
    final faded = dimmed ?? !dueToday;
    // Finished = a solid black card (white in the dark theme).
    final solid = done && !skipped;
    final fg = solid ? paper : ink;
    final subColor = solid ? paper.withAlpha(150) : context.pal.muted;

    final details = StringBuffer(task.repeatLabel);
    if (skipped) details.write(' · Missed');
    if (task.isCounted && (dueToday || record.count > 0)) {
      details.write(' · ${record.count}/${task.target}');
    }
    var ticked = 0;
    if (task.hasSubtasks) {
      ticked =
          task.subtasks.where((s) => record.subtasksDone.contains(s.id)).length;
      if (dueToday || ticked > 0) {
        details.write(' · $ticked/${task.subtasks.length} steps');
      }
    }

    final cardColor = skipped
        ? AppColors.missedSoft
        : (solid ? ink : context.pal.surface);

    final panel = Panel(
      color: cardColor,
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      onTap: () => _open(context),
      child: Row(
        children: [
          // Simple tasks can be ticked right here; tasks with steps open their page.
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (dueToday && !task.hasSubtasks && !skipped) {
                Haptics.confirm();
                final records = ref.read(recordsProvider.notifier);
                if (task.isCounted && !done) {
                  records.setCount(task, record.count + 1);
                } else {
                  records.setDone(task, !done);
                }
              } else {
                _open(context);
              }
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: skipped
                    ? AppColors.missed
                    : (solid ? paper : Colors.transparent),
                border: (skipped || solid)
                    ? null
                    : Border.all(
                        color: faded
                            ? context.pal.muted.withAlpha(110)
                            : context.pal.muted,
                        width: 1.5),
              ),
              // The icon pops when the state changes (done / missed / open).
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (child, anim) => ScaleTransition(
                  scale: CurvedAnimation(
                      parent: anim, curve: Curves.easeOutBack),
                  child: FadeTransition(opacity: anim, child: child),
                ),
                child: (task.isCounted && !done && !skipped && record.count > 0)
                    ? Text('${record.count}',
                        key: ValueKey('c${record.count}'),
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: ink))
                    : Icon(
                  skipped
                      ? Icons.close
                      : (done
                          ? Icons.check
                          : (pickedIconOf(task) ??
                              (task.hasSubtasks
                                  ? Icons.checklist
                                  : Icons.circle_outlined))),
                  key: ValueKey(skipped ? 'missed' : (done ? 'done' : 'open')),
                  size: 22,
                  color: skipped
                      ? Colors.white
                      : (solid
                          ? ink
                          : (faded ? context.pal.muted : ink)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (task.pinned)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(Icons.push_pin,
                            size: 14, color: faded ? context.pal.muted : fg),
                      ),
                    Expanded(
                      child: Text(
                        task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: faded ? context.pal.muted : fg,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  details.toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: subColor),
                ),
                if (task.isCounted && (dueToday || record.count > 0)) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: (record.count / task.target).clamp(0.0, 1.0),
                      minHeight: 5,
                      backgroundColor: (solid ? paper : context.pal.muted)
                          .withAlpha(40),
                      color: solid ? paper : ink,
                    ),
                  ),
                ],
                if (task.hasSubtasks && (dueToday || ticked > 0)) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: ticked / task.subtasks.length,
                      minHeight: 5,
                      backgroundColor: (solid ? paper : context.pal.muted)
                          .withAlpha(40),
                      color: solid ? paper : ink,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: (solid ? paper : ink).withAlpha(faded ? 0 : (solid ? 36 : 14)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              task.timeLabel,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12,
                color: faded ? context.pal.muted : fg,
              ),
            ),
          ),
        ],
      ),
    );

    // Only tasks due today can be swiped.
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
