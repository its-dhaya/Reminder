import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/day_record.dart';
import '../../models/task.dart';
import '../../providers/records_provider.dart';
import '../../providers/services_provider.dart';
import '../../providers/task_provider.dart';
import '../add_task/add_task_screen.dart';
import '../habits/habits_screen.dart';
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
    // Ask for notification / exact-alarm permission once the first frame is up.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => ref.read(alarmServiceProvider).requestPermissions(),
    );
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
                        .where((t) => records[recordKey(t.id, now)]?.done ?? false)
                        .length,
                    total: today.length,
                  ),
                const SectionLabel('Today'),
                if (today.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                    child: Text('Nothing scheduled today.',
                        style: TextStyle(color: AppColors.muted)),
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
                  style: const TextStyle(color: AppColors.blue)),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 8,
              backgroundColor: AppColors.bg,
              color: AppColors.blue,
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
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.alarm_add, size: 56, color: AppColors.blue),
            SizedBox(height: 16),
            Text('No tasks yet', style: TextStyle(fontSize: 18)),
            SizedBox(height: 6),
            Text(
              'Add a task and it will ring like an alarm when it is due.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
