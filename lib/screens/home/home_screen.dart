import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/date_utils.dart';
import '../../core/haptics.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/day_record.dart';
import '../../models/task.dart';
import '../../providers/records_provider.dart';
import '../../providers/services_provider.dart';
import '../../providers/task_provider.dart';
import '../../services/device_bridge.dart';
import '../../services/habit_stats.dart';
import '../add_task/add_task_screen.dart';
import '../settings/settings_screen.dart';
import '../task_detail/task_detail_screen.dart';
import '../task_detail/widgets/ringing_banner.dart';
import 'widgets/task_tile.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  Timer? _clock;

  /// Tasks the user hid from the "may have missed" card (today only, until restart).
  final Set<int> _hidden = {};

  /// Day picked in the week strip (null = today) and how many weeks it is shifted.
  DateTime? _picked;
  int _weekOffset = 0;

  /// Search box (opened with the magnifier in the header).
  bool _searching = false;
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    _clock?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Re-check once a minute so the "may have missed" card appears on its own.
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
    // Ask for permissions once the first frame is up, then (once) suggest the
    // battery setting that keeps alarms reliable.
    WidgetsBinding.instance.addPostFrameCallback((_) => _firstRun());
  }

  Future<void> _firstRun() async {
    await ref.read(alarmServiceProvider).requestPermissions();

    final storage = ref.read(storageProvider);
    if (storage.batteryPromptShown || !mounted) return;
    if (!await DeviceBridge.isBatteryRestricted()) return;
    await storage.setBatteryPromptShown(true);
    if (!mounted) return;

    final open = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keep alarms reliable'),
        content: const Text(
          'Some phones stop apps in the background to save battery, which can '
          'delay alarms. Allow unrestricted battery use for Reminder so alarms '
          'always ring on time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Open settings'),
          ),
        ],
      ),
    );
    if (open == true) await DeviceBridge.openBatterySettings();
  }

  /// Its alarm time (plus the ring duration and a minute) passed and nothing was
  /// done or skipped: the alarm may have been missed (phone off, battery saver…).
  bool _isOverdue(Task t, DayRecord? rec, DateTime now) {
    if (rec?.done ?? false) return false;
    if (rec?.skipped ?? false) return false;
    final due = DateTime(now.year, now.month, now.day, t.hour, t.minute)
        .add(Duration(seconds: t.ringSeconds + 60));
    return now.isAfter(due);
  }

  /// No backup for 30 days (or none at all after a week of use): remind gently.
  bool _needsBackupNudge(List<Task> tasks, DateTime now) {
    if (tasks.isEmpty) return false;
    final s = ref.read(storageProvider);
    if (now.millisecondsSinceEpoch < s.backupNudgeUntil) return false;
    final last = s.lastBackupAt;
    if (last != null) {
      return now.difference(DateTime.fromMillisecondsSinceEpoch(last)).inDays >= 30;
    }
    final oldest = tasks.map((t) => t.createdOn).reduce((a, b) => a.isBefore(b) ? a : b);
    return now.difference(oldest).inDays >= 7;
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  /// Pinned tasks first, then by time.
  int _byTime(Task a, Task b) {
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    return (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute);
  }

  Widget _header(DateTime selected, bool isToday) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(isToday ? _greeting() : weekdayShort[selected.weekday - 1],
                    style: theme.textTheme.headlineMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                  '${weekdayShort[selected.weekday - 1]}, ${selected.day} ${monthNames[selected.month - 1]}',
                  style: TextStyle(color: context.pal.muted),
                ),
              ],
            ),
          ),
          _RoundIconButton(
            icon: _searching ? Icons.close : Icons.search,
            tooltip: _searching ? 'Close search' : 'Search',
            onTap: () => setState(() {
              _searching = !_searching;
              _search.clear();
            }),
          ),
          const SizedBox(width: 8),
          _RoundIconButton(
            icon: Icons.settings_outlined,
            tooltip: 'Settings',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(tasksProvider);
    final records = ref.watch(recordsProvider);
    final now = DateTime.now();
    final todayDate = dateOnly(now);
    final selected = _picked ?? todayDate;
    final isToday = selected == todayDate;
    final weekStart = DateTime(todayDate.year, todayDate.month,
        todayDate.day - (todayDate.weekday - 1) + 7 * _weekOffset);

    bool onDay(Task t, DateTime d) =>
        t.isScheduledOn(d) && (t.isEvent || !d.isBefore(dateOnly(t.createdOn)));

    final dayTasks = tasks.where((t) => onDay(t, selected)).toList()
      ..sort(_byTime);
    // Finished one-time tasks of past days are not listed any more
    // (they stay in Habits, where they can be deleted).
    bool pastOnce(Task t) =>
        t.repeat == Repeat.once &&
        t.date != null &&
        dateOnly(t.date!).isBefore(dateOnly(now));
    final other = tasks
        .where((t) => !t.isEvent && !t.isScheduledOn(now) && !pastOnce(t))
        .toList()
      ..sort(_byTime);

    // Progress counts tasks only; events (birthdays, bills) are not "to do" items.
    final tally = tallyOn(tasks, records, selected, now);
    final streak = dayStreak(tasks, records, now);

    final query = _search.text.trim().toLowerCase();
    if (_searching && tasks.isNotEmpty) {
      final found = tasks
          .where((t) => query.isEmpty || t.title.toLowerCase().contains(query))
          .toList()
        ..sort(_byTime);
      return Scaffold(
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
            children: [
              _header(selected, isToday),
              TextField(
                controller: _search,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Search all tasks',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              const SizedBox(height: 8),
              if (found.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('No task found.',
                      style: TextStyle(color: context.pal.muted)),
                ),
              for (final t in found)
                TaskTile(
                  key: ValueKey('find-${t.id}'),
                  task: t,
                  record: records[recordKey(t.id, now)] ?? const DayRecord(),
                  dueToday: t.isScheduledOn(now),
                  dimmed: false,
                ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: tasks.isEmpty
            ? Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _header(selected, isToday),
                  ),
                  const Expanded(child: _EmptyState()),
                ],
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
                children: [
                  _header(selected, isToday),
                  const RingingBanner(),
                  _WeekStrip(
                    weekStart: weekStart,
                    selected: selected,
                    today: todayDate,
                    tasks: tasks,
                    records: records,
                    onPick: (d) => setState(
                        () => _picked = d == todayDate ? null : d),
                    onShift: (n) => setState(() => _weekOffset += n),
                    onToday: () => setState(() {
                      _picked = null;
                      _weekOffset = 0;
                    }),
                  ),
                  const SizedBox(height: 14),
                  if (isToday && _needsBackupNudge(tasks, now))
                    _BackupNudge(
                      onOpen: () async {
                        await Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => const SettingsScreen()));
                        if (mounted) setState(() {});
                      },
                      onLater: () async {
                        await ref.read(storageProvider).setBackupNudgeUntil(
                            now.add(const Duration(days: 7)).millisecondsSinceEpoch);
                        if (mounted) setState(() {});
                      },
                    ),
                  if (isToday)
                    _OverdueCard(
                      tasks: [
                        for (final t in dayTasks)
                          if (_isOverdue(t, records[recordKey(t.id, now)], now) &&
                              !_hidden.contains(t.id))
                            t,
                      ],
                      onHide: (ids) => setState(() => _hidden.addAll(ids)),
                    ),
                  _DayCard(
                    key: ValueKey('card-${dayKey(selected)}'),
                    done: tally.done,
                    total: tally.scheduled,
                    streak: streak,
                    isToday: isToday,
                  ),
                  SectionLabel(isToday
                      ? 'Today'
                      : '${weekdayShort[selected.weekday - 1]}, ${selected.day} ${monthNames[selected.month - 1]}'),
                  if (dayTasks.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                      child: Text(
                          isToday ? 'Nothing scheduled today.' : 'Nothing scheduled this day.',
                          style: TextStyle(color: context.pal.muted)),
                    ),
                  for (var i = 0; i < dayTasks.length; i++)
                    FadeSlideIn(
                      key: ValueKey('day-${dayKey(selected)}-${dayTasks[i].id}'),
                      index: i,
                      child: TaskTile(
                        task: dayTasks[i],
                        record: records[recordKey(dayTasks[i].id, selected)] ??
                            const DayRecord(),
                        dueToday: isToday,
                        dimmed: false,
                      ),
                    ),
                  if (isToday && other.isNotEmpty) const SectionLabel('Other days'),
                  if (isToday)
                    for (var i = 0; i < other.length; i++)
                      FadeSlideIn(
                        key: ValueKey('other-${other[i].id}'),
                        index: i,
                        child: TaskTile(
                          task: other[i],
                          record: const DayRecord(),
                          dueToday: false,
                        ),
                      ),
                ],
              ),
      ),
    );
  }
}

