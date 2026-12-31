import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/date_utils.dart';
import '../../core/haptics.dart';
import '../../core/task_icons.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/subtask.dart';
import '../../models/task.dart';
import '../../providers/settings_provider.dart';
import '../../providers/task_provider.dart';
import '../../services/ringtone_picker.dart';
import 'sound_chooser.dart';
import 'preset_sheet.dart';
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
  String? _icon;
  late int _target;
  late List<int> _extra;

  static const _ringOptions = [30, 60, 120, 300, 600];

  @override
  void initState() {
    super.initState();
    final t = widget.existing;
    _title = TextEditingController(text: t?.title ?? '');
    _time = t == null
        ? TimeOfDay.now()
        : TimeOfDay(hour: t.hour, minute: t.minute);
    _repeat = t?.repeat ??
        (widget.initialDate != null ? Repeat.once : Repeat.daily);
    _days = {...?t?.days};
    _date = t?.date ?? dateOnly(widget.initialDate ?? DateTime.now());
    _subtasks = [...?t?.subtasks];
    // New tasks start from the defaults chosen in Settings.
    final defaults = ref.read(settingsProvider);
    _soundUri = t == null ? defaults.defaultSoundUri : t.soundUri;
    _soundName = t == null ? defaults.defaultSoundName : t.soundName;
    _ringSeconds = t?.ringSeconds ?? defaults.defaultRingSeconds;
    _icon = t?.icon;
    _target = t?.target ?? 1;
    _extra = [...?t?.extraTimes];
    _initialSig = _signature(); // snapshot to detect unsaved changes
  }

  late String _initialSig;

  String _signature() => [
        _title.text.trim(),
        _icon ?? '',
        _time.hour,
        _time.minute,
        _repeat.name,
        (_days.toList()..sort()).join(','),
        dateOnly(_date).toIso8601String(),
        _subtasks.map((s) => '${s.id}:${s.name}:${s.seconds}').join('|'),
        _soundUri ?? '',
        _ringSeconds,
        _target,
        _extra.join(','),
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
    final picked = await chooseSound(context, current: _soundUri);
    if (picked == null) return;
    setState(() {
      _soundUri = picked.uri;
      _soundName = picked.name;
    });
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

  /// Adds a subtask, or edits the one at [index].
  Future<void> _editSubtask({int? index}) async {
    final sub = await showDialog<Subtask>(
      context: context,
      builder: (_) =>
          SubtaskDialog(initial: index == null ? null : _subtasks[index]),
    );
    if (sub == null) return;
    setState(() {
      if (index == null) {
        _subtasks.add(sub);
      } else {
        _subtasks[index] = sub;
      }
    });
  }

  Future<void> _openPresets() async {
    final picked = await showModalBottomSheet<List<Subtask>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => PresetSheet(current: _subtasks),
    );
    if (picked != null && picked.isNotEmpty) {
      setState(() => _subtasks.addAll(picked));
    }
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
    // A one-time task whose time already passed can still be renamed or have its
    // subtasks changed; the "future" check only applies to a new or moved time.
    final old0 = widget.existing;
    final timeChanged = old0 == null ||
        old0.repeat != _repeat ||
        old0.hour != _time.hour ||
        old0.minute != _time.minute ||
        old0.date != dateOnly(_date);
    if (_repeat == Repeat.once && timeChanged) {
      final when =
          DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);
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
      icon: _icon,
      pinned: old?.pinned ?? false,
      pausedFrom: old?.pausedFrom,
      pausedUntil: old?.pausedUntil,
      target: _target,
      extraTimes: (_repeat == Repeat.daily || _repeat == Repeat.weekdays)
          ? _extra
          : const [],
    );
    await notifier.save(task);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _addExtraTime() async {
    final t = await showTimePicker(context: context, initialTime: _time);
    if (t == null) return;
    final v = t.hour * 60 + t.minute;
    if (v == _time.hour * 60 + _time.minute || _extra.contains(v)) return;
    setState(() => _extra = [..._extra, v]..sort());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final editing = widget.existing != null;

    final page = Scaffold(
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
          const SizedBox(height: 14),
          SizedBox(
            height: 50,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final e in taskIcons.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      // Tap the chosen icon again to clear it.
                      onTap: () =>
                          setState(() => _icon = _icon == e.key ? null : e.key),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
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
                              ? (context.pal.accent.computeLuminance() > 0.5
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
          const SizedBox(height: 16),
          TimeHero(
            time: _time,
            onPick: _pickTime,
            onSet: (t) => setState(() => _time = t),
            onIn: _setIn,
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
                  Text('${_date.day} ${monthNames[_date.month - 1]} ${_date.year}',
                      style: theme.textTheme.titleMedium),
                ],
              ),
            ),
          if (_repeat == Repeat.weekdays)
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('Remind me on', style: theme.textTheme.titleSmall),
                      const Spacer(),
                      Text('${_days.length} days',
                          style: TextStyle(color: context.pal.muted)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
          if (_repeat == Repeat.daily || _repeat == Repeat.weekdays) ...[
            const SectionLabel('More times a day (optional)'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final v in _extra)
                  InputChip(
                    label: Text(formatClock(v ~/ 60, v % 60)),
                    onDeleted: () => setState(() => _extra.remove(v)),
                  ),
                if (_extra.length < 4)
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 18),
                    label: const Text('Add time'),
                    onPressed: _addExtraTime,
                  ),
              ],
            ),
          ],
          const SectionLabel('Goal per day (optional)'),
          Panel(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _target <= 1
                        ? 'Just once (a normal task)'
                        : 'Do it $_target times a day',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  onPressed: _target > 1 ? () => setState(() => _target--) : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text('$_target',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
                IconButton(
                  onPressed:
                      _target < 99 ? () => setState(() => _target++) : null,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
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
          // Drag the handle on the right to change the order.
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: _subtasks.length,
            onReorderStart: (_) => Haptics.tap(),
            onReorder: (oldIndex, newIndex) {
              if (newIndex > oldIndex) newIndex -= 1;
              setState(() {
                final item = _subtasks.removeAt(oldIndex);
                _subtasks.insert(newIndex, item);
              });
            },
            // The dragged row lifts slightly instead of getting a white shadow.
            proxyDecorator: (child, index, animation) => AnimatedBuilder(
              animation: animation,
              builder: (context, child) => Transform.scale(
                scale: 1 + 0.03 * Curves.easeInOut.transform(animation.value),
                child: Material(type: MaterialType.transparency, child: child),
              ),
              child: child,
            ),
            itemBuilder: (context, i) {
              final sub = _subtasks[i];
              return Padding(
                key: ValueKey(sub.id),
                padding: const EdgeInsets.only(bottom: 8),
                child: Panel(
                  onTap: () => _editSubtask(index: i),
                  padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(sub.name, style: theme.textTheme.titleMedium),
                      ),
                      Text(sub.hasTimer ? formatDuration(sub.seconds) : 'No timer',
                          style: TextStyle(color: context.pal.muted)),
                      IconButton(
                        tooltip: 'Remove',
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: () => setState(() => _subtasks.removeAt(i)),
                      ),
                      ReorderableDragStartListener(
                        index: i,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(4, 12, 12, 12),
                          child: Icon(Icons.drag_handle, color: context.pal.muted),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          Wrap(
            spacing: 4,
            children: [
              TextButton.icon(
                onPressed: _editSubtask,
                icon: const Icon(Icons.add),
                label: const Text('Add subtask'),
              ),
              TextButton.icon(
                onPressed: _openPresets,
                icon: const Icon(Icons.bookmarks_outlined),
                label: const Text('Presets'),
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _save,
            child: const Text('Save task'),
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
