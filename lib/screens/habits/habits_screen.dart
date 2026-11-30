import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/task.dart';
import '../../providers/records_provider.dart';
import '../../providers/task_provider.dart';
import '../../services/habit_stats.dart';
import 'widgets/habit_calendar.dart';

/// Streaks, missed days and a calendar for one task at a time.
class HabitsScreen extends ConsumerStatefulWidget {
  const HabitsScreen({super.key});

  @override
  ConsumerState<HabitsScreen> createState() => _HabitsScreenState();
}

class _HabitsScreenState extends ConsumerState<HabitsScreen> {
  int? _selectedId;

  @override
  Widget build(BuildContext context) {
    // Events (birthdays, yearly / monthly dates) have no streaks.
    final tasks = ref.watch(tasksProvider).where((t) => !t.isEvent).toList();
    final records = ref.watch(recordsProvider);

    if (tasks.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Habits')),
        body: Center(
          child: Text('Add a task to start tracking.',
              style: TextStyle(color: context.pal.muted)),
        ),
      );
    }

    final task = taskById(tasks, _selectedId ?? tasks.first.id) ?? tasks.first;
    final stats = computeStats(task, records, DateTime.now());

    return Scaffold(
      appBar: AppBar(title: const Text('Habits')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final t in tasks)
                ChoiceChip(
                  label: Text(t.title),
                  selected: t.id == task.id,
                  onSelected: (_) => setState(() => _selectedId = t.id),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  icon: Icons.local_fire_department_outlined,
                  value: stats.current,
                  label: 'Current streak',
                  color: context.pal.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  icon: Icons.emoji_events_outlined,
                  value: stats.best,
                  label: 'Best streak',
                  color: context.pal.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  icon: Icons.close,
                  value: stats.missed,
                  label: 'Missed days',
                  color: AppColors.missed,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Panel(
            // Key by task so the calendar returns to the current month on switch.
            child: HabitCalendar(
              key: ValueKey(task.id),
              task: task,
              records: records,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final int value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      child: Column(
        children: [
          Icon(icon, color: color),
          const SizedBox(height: 8),
          Text('$value',
              style: theme.textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(label,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: context.pal.muted)),
        ],
      ),
    );
  }
}
