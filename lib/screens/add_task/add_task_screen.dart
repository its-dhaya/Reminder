import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/date_utils.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/subtask.dart';
import '../../models/task.dart';
import '../../providers/task_provider.dart';
import '../../services/ringtone_picker.dart';
import 'subtask_dialog.dart';

/// Create a task, or edit [existing].
class AddTaskScreen extends ConsumerStatefulWidget {
  const AddTaskScreen({super.key, this.existing, this.initialDate});

  final Task? existing;

  /// Opens a new task as a one-time task on this day (used by the calendar).
  final DateTime? initialDate;

  @override
  ConsumerState<AddTaskScreen> createState() => _AddTaskScreenState();
}

class _AddTaskScreenState extends ConsumerState<AddTaskScreen> {
  late final TextEditingController _title;
  late TimeOfDay _time;
  late Repeat _repeat;
  late Set<int> _days;
  late DateTime _date;
  late List<Subtask> _subtasks;
  String? _soundUri;
  String? _soundName;
  late int _ringSeconds;

  static const _ringOptions = [30, 60, 120, 300, 600];

  @override
  void initState() {
    super.initState();
    final t = widget.existing;
    _title = TextEditingController(text: t?.title ?? '');
    _time =
        t == null ? TimeOfDay.now() : TimeOfDay(hour: t.hour, minute: t.minute);
    _repeat =
        t?.repeat ?? (widget.initialDate != null ? Repeat.once : Repeat.daily);
    _days = {...?t?.days};
    _date = t?.date ?? dateOnly(widget.initialDate ?? DateTime.now());
    _subtasks = [...?t?.subtasks];
    _soundUri = t?.soundUri;
    _soundName = t?.soundName;
    _ringSeconds = t?.ringSeconds ?? 120;
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _pickDate() async {
    final first = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(first) ? first : _date,
      firstDate: first,
      lastDate: first.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  String _ringLabel(int s) => s < 60 ? '$s sec' : '${s ~/ 60} min';

  Future<void> _chooseSound() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: const Text('Default alarm sound'),
              onTap: () => Navigator.of(ctx).pop('default'),
            ),
            ListTile(
              leading: const Icon(Icons.library_music_outlined),
              title: const Text('Phone ringtones'),
              onTap: () => Navigator.of(ctx).pop('system'),
            ),
            ListTile(
              leading: const Icon(Icons.folder_open_outlined),
              title: const Text('Choose a file from storage'),
              onTap: () => Navigator.of(ctx).pop('file'),
            ),
          ],
        ),
      ),
    );
    if (choice == null) return;

    if (choice == 'default') {
      setState(() {
        _soundUri = null;
        _soundName = null;
      });
      return;
    }

    try {
      final picked = choice == 'system'
          ? await RingtonePicker.pickSystem(current: _soundUri)
          : await RingtonePicker.pickFile();
      if (picked != null) {
        setState(() {
          _soundUri = picked.uri;
          _soundName = picked.name;
        });
      }
    } on PlatformException catch (e) {
      _toast(e.message ?? 'Could not use that sound');
    }
  }

  /// Sets the time to "now + [minutes]". For a new task it also becomes a
  /// one-time task, since a quick reminder is not meant to repeat.
  void _setIn(int minutes) {
    final t = DateTime.now().add(Duration(minutes: minutes));
    setState(() {
      _time = TimeOfDay.fromDateTime(t);
      _date = dateOnly(t);
      if (widget.existing == null) _repeat = Repeat.once;
    });
  }

  /// Rings the chosen sound in a moment, using the same path as a real alarm.
  Future<void> _testSound() async {
    await AlarmSound.schedule(
      id: 999999999,
      atMillis: DateTime.now().millisecondsSinceEpoch + 1500,
      uri: _soundUri,
      seconds: _ringSeconds,
    );
    _toast('Ringing in a moment. Use Stop in the notification to end it.');
  }

  Future<void> _addSubtask() async {
    final sub = await showDialog<Subtask>(
      context: context,
      builder: (_) => const SubtaskDialog(),
    );
    if (sub != null) setState(() => _subtasks.add(sub));
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      _toast('Give the task a name');
      return;
    }
    if (_repeat == Repeat.weekdays && _days.isEmpty) {
      _toast('Pick at least one day');
      return;
    }
    if (_repeat == Repeat.once) {
      final when = DateTime(
          _date.year, _date.month, _date.day, _time.hour, _time.minute);
      if (!when.isAfter(DateTime.now())) {
        _toast('Pick a time in the future');
        return;
      }
    }

    final notifier = ref.read(tasksProvider.notifier);
    final old = widget.existing;
    final task = Task(
      id: old?.id ?? await notifier.newId(),
      title: title,
      hour: _time.hour,
      minute: _time.minute,
      repeat: _repeat,
      days: _repeat == Repeat.weekdays ? _days : const {},
      date: _repeat == Repeat.once ? dateOnly(_date) : null,
      createdOn: old?.createdOn ?? dateOnly(DateTime.now()),
      subtasks: _subtasks,
      soundUri: _soundUri,
      soundName: _soundName,
      ringSeconds: _ringSeconds,
    );
    await notifier.save(task);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final editing = widget.existing != null;

    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit task' : 'New task')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _title,
            autofocus: !editing,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Task',
              hintText: 'e.g. Exercise',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Panel(
            onTap: _pickTime,
            child: Row(
              children: [
                Icon(Icons.access_time, color: context.pal.accent),
                const SizedBox(width: 12),
                Text(formatClock(_time.hour, _time.minute),
                    style: theme.textTheme.headlineSmall),
                const Spacer(),
                Text('Time', style: TextStyle(color: context.pal.muted)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Quick "in X minutes" buttons for urgent reminders.
          Wrap(
            spacing: 8,
            children: [
              for (final m in const [5, 15, 30, 60])
                ActionChip(
                  label: Text(m < 60 ? '+$m min' : '+1 hr'),
                  onPressed: () => _setIn(m),
                ),
            ],
          ),
          const SectionLabel('Repeat'),
          SegmentedButton<Repeat>(
            segments: const [
              ButtonSegment(value: Repeat.once, label: Text('Once')),
              ButtonSegment(value: Repeat.daily, label: Text('Every day')),
              ButtonSegment(value: Repeat.weekdays, label: Text('Custom')),
            ],
            selected: {_repeat},
            onSelectionChanged: (s) => setState(() => _repeat = s.first),
          ),
          const SizedBox(height: 12),
          if (_repeat == Repeat.once)
            Panel(
              onTap: _pickDate,
              child: Row(
                children: [
                  Icon(Icons.event, color: context.pal.accent),
                  const SizedBox(width: 12),
                  Text(
                      '${_date.day} ${monthNames[_date.month - 1]} ${_date.year}',
                      style: theme.textTheme.titleMedium),
                ],
              ),
            ),
          if (_repeat == Repeat.weekdays)
            Wrap(
              spacing: 8,
              children: [
                for (var i = 0; i < 7; i++)
                  FilterChip(
                    label: Text(weekdayShort[i]),
                    selected: _days.contains(i + 1),
                    onSelected: (on) => setState(() {
                      if (on) {
                        _days.add(i + 1);
                      } else {
                        _days.remove(i + 1);
                      }
                    }),
                  ),
              ],
            ),
          const SectionLabel('Alarm'),
          Panel(
            onTap: _chooseSound,
            child: Row(
              children: [
                Icon(Icons.music_note, color: context.pal.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Sound', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        _soundName ?? 'Default alarm sound',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: context.pal.muted),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: context.pal.muted),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text('Ring for', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final s in _ringOptions)
                ChoiceChip(
                  label: Text(_ringLabel(s)),
                  selected: _ringSeconds == s,
                  onSelected: (_) => setState(() => _ringSeconds = s),
                ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _testSound,
            icon: const Icon(Icons.play_arrow),
            label: Text('Test sound (${_ringLabel(_ringSeconds)})'),
          ),
          const SectionLabel('Subtasks (optional)'),
          for (var i = 0; i < _subtasks.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Panel(
                padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(_subtasks[i].name,
                          style: theme.textTheme.titleMedium),
                    ),
                    Text(
                        _subtasks[i].hasTimer
                            ? formatDuration(_subtasks[i].seconds)
                            : 'No timer',
                        style: TextStyle(color: context.pal.muted)),
                    IconButton(
                      tooltip: 'Remove',
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => setState(() => _subtasks.removeAt(i)),
                    ),
                  ],
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _addSubtask,
              icon: const Icon(Icons.add),
              label: const Text('Add subtask'),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _save,
            child: const Text('Save task'),
          ),
        ),
      ),
    );
  }
}
