import 'package:flutter/material.dart';

import '../../../core/date_utils.dart';
import '../../../core/theme.dart';
import '../../../models/day_record.dart';
import '../../../models/task.dart';
import '../../../services/habit_stats.dart';

/// Month grid: blue = completed, red = missed, outlined = today.
class HabitCalendar extends StatefulWidget {
  const HabitCalendar({
    super.key,
    required this.task,
    required this.records,
    this.onDayTap,
  });

  final Task task;
  final Map<String, DayRecord> records;

  /// Called when a day (today or earlier) is tapped.
  final ValueChanged<DateTime>? onDayTap;

  @override
  State<HabitCalendar> createState() => _HabitCalendarState();
}

class _HabitCalendarState extends State<HabitCalendar> {
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
  }

  void _shift(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = DateTime.now();
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final leadingBlanks = DateTime(_month.year, _month.month, 1).weekday - 1;

    final cells = <Widget>[
      for (var i = 0; i < leadingBlanks; i++) const SizedBox.shrink(),
      for (var day = 1; day <= daysInMonth; day++)
        _DayCell(
          day: day,
          status: statusOn(widget.task, widget.records,
              DateTime(_month.year, _month.month, day), today),
          isToday: dateOnly(today) ==
              DateTime(_month.year, _month.month, day),
          hasNote: (widget.records[recordKey(widget.task.id,
                          DateTime(_month.year, _month.month, day))]
                      ?.note ??
                  '')
              .isNotEmpty,
          onTap: widget.onDayTap == null ||
                  DateTime(_month.year, _month.month, day)
                      .isAfter(dateOnly(today))
              ? null
              : () => widget.onDayTap!(
                  DateTime(_month.year, _month.month, day)),
        ),
    ];

    return Column(
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () => _shift(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                '${monthNames[_month.month - 1]} ${_month.year}',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
            ),
            IconButton(
              onPressed: () => _shift(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final d in weekdayShort)
              Expanded(
                child: Text(
                  d.substring(0, 1),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.pal.muted),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          children: cells,
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _LegendDot(color: context.pal.accent, label: 'Done'),
            SizedBox(width: 20),
            _LegendDot(color: AppColors.missed, label: 'Missed'),
          ],
        ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.status,
    required this.isToday,
    this.hasNote = false,
    this.onTap,
  });

  final bool hasNote;
  final VoidCallback? onTap;
  final int day;
  final DayStatus status;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    Color? fill;
    Color textColor = context.pal.muted;
    // Normal day numbers follow the theme (dark text on light, light text on dark).
    final normal = Theme.of(context).colorScheme.onSurface;
    switch (status) {
      case DayStatus.done:
        fill = context.pal.accent;
        // Opposite of the fill, so the number is always readable.
        textColor = fill.computeLuminance() > 0.5
            ? const Color(0xFF050505)
            : Colors.white;
      case DayStatus.missed:
        fill = AppColors.missedSoft;
        textColor = AppColors.missed;
      case DayStatus.pending:
      case DayStatus.upcoming:
        textColor = normal;
      case DayStatus.none:
        break;
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: isToday ? Border.all(color: context.pal.accent, width: 1.5) : null,
      ),
      child: Text('$day',
          style: TextStyle(
              color: textColor,
              fontWeight: status == DayStatus.done ? FontWeight.w700 : null)),
    ),
          if (hasNote)
            Positioned(
              bottom: 5,
              child: Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: textColor,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(color: context.pal.muted)),
      ],
    );
  }
}
