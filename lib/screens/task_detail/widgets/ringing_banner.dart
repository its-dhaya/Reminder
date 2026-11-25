import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../models/task.dart';
import '../../../providers/task_provider.dart';
import '../../../providers/timer_provider.dart';

/// Shown while a finished subtask timer is still ringing. Hidden otherwise.
class RingingBanner extends ConsumerWidget {
  const RingingBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ringing = ref.watch(timerProvider).ringing;
    if (ringing == null) return const SizedBox.shrink();

    final task = taskById(ref.watch(tasksProvider), ringing.taskId);
    var name = 'Timer';
    if (task != null) {
      for (final s in task.subtasks) {
        if (s.id == ringing.subtaskId) name = s.name;
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(
        color: context.pal.accentSoft,
        child: Row(
          children: [
            Icon(Icons.alarm_on, color: context.pal.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                "Time's up: $name",
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            FilledButton(
              onPressed: ref.read(timerProvider.notifier).dismissRinging,
              child: const Text('Stop alarm'),
            ),
          ],
        ),
      ),
    );
  }
}