/// Round button in the page header.
class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton(
      {required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: context.pal.surface,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: Icon(icon, size: 22),
          ),
        ),
      ),
    );
  }
}

/// Month pill with arrows, and seven tappable days. A dot under each day shows
/// whether everything was finished (accent), something was missed (red) or it is
/// still to do (grey).
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.weekStart,
    required this.selected,
    required this.today,
    required this.tasks,
    required this.records,
    required this.onPick,
    required this.onShift,
    required this.onToday,
  });

  final DateTime weekStart;
  final DateTime selected;
  final DateTime today;
  final List<Task> tasks;
  final Map<String, DayRecord> records;
  final ValueChanged<DateTime> onPick;
  final ValueChanged<int> onShift;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    final mid = DateTime(weekStart.year, weekStart.month, weekStart.day + 3);
    return Column(
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Previous week',
              icon: const Icon(Icons.chevron_left),
              onPressed: () => onShift(-1),
            ),
            Expanded(
              child: Center(
                child: GestureDetector(
                  onTap: onToday,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                    decoration: BoxDecoration(
                      color: context.pal.accentSoft,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${monthNames[mid.month - 1]} ${mid.year}',
                      style: TextStyle(
                          color: context.pal.accent,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Next week',
              icon: const Icon(Icons.chevron_right),
              onPressed: () => onShift(1),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: _DayCell(
                  day: DateTime(weekStart.year, weekStart.month, weekStart.day + i),
                  selected: selected,
                  today: today,
                  tally: tallyOn(tasks, records,
                      DateTime(weekStart.year, weekStart.month, weekStart.day + i), today),
                  onTap: onPick,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.selected,
    required this.today,
    required this.tally,
    required this.onTap,
  });

  final DateTime day;
  final DateTime selected;
  final DateTime today;
  final DayTally tally;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final isSel = day == selected;
    final isToday = day == today;
    final accent = context.pal.accent;
    final onAccent = accent.computeLuminance() > 0.5 ? Colors.black : Colors.white;

    Color dot = Colors.transparent;
    if (tally.scheduled > 0) {
      if (tally.done == tally.scheduled) {
        dot = isSel ? onAccent : accent;
      } else if (day.isBefore(today)) {
        dot = AppColors.missed;
      } else {
        dot = (isSel ? onAccent : context.pal.muted).withAlpha(120);
      }
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onTap(day),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSel
              ? accent
              : (isToday ? context.pal.accentSoft : context.pal.surface),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            Text(
              weekdayShort[day.weekday - 1],
              style: TextStyle(
                fontSize: 11,
                color: isSel ? onAccent.withAlpha(200) : context.pal.muted,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${day.day}',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: isSel ? onAccent : null,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(shape: BoxShape.circle, color: dot),
            ),
          ],
        ),
      ),
    );
  }
}

