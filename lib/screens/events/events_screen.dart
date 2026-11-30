import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/task.dart';
import '../../providers/task_provider.dart';
import 'add_event_screen.dart';
import 'event_info.dart';

/// Every event, grouped by how it repeats, soonest first.
class EventsScreen extends ConsumerWidget {
  const EventsScreen({super.key});

  void _open(BuildContext context, {Task? existing}) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AddEventScreen(existing: existing)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final events = ref.watch(tasksProvider).where((t) => t.isEvent).toList();

    // Soonest next date first; events that never occur again go last.
    DateTime nextOf(Task t) {
      final n = t.upcoming(now, count: 1);
      return n.isEmpty ? DateTime(9999) : n.first;
    }

    List<Task> sorted(Repeat repeat) =>
        events.where((t) => t.repeat == repeat).toList()
          ..sort((a, b) => nextOf(a).compareTo(nextOf(b)));

    Widget section(String label, List<Task> list) {
      if (list.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel(label),
          for (var i = 0; i < list.length; i++)
            FadeSlideIn(
              key: ValueKey('${label}_${list[i].id}'),
              index: i,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _EventTile(
                  task: list[i],
                  now: now,
                  onTap: () => _open(context, existing: list[i]),
                ),
              ),
            ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Events')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(context),
        icon: const Icon(Icons.add),
        label: const Text('New event'),
      ),
      body: events.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.event_available_outlined,
                        size: 56, color: context.pal.accent),
                    const SizedBox(height: 16),
                    const Text('No events yet', style: TextStyle(fontSize: 18)),
                    const SizedBox(height: 6),
                    Text(
                      'Add birthdays, anniversaries and other dates, once or repeating.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.pal.muted),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
              children: [
                section('Every year', sorted(Repeat.yearly)),
                section('Every month', sorted(Repeat.monthly)),
                section('One time', sorted(Repeat.once)),
              ],
            ),
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({
    required this.task,
    required this.now,
    required this.onTap,
  });

  final Task task;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final countdown = EventInfo.countdown(task, now);
    final soon = countdown == 'Today' || countdown == 'Tomorrow';
    return Panel(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: context.pal.accentSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(EventInfo.icon(task), color: context.pal.accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(task.title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  EventInfo.subtitle(task, now),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: context.pal.muted),
                ),
              ],
            ),
          ),
          if (countdown != null)
            Text(
              countdown,
              style: TextStyle(
                color: soon ? context.pal.accent : context.pal.muted,
                fontWeight: soon ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
        ],
      ),
    );
  }
}
