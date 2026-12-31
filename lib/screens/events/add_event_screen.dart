import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/date_utils.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/task.dart';
import '../../providers/task_provider.dart';

/// Create or edit an event: a name, a date, a time and an optional repeat.
class AddEventScreen extends ConsumerStatefulWidget {
  const AddEventScreen({super.key, this.existing, this.initialDate});

  final Task? existing;

  /// Pre-selected date (used by the calendar).
  final DateTime? initialDate;

  @override
  ConsumerState<AddEventScreen> createState() => _AddEventScreenState();
}

class _AddEventScreenState extends ConsumerState<AddEventScreen> {
  /// Tap to fill the name. [monthly] suggestions also switch the repeat to monthly.
  static const _suggestions = <({String label, bool monthly})>[
    (label: 'Birthday', monthly: false),
    (label: 'Anniversary', monthly: false),
    (label: 'Sports day', monthly: false),
    (label: 'Annual day', monthly: false),
    (label: 'Bill due', monthly: true),
  ];

  late final TextEditingController _title;
  late DateTime _date;
  late TimeOfDay _time;
  late bool _repeat;
  late bool _monthly;
  late bool _headsUp;

  @override
  void initState() {
    super.initState();
    final t = widget.existing;
    _title = TextEditingController(text: t?.title ?? '');
    _date = t?.date ?? dateOnly(widget.initialDate ?? DateTime.now());
    _time = t == null
        ? const TimeOfDay(hour: 8, minute: 0)
        : TimeOfDay(hour: t.hour, minute: t.minute);
    _repeat = t == null ? true : t.repeat != Repeat.once;
    _monthly = t?.repeat == Repeat.monthly;
    _headsUp = t?.headsUp ?? true;
    _initialSig = _signature(); // snapshot to detect unsaved changes
  }

  late String _initialSig;

  String _signature() => [
        _title.text.trim(),
        dateOnly(_date).toIso8601String(),
        _time.hour,
        _time.minute,
        _repeat,
        _monthly,
        _headsUp,
      ].join('~');

  /// Back button / swipe: ask before throwing away unsaved changes.
  Future<void> _confirmLeave() async {
    if (_signature() == _initialSig) {
      Navigator.of(context).pop();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('What you changed has not been saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _suggest(({String label, bool monthly}) s) {
    setState(() {
      _title.value = TextEditingValue(
        text: s.label,
        selection: TextSelection.collapsed(offset: s.label.length),
      );
      if (_repeat) _monthly = s.monthly;
    });
  }

  Future<void> _pickDate() async {
    final now = dateOnly(DateTime.now());
    // Repeating dates may start in the past (e.g. a birthday); one-time ones may not.
    final first = _repeat ? DateTime(now.year - 5) : now;
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(first) ? first : _date,
      firstDate: first,
      lastDate: DateTime(now.year + 20),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      _toast('Give the event a name');
      return;
    }
    if (!_repeat) {
      final when =
          DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);
      if (!when.isAfter(DateTime.now())) {
        _toast('Pick a time in the future');
        return;
      }
    }

    final old = widget.existing;
    final notifier = ref.read(tasksProvider.notifier);
    final task = Task(
      id: old?.id ?? await notifier.newId(),
      title: title,
      hour: _time.hour,
      minute: _time.minute,
      repeat: !_repeat
          ? Repeat.once
          : (_monthly ? Repeat.monthly : Repeat.yearly),
      date: dateOnly(_date),
      createdOn: old?.createdOn ?? dateOnly(DateTime.now()),
      // Older birthday entries keep their type (and age); everything else is an event.
      type: old?.type == TaskType.birthday ? TaskType.birthday : TaskType.event,
      birthYear: old?.birthYear,
      headsUp: _headsUp,
    );
    await notifier.save(task);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final task = widget.existing;
    if (task == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete event?'),
        content: Text('"${task.title}" will be removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final undo = await ref.read(tasksProvider.notifier).removeUndoable(task);
    if (mounted) Navigator.of(context).pop();
    showUndoDelete(messenger, task.title, undo);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final editing = widget.existing != null;
    final d = _date;

    final page = Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Edit event' : 'New event'),
        actions: [
          if (editing)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Quick names: tap one, or just type your own.
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final s in _suggestions)
                ActionChip(label: Text(s.label), onPressed: () => _suggest(s)),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _title,
            autofocus: !editing,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Event name',
              hintText: "e.g. Ammu's birthday",
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Panel(
            onTap: _pickDate,
            child: Row(
              children: [
                Icon(Icons.event, color: context.pal.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('${d.day} ${monthNames[d.month - 1]} ${d.year}',
                      style: theme.textTheme.titleMedium),
                ),
                Icon(Icons.chevron_right, color: context.pal.muted),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Panel(
            onTap: _pickTime,
            child: Row(
              children: [
                Icon(Icons.access_time, color: context.pal.accent),
                const SizedBox(width: 12),
                Text(formatClock(_time.hour, _time.minute),
                    style: theme.textTheme.headlineSmall),
                const Spacer(),
                Text('Alarm time', style: TextStyle(color: context.pal.muted)),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: const Text('Repeat'),
            subtitle: Text(_repeat
                ? (_monthly ? 'Every month on the ${ordinal(d.day)}' : 'Every year on ${d.day} ${monthNames[d.month - 1]}')
                : 'Only once'),
            value: _repeat,
            onChanged: (v) => setState(() => _repeat = v),
          ),
          if (_repeat)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 6),
              child: Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Every year'),
                    selected: !_monthly,
                    onSelected: (_) => setState(() => _monthly = false),
                  ),
                  ChoiceChip(
                    label: const Text('Every month'),
                    selected: _monthly,
                    onSelected: (_) => setState(() => _monthly = true),
                  ),
                ],
              ),
            ),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: const Text('Remind me the evening before'),
            subtitle: const Text('A quiet notification at 8:00 PM, not an alarm'),
            value: _headsUp,
            onChanged: (v) => setState(() => _headsUp = v),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _save,
            child: const Text('Save event'),
          ),
        ),
      ),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: page,
    );
  }
}
