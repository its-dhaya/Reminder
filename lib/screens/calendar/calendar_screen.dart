import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/date_utils.dart';
import '../../core/haptics.dart';
import '../../core/task_icons.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/task.dart';
import '../../providers/records_provider.dart';
import '../../providers/task_provider.dart';
import '../../services/habit_stats.dart';
import '../add_task/add_task_screen.dart';
import '../events/add_event_screen.dart';
import '../events/event_info.dart';
import '../task_detail/task_detail_screen.dart';

/// Colour of the event dot (tasks use the theme accent).
const _eventColor = Color(0xFF8C8C8C);

/// A month grid. Dots: solid = one-time task, grey = event.
/// Tap a day to see everything due on it.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  late DateTime _selected = dateOnly(DateTime.now());

  void _shift(int months) =>
      setState(() => _month = DateTime(_month.year, _month.month + months));

  void _goToday() {
    final now = DateTime.now();
    setState(() {
      _month = DateTime(now.year, now.month);
      _selected = dateOnly(now);
    });
  }

  Future<void> _jump() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selected,
      firstDate: DateTime(1950),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _selected = dateOnly(picked);
        _month = DateTime(picked.year, picked.month);
      });
    }
  }

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(tasksProvider);
    final records = ref.watch(recordsProvider);
    final now = DateTime.now();
    final today = dateOnly(now);

    final onSelected = tasks.where((t) => t.isScheduledOn(_selected)).toList()
      ..sort((a, b) {
        if (a.isEvent != b.isEvent) return a.isEvent ? -1 : 1;
        return (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute);
      });
    final canAdd = !_selected.isBefore(today);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendar'),
        actions: [
          IconButton(
            tooltip: 'Today',
            icon: const Icon(Icons.today_outlined),
            onPressed: _goToday,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
        children: [
          Panel(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
            child: Column(
              children: [
                _MonthHeader(
                  month: _month,
                  onPrev: () => _shift(-1),
                  onNext: () => _shift(1),
                  onTitle: _jump,
                ),
                const SizedBox(height: 8),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  // Swipe left / right to change month.
                  onHorizontalDragEnd: (d) {
                    final v = d.primaryVelocity ?? 0;
                    if (v < -200) _shift(1);
                    if (v > 200) _shift(-1);
                  },
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: _MonthGrid(
                      key: ValueKey('${_month.year}-${_month.month}'),
                      month: _month,
                      today: today,
                      selected: _selected,
                      tasks: tasks,
                      onSelect: (d) {
                        Haptics.tap();
                        setState(() => _selected = d);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          SectionLabel(
              '${weekdayShort[_selected.weekday - 1]}, ${_selected.day} ${monthNames[_selected.month - 1]} ${_selected.year}'),
          if (onSelected.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: Text('Nothing scheduled.',
                  style: TextStyle(color: context.pal.muted)),
            ),
          for (var i = 0; i < onSelected.length; i++)
            FadeSlideIn(
              key: ValueKey('${_selected}_${onSelected[i].id}'),
              index: i,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _DayItem(
                  task: onSelected[i],
                  day: _selected,
                  status: statusOn(onSelected[i], records, _selected, today),
                  onTap: () => _push(onSelected[i].isEvent
                      ? AddEventScreen(existing: onSelected[i])
                      : TaskDetailScreen(taskId: onSelected[i].id)),
                ),
              ),
            ),
          if (canAdd) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _push(AddTaskScreen(initialDate: _selected)),
                    icon: const Icon(Icons.add_task),
                    label: const Text('Add task'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _push(AddEventScreen(initialDate: _selected)),
                    icon: const Icon(Icons.cake_outlined),
                    label: const Text('Add event'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MonthHeader extends StatelessWidget {
  const _MonthHeader({
    required this.month,
    required this.onPrev,
    required this.onNext,
    required this.onTitle,
  });

  final DateTime month;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onTitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(onPressed: onPrev, icon: const Icon(Icons.chevron_left)),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTitle,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                '${monthNames[month.month - 1]} ${month.year}',
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
        IconButton(onPressed: onNext, icon: const Icon(Icons.chevron_right)),
      ],
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    super.key,
    required this.month,
    required this.today,
    required this.selected,
    required this.tasks,
    required this.onSelect,
  });

  final DateTime month;
  final DateTime today;
  final DateTime selected;
  final List<Task> tasks;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final lead = first.weekday - 1; // blank cells before the 1st (Mon-first)
    final count = daysInMonth(month.year, month.month);
    final rows = ((lead + count) / 7).ceil();

    return Column(
      children: [
        Row(
          children: [
            for (final w in weekdayShort)
              Expanded(
                child: Center(
                  child: Text(w.substring(0, 2),
                      style: TextStyle(color: context.pal.muted, fontSize: 12)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var r = 0; r < rows; r++)
          Row(
            children: [
              for (var c = 0; c < 7; c++)
                Expanded(child: _cell(context, r * 7 + c - lead + 1, count)),
            ],
          ),
      ],
    );
  }

  Widget _cell(BuildContext context, int day, int count) {
    if (day < 1 || day > count) return const SizedBox(height: 52);
    final date = DateTime(month.year, month.month, day);
    final isToday = date == today;
    final isSelected = date == selected;

    var hasEvent = false;
    var hasTask = false;
    for (final t in tasks) {
      if (!t.isScheduledOn(date)) continue;
      if (t.isEvent) {
        hasEvent = true;
      } else if (t.repeat == Repeat.once) {
        hasTask = true; // daily / weekday tasks would fill every day with dots
      }
    }

    final pal = context.pal;
    final onSel = pal.accent.computeLuminance() > 0.5 ? Colors.black : Colors.white;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onSelect(date),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 52,
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: isSelected ? pal.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          border: isToday && !isSelected
              ? Border.all(color: pal.accent, width: 1.5)
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$day',
              style: TextStyle(
                fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                color: isSelected
                    ? (pal.accent.computeLuminance() > 0.5
                        ? Colors.black
                        : Colors.white)
                    : null,
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 6,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (hasTask) _dot(isSelected ? onSel : pal.accent),
                  if (hasEvent) _dot(isSelected ? onSel.withAlpha(150) : _eventColor),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dot(Color c) => Container(
        width: 6,
        height: 6,
        margin: const EdgeInsets.symmetric(horizontal: 1.5),
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      );
}

class _DayItem extends StatelessWidget {
  const _DayItem({
    required this.task,
    required this.day,
    required this.status,
    required this.onTap,
  });

  final Task task;
  final DateTime day;
  final DayStatus status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pal = context.pal;

    final base = task.isEvent ? _eventColor : hueFor(task.id);
    IconData iconData;
    Color circle = base;
    if (task.isEvent) {
      iconData = EventInfo.icon(task);
    } else if (status == DayStatus.done) {
      iconData = Icons.check;
      circle = Theme.of(context).colorScheme.onSurface;
    } else if (status == DayStatus.missed) {
      iconData = Icons.close;
      circle = AppColors.missed;
    } else {
      iconData = iconOfTask(task);
    }
    final leading = Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: (status == DayStatus.done || status == DayStatus.missed) &&
                !task.isEvent
            ? circle
            : circle.withAlpha(60),
      ),
      child: Icon(
        iconData,
        size: 22,
        color: (status == DayStatus.done || status == DayStatus.missed) &&
                !task.isEvent
            ? (status == DayStatus.done
                ? Theme.of(context).colorScheme.surface
                : Colors.white)
            : circle,
      ),
    );

    final sub = task.isEvent
        ? EventInfo.subtitle(task, day)
        : '${task.timeLabel} · ${task.repeatLabel}';

    return Panel(
      color: softTint(context, base),
      onTap: onTap,
      child: Row(
        children: [
          leading,
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(task.title,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(sub,
                    style: theme.textTheme.bodySmall?.copyWith(color: pal.muted)),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: pal.muted),
        ],
      ),
    );
  }
}
