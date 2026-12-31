import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/date_utils.dart';
import '../../core/task_icons.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/task.dart';
import '../../providers/services_provider.dart';
import '../../providers/task_provider.dart';

/// A short first-run tour: welcome, what to remind you about, when.
/// It creates the first reminder at the end. Skipping is always possible.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  final _pages = PageController();
  final _title = TextEditingController();
  int _page = 0;
  String? _icon;
  TimeOfDay _time = const TimeOfDay(hour: 7, minute: 0);
  final Set<int> _days = {1, 2, 3, 4, 5, 6, 7};

  static const _ideas = [
    ('Exercise', 'fitness'),
    ('Read', 'book'),
    ('Drink water', 'water'),
    ('Study', 'study'),
    ('Medicine', 'pill'),
    ('Sleep early', 'sleep'),
  ];

  @override
  void dispose() {
    _pages.dispose();
    _title.dispose();
    super.dispose();
  }

  void _go(int page) {
    setState(() => _page = page);
    _pages.animateToPage(page,
        duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
  }

  Future<void> _leave() async {
    await ref.read(storageProvider).setWelcomeDone();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _finish() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      _go(1);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Give your reminder a name')));
      return;
    }
    if (_days.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Pick at least one day')));
      return;
    }
    final notifier = ref.read(tasksProvider.notifier);
    final every = _days.length == 7;
    final task = Task(
      id: await notifier.newId(),
      title: title,
      hour: _time.hour,
      minute: _time.minute,
      repeat: every ? Repeat.daily : Repeat.weekdays,
      days: every ? const {} : {..._days},
      createdOn: dateOnly(DateTime.now()),
      icon: _icon,
    );
    await notifier.save(task);
    await _leave();
  }

  Widget _progress() => Row(
        children: [
          for (var i = 0; i < 3; i++)
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                height: 4,
                margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  color: i <= _page
                      ? Theme.of(context).colorScheme.onSurface
                      : context.pal.muted.withAlpha(50),
                ),
              ),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = _page == 2;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            children: [
              _progress(),
              const SizedBox(height: 8),
              Expanded(
                child: PageView(
                  controller: _pages,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    // 1. Welcome
                    SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 16),
                          HeroCard(
                            padding: const EdgeInsets.symmetric(vertical: 36),
                            child: const Center(
                                child: EmptyArt(icon: Icons.alarm, size: 200)),
                          ),
                          const SizedBox(height: 28),
                          Text('A calmer start\nto every day.',
                              style: theme.textTheme.displaySmall),
                          const SizedBox(height: 10),
                          Text(
                            'Set a reminder once. It rings like an alarm, '
                            'and tracks your streak. No clutter.',
                            style: TextStyle(color: context.pal.muted),
                          ),
                        ],
                      ),
                    ),
                    // 2. What
                    SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 16),
                          Text('What should we\nremind you about?',
                              style: theme.textTheme.headlineMedium),
                          const SizedBox(height: 8),
                          Text('Pick an idea or type your own.',
                              style: TextStyle(color: context.pal.muted)),
                          const SizedBox(height: 18),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final idea in _ideas)
                                SoftPill(
                                  label: idea.$1,
                                  selected: _title.text == idea.$1,
                                  onTap: () => setState(() {
                                    _title.text = idea.$1;
                                    _icon = idea.$2;
                                  }),
                                ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          TextField(
                            controller: _title,
                            textCapitalization: TextCapitalization.sentences,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Reminder',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 50,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              children: [
                                for (final e in taskIcons.entries)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: GestureDetector(
                                      onTap: () => setState(() =>
                                          _icon = _icon == e.key ? null : e.key),
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 180),
                                        width: 50,
                                        height: 50,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: _icon == e.key
                                              ? context.pal.accent
                                              : context.pal.surface,
                                        ),
                                        child: Icon(
                                          e.value,
                                          color: _icon == e.key
                                              ? (context.pal.accent
                                                          .computeLuminance() >
                                                      0.5
                                                  ? Colors.black
                                                  : Colors.white)
                                              : context.pal.muted,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    // 3. When
                    SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 16),
                          Text('When should we\nnudge you?',
                              style: theme.textTheme.headlineMedium),
                          const SizedBox(height: 18),
                          TimeHero(
                            time: _time,
                            onPick: _pickTime,
                            onSet: (t) => setState(() => _time = t),
                            onIn: (m) {
                              final t =
                                  DateTime.now().add(Duration(minutes: m));
                              setState(() => _time = TimeOfDay.fromDateTime(t));
                            },
                          ),
                          const SizedBox(height: 14),
                          Panel(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text('Remind me on',
                                        style: theme.textTheme.titleSmall),
                                    const Spacer(),
                                    Text('${_days.length} days',
                                        style:
                                            TextStyle(color: context.pal.muted)),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    for (var i = 0; i < 7; i++)
                                      DayDot(
                                        letter: weekdayShort[i].substring(0, 1),
                                        on: _days.contains(i + 1),
                                        onTap: () => setState(() {
                                          if (_days.contains(i + 1)) {
                                            _days.remove(i + 1);
                                          } else {
                                            _days.add(i + 1);
                                          }
                                        }),
                                      ),
                                  ],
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
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56)),
                onPressed: last ? _finish : () => _go(_page + 1),
                child: Text(_page == 0
                    ? 'Get started'
                    : (last ? 'Create reminder' : 'Continue')),
              ),
              TextButton(
                onPressed: _page == 0 ? _leave : () => _go(_page - 1),
                child: Text(_page == 0 ? 'Skip for now' : 'Back'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
