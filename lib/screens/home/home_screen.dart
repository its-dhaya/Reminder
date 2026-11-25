import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/day_record.dart';
import '../../models/task.dart';
import '../../providers/records_provider.dart';
import '../../providers/services_provider.dart';
import '../../providers/task_provider.dart';
import '../../services/device_bridge.dart';
import '../add_task/add_task_screen.dart';
import '../habits/habits_screen.dart';
import '../settings/settings_screen.dart';
import '../task_detail/widgets/ringing_banner.dart';
import 'widgets/task_tile.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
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

  int _byTime(Task a, Task b) =>
      (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute);

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(tasksProvider);
    final records = ref.watch(recordsProvider);
    final now = DateTime.now();

    final today = tasks.where((t) => t.isScheduledOn(now)).toList()
      ..sort(_byTime);
    final other = tasks.where((t) => !t.isScheduledOn(now)).toList()
      ..sort(_byTime);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Today'),
        actions: [
          IconButton(
            tooltip: 'Habits',
            icon: const Icon(Icons.insights_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const HabitsScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AddTaskScreen()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('New task'),
      ),
      body: tasks.isEmpty
          ? const _EmptyState()
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              children: [
                const RingingBanner(),
                if (today.isNotEmpty)
                  _ProgressCard(
                    done: today
                        .where(
                            (t) => records[recordKey(t.id, now)]?.done ?? false)
                        .length,
                    total: today.length,
                  ),
                const SectionLabel('Today'),
                if (today.isEmpty)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                    child: Text('Nothing scheduled today.',
                        style: TextStyle(color: context.pal.muted)),
                  ),
                for (final t in today)
                  TaskTile(
                    task: t,
                    record: records[recordKey(t.id, now)] ?? const DayRecord(),
                    dueToday: true,
                  ),
                if (other.isNotEmpty) const SectionLabel('Other days'),
                for (final t in other)
                  TaskTile(
                    task: t,
                    record: const DayRecord(),
                    dueToday: false,
                  ),
              ],
            ),
    );
  }
}

/// "2 of 4 done today" with a progress bar.
class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fraction = total == 0 ? 0.0 : done / total;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                done == total ? 'All done for today' : '$done of $total done',
                style: theme.textTheme.titleMedium,
              ),
              const Spacer(),
              Text('${(fraction * 100).round()}%',
                  style: TextStyle(color: context.pal.accent)),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 8,
              backgroundColor: context.pal.bg,
              color: context.pal.accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.alarm_add, size: 56, color: context.pal.accent),
            SizedBox(height: 16),
            Text('No tasks yet', style: TextStyle(fontSize: 18)),
            SizedBox(height: 6),
            Text(
              'Add a task and it will ring like an alarm when it is due.',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.pal.muted),
            ),
          ],
        ),
      ),
    );
  }
}
