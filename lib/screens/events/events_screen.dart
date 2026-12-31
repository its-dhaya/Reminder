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

    // The event coming up soonest.
    Task? nextUp;
    for (final t in events) {
      if (t.upcoming(now, count: 1).isEmpty && !t.isScheduledOn(now)) continue;
      if (nextUp == null || nextOf(t).isBefore(nextOf(nextUp))) nextUp = t;
    }

    final next = nextUp;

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
      body: events.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const EmptyArt(icon: Icons.cake_outlined),
                    const SizedBox(height: 20),
                    Text('No events yet',
                        style: Theme.of(context).textTheme.headlineSmall),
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
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
              children: [
                if (next != null)
                  _NextUpCard(
                      task: next,
                      now: now,
                      onTap: () => _open(context, existing: next)),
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
    final base = _hueOfEvent(task);
    return Panel(
      color: softTint(context, base),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: base.withAlpha(70),
              shape: BoxShape.circle,
            ),
            child: Icon(EventInfo.icon(task), color: base),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(task.title,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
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

/// Birthdays pink, yearly lilac, monthly sky, one-time amber.
Color _hueOfEvent(Task t) {
  if (t.type == TaskType.birthday) return pastelHues[4];
  switch (t.repeat) {
    case Repeat.yearly:
      return pastelHues[1];
    case Repeat.monthly:
      return pastelHues[3];
    case Repeat.once:
    case Repeat.daily:
    case Repeat.weekdays:
      return pastelHues[5];
  }
}

/// Big card for the event that is coming up soonest.
class _NextUpCard extends StatelessWidget {
  const _NextUpCard({required this.task, required this.now, required this.onTap});

  final Task task;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final countdown = EventInfo.countdown(task, now) ?? '';
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: GestureDetector(
        onTap: onTap,
        child: HeroCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('NEXT UP',
                        style: theme.textTheme.labelSmall?.copyWith(
                            color: context.pal.muted, letterSpacing: 1.2)),
                    const SizedBox(height: 6),
                    Text(task.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(EventInfo.subtitle(task, now),
                        style: TextStyle(color: context.pal.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: context.pal.surface.withAlpha(210),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(countdown,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 15)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