/// Gentle reminder to save a backup file.
class _BackupNudge extends StatelessWidget {
  const _BackupNudge({required this.onOpen, required this.onLater});

  final VoidCallback onOpen;
  final VoidCallback onLater;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.backup_outlined, color: context.pal.accent),
                const SizedBox(width: 10),
                Text('Back up your data', style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Your tasks and streaks live only on this phone. Save a backup file so a reset cannot erase them.',
              style: TextStyle(color: context.pal.muted),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: onLater, child: const Text('Later')),
                FilledButton(onPressed: onOpen, child: const Text('Open Settings')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Today's tasks whose alarm time has passed with no answer. One tap to settle them.
class _OverdueCard extends ConsumerWidget {
  const _OverdueCard({required this.tasks, required this.onHide});

  final List<Task> tasks;
  final ValueChanged<List<int>> onHide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (tasks.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final records = ref.read(recordsProvider.notifier);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(
        color: AppColors.missedSoft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.notification_important_outlined,
                    color: AppColors.missed),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('May have missed', style: theme.textTheme.titleMedium),
                ),
                TextButton(
                  onPressed: () => onHide([for (final t in tasks) t.id]),
                  child: const Text('Hide'),
                ),
              ],
            ),
            for (final t in tasks)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('${t.title} · ${t.timeLabel}',
                          style: theme.textTheme.bodyMedium),
                    ),
                    // Tasks with steps are finished on their own page.
                    if (t.hasSubtasks)
                      TextButton(
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => TaskDetailScreen(taskId: t.id))),
                        child: const Text('Open'),
                      )
                    else
                      TextButton(
                        onPressed: () {
                          Haptics.confirm();
                          records.setDone(t, true);
                        },
                        child: const Text('Done'),
                      ),
                    if (!t.isEvent)
                      TextButton(
                        style: TextButton.styleFrom(
                            foregroundColor: AppColors.missed),
                        onPressed: () {
                          Haptics.confirm();
                          records.setSkipped(t, true);
                        },
                        child: const Text('Missed'),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Progress ring for the picked day, plus the current day streak.
class _DayCard extends StatelessWidget {
  const _DayCard({
    super.key,
    required this.done,
    required this.total,
    required this.streak,
    required this.isToday,
  });

  final int done;
  final int total;
  final int streak;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fraction = total == 0 ? 0.0 : done / total;
    final allDone = total > 0 && done == total;
    final suffix = isToday ? ' today' : '';
    final title = total == 0
        ? 'Nothing planned'
        : (allDone ? 'All done$suffix' : '$done of $total done$suffix');
    final sub = total == 0
        ? 'A free day'
        : (allDone ? 'Nice work, keep it going' : '${total - done} to go');

    // Black card on the light theme, white card on the dark one.
    final scheme = theme.colorScheme;
    final bg = scheme.onSurface;
    final fg = scheme.surface;

    return ConfettiBurst(
      play: isToday && allDone,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Row(
          children: [
            RingProgress(
              value: fraction,
              size: 92,
              stroke: 10,
              color: fg,
              track: fg.withAlpha(50),
              child: Text(
                '${(fraction * 100).round()}%',
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800, color: fg),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800, color: fg)),
                  const SizedBox(height: 2),
                  Text(sub, style: TextStyle(color: fg.withAlpha(150))),
                  const SizedBox(height: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: fg.withAlpha(30),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.local_fire_department, size: 18, color: fg),
                        const SizedBox(width: 4),
                        Text(
                          streak == 1 ? '1 day streak' : '$streak day streak',
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: fg),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return FadeSlideIn(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const EmptyArt(icon: Icons.alarm_add),
              const SizedBox(height: 20),
              Text('No tasks yet',
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 6),
              Text(
                'Add a task and it will ring like an alarm when it is due.',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.pal.muted),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AddTaskScreen()),
                ),
                icon: const Icon(Icons.add),
                label: const Text('Create your first task'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
