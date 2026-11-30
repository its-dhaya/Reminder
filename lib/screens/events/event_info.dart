import 'package:flutter/material.dart';

import '../../core/date_utils.dart';
import '../../models/task.dart';

/// Small text helpers shared by the Events and Calendar tabs.
class EventInfo {
  static IconData icon(Task t) {
    if (t.type == TaskType.birthday) return Icons.cake_outlined;
    switch (t.repeat) {
      case Repeat.yearly:
        return Icons.event_repeat;
      case Repeat.monthly:
        return Icons.calendar_month_outlined;
      case Repeat.once:
      case Repeat.daily:
      case Repeat.weekdays:
        return Icons.event;
    }
  }

  /// "Today", "Tomorrow", "in 12 days" – or null when it never occurs again.
  static String? countdown(Task t, DateTime now) {
    final next = t.upcoming(now, count: 1);
    // An event later today is still "Today" even if its time has not passed yet.
    if (next.isEmpty) return t.isScheduledOn(now) ? 'Today' : null;
    final days = dateOnly(next.first).difference(dateOnly(now)).inDays;
    if (days == 0) return 'Today';
    if (days == 1) return 'Tomorrow';
    return 'in $days days';
  }

  /// The date line shown under an event's name.
  static String subtitle(Task t, DateTime now) {
    final d = t.date;
    final time = t.timeLabel;
    if (d == null) return time;
    final dayMonth = '${d.day} ${monthNames[d.month - 1]}';
    switch (t.repeat) {
      case Repeat.monthly:
        return 'Every month · ${ordinal(d.day)} · $time';
      case Repeat.yearly:
        if (t.type == TaskType.birthday) {
          final next = t.upcoming(now, count: 1);
          final age = next.isEmpty ? null : t.ageOn(next.first);
          final full = t.birthYear != null ? '$dayMonth ${t.birthYear}' : dayMonth;
          return age != null ? '$full · turns $age' : full;
        }
        return 'Every year · $dayMonth · $time';
      case Repeat.once:
        return '$dayMonth ${d.year} · $time';
      case Repeat.daily:
      case Repeat.weekdays:
        return time;
    }
  }
}
