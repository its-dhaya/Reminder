import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/date_utils.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/task.dart';
import '../../providers/records_provider.dart';
import '../../providers/task_provider.dart';
import '../../models/day_record.dart';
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
    final now = DateTime.now();
    final stats = computeStats(task, records, now);

    // Overall numbers across all tasks: this week, and the last 30 days.
    final today = dateOnly(now);
    final weekStart = DateTime(today.year, today.month, today.day - (today.weekday - 1));
    final week = [
      for (var i = 0; i < 7; i++)
        tallyOn(tasks, records,
            DateTime(weekStart.year, weekStart.month, weekStart.day + i), now),
    ];
    var done30 = 0;
    var total30 = 0;
    for (var i = 0; i < 30; i++) {
      final t = tallyOn(
          tasks, records, DateTime(today.year, today.month, today.day - i), now);
      done30 += t.done;
      total30 += t.scheduled;
    }
    final rate = total30 == 0 ? 0 : (done30 * 100 / total30).round();

    return Scaffold(
      appBar: AppBar(title: const Text('Habits')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
        children: [
          Row(
            children: [
              Expanded(
                child: _OverallTile(
                  icon: Icons.check,
                  color: Theme.of(context).colorScheme.onSurface,
                  value: '$done30',
                  label: 'Done',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _OverallTile(
                  icon: Icons.speed,
                  color: Theme.of(context).colorScheme.onSurface,
                  value: '$rate%',
                  label: 'Rate',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _OverallTile(
                  icon: Icons.checklist,
                  color: Theme.of(context).colorScheme.onSurface,
                  value: '$total30',
                  label: 'Total',
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
            child: Text('LAST 30 DAYS',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: context.pal.muted, letterSpacing: 1.1)),
          ),
          const SectionLabel('This week'),
          Panel(
            child: _WeekBars(tallies: week, todayIndex: today.weekday - 1),
          ),
          const SectionLabel('By task'),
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
          _PauseRow(task: task),
          const SectionLabel('Past year'),
          Panel(child: _YearHeatmap(task: task, records: records, now: now)),
          const SizedBox(height: 16),
          Panel(
            // Key by task so the calendar returns to the current month on switch.
            child: HabitCalendar(
              key: ValueKey(task.id),
              task: task,
              records: records,
              onDayTap: (d) => _openDay(context, ref, task, d),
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

/// Round coloured icon, a big number and a label (like the sample dashboards).
class _OverallTile extends StatelessWidget {
  const _OverallTile({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            child: Icon(icon, color: Theme.of(context).colorScheme.surface, size: 22),
          ),
          const SizedBox(height: 10),
          Text(value,
              style: theme.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(label,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: context.pal.muted)),
        ],
      ),
    );
  }
}

/// Seven bars, Monday to Sunday. A bar fills with the share of that day's
/// tasks that were finished; today's bar is highlighted and shows "done/total".
class _WeekBars extends StatelessWidget {
  const _WeekBars({required this.tallies, required this.todayIndex});

  final List<DayTally> tallies;
  final int todayIndex;

  @override
  Widget build(BuildContext context) {
    const barHeight = 120.0;
    final accent = context.pal.accent;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Column(
              children: [
                SizedBox(
                  height: 22,
                  child: i == todayIndex && tallies[i].scheduled > 0
                      ? Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.onSurface,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${tallies[i].done}/${tallies[i].scheduled}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.surface,
                            ),
                          ),
                        )
                      : null,
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: barHeight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Container(color: context.pal.muted.withAlpha(30)),
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: TweenAnimationBuilder<double>(
                              tween: Tween<double>(end: tallies[i].fraction),
                              duration: const Duration(milliseconds: 600),
                              curve: Curves.easeOutCubic,
                              builder: (context, v, _) => FractionallySizedBox(
                                heightFactor: v,
                                widthFactor: 1,
                                child: Container(
                                  color: i == todayIndex
                                      ? accent
                                      : accent.withAlpha(120),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  weekdayShort[i].substring(0, 1),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight:
                        i == todayIndex ? FontWeight.w800 : FontWeight.w500,
                    color: i == todayIndex ? null : context.pal.muted,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Pause / resume a task (holiday, sick days). Paused days never break the streak.
class _PauseRow extends ConsumerWidget {
  const _PauseRow({required this.task});

  final Task task;

  Future<void> _pick(BuildContext context, WidgetRef ref) async {
    final today = dateOnly(DateTime.now());
    final range = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: DateTime(today.year + 1, today.month, today.day),
      helpText: 'Pause "${task.title}"',
      saveText: 'Pause',
    );
    if (range == null) return;
    await ref
        .read(tasksProvider.notifier)
        .save(task.withPause(dateOnly(range.start), dateOnly(range.end)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final until = task.pausedUntil;
    final paused = task.hasActivePause && until != null;
    return Panel(
      child: Row(
        children: [
          Icon(paused ? Icons.pause_circle_outline : Icons.beach_access_outlined,
              color: context.pal.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              paused
                  ? 'Paused until ${until.day} ${monthNames[until.month - 1]}'
                  : 'Going away? Pause this task without losing your streak.',
              style: TextStyle(color: context.pal.muted),
            ),
          ),
          TextButton(
            onPressed: paused
                ? () => ref
                    .read(tasksProvider.notifier)
                    .save(task.withPause(null, null))
                : () => _pick(context, ref),
            child: Text(paused ? 'Resume' : 'Pause'),
          ),
        ],
      ),
    );
  }
}

/// One small square per day for the last year (scroll sideways for older weeks).
class _YearHeatmap extends StatelessWidget {
  const _YearHeatmap(
      {required this.task, required this.records, required this.now});

  final Task task;
  final Map<String, DayRecord> records;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    const cell = 13.0;
    const gap = 3.0;
    const weeks = 53;
    final today = dateOnly(now);
    final thisMonday =
        DateTime(today.year, today.month, today.day - (today.weekday - 1));
    final first = DateTime(
        thisMonday.year, thisMonday.month, thisMonday.day - 7 * (weeks - 1));
    final ink = Theme.of(context).colorScheme.onSurface;
    final muted = context.pal.muted;

    Color colorFor(DateTime d) {
      if (d.isAfter(today)) return Colors.transparent;
      if (task.isPausedOn(d)) return muted.withAlpha(70);
      switch (statusOn(task, records, d, now)) {
        case DayStatus.done:
          return ink;
        case DayStatus.missed:
          return AppColors.missed.withAlpha(190);
        case DayStatus.pending:
          return muted.withAlpha(90);
        case DayStatus.upcoming:
        case DayStatus.none:
          return muted.withAlpha(28);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          reverse: true,
          child: Row(
            children: [
              for (var w = 0; w < weeks; w++)
                Padding(
                  padding: const EdgeInsets.only(right: gap),
                  child: Column(
                    children: [
                      for (var i = 0; i < 7; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: gap),
                          child: Container(
                            width: cell,
                            height: cell,
                            decoration: BoxDecoration(
                              color: colorFor(DateTime(
                                  first.year, first.month, first.day + w * 7 + i)),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text('Filled = done · red = missed · grey = paused',
            style: TextStyle(fontSize: 11, color: muted)),
      ],
    );
  }
}

/// Bottom sheet for one past day: how it went and its note.
Future<void> _openDay(
    BuildContext context, WidgetRef ref, Task task, DateTime day) async {
  final now = DateTime.now();
  final records = ref.read(recordsProvider);
  final rec = records[recordKey(task.id, day)] ?? const DayRecord();
  final status = statusOn(task, records, day, now);
  final label = switch (status) {
    DayStatus.done => 'Done',
    DayStatus.missed => 'Missed',
    DayStatus.pending => 'Still to do',
    _ => task.isPausedOn(day) ? 'Paused' : 'Nothing scheduled',
  };
  final c = TextEditingController(text: rec.note);
  final text = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${day.day} ${monthNames[day.month - 1]} ${day.year}',
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(color: ctx.pal.muted)),
          const SizedBox(height: 16),
          TextField(
            controller: c,
            maxLines: 3,
            maxLength: 200,
            decoration: const InputDecoration(
                hintText: 'Note for this day (optional)'),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(ctx).pop(c.text),
              child: const Text('Save note'),
            ),
          ),
        ],
      ),
    ),
  );
  c.dispose();
  if (text == null) return;
  await ref.read(recordsProvider.notifier).setNote(task, text, day: day);
}
