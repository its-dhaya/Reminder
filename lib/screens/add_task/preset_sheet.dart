import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../models/subtask.dart';
import '../../models/subtask_preset.dart';
import '../../providers/services_provider.dart';

/// Bottom sheet: pick a saved subtask list to add, or save the current one.
/// Pops with the subtasks to add (fresh ids), or null.
class PresetSheet extends ConsumerStatefulWidget {
  const PresetSheet({super.key, required this.current});

  final List<Subtask> current;

  @override
  ConsumerState<PresetSheet> createState() => _PresetSheetState();
}

class _PresetSheetState extends ConsumerState<PresetSheet> {
  late List<SubtaskPreset> _presets;

  @override
  void initState() {
    super.initState();
    _presets = ref.read(storageProvider).loadPresets();
  }

  Future<void> _persist() => ref.read(storageProvider).savePresets(_presets);

  Future<void> _saveCurrent() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save as preset'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Preset name',
            hintText: 'e.g. Morning workout',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    setState(() {
      // Same name = replace.
      _presets = [
        ..._presets.where((p) => p.name != name),
        SubtaskPreset(name: name, subtasks: [...widget.current]),
      ];
    });
    await _persist();
  }

  Future<void> _delete(SubtaskPreset p) async {
    setState(() => _presets = _presets.where((x) => x != p).toList());
    await _persist();
  }

  /// Copies with new ids, so the same preset can be used on several tasks.
  List<Subtask> _fresh(SubtaskPreset p) {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    return [
      for (var i = 0; i < p.subtasks.length; i++)
        Subtask(
          id: '${stamp}_$i',
          name: p.subtasks[i].name,
          seconds: p.subtasks[i].seconds,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.7),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
              child: Text('Subtask presets', style: theme.textTheme.titleLarge),
            ),
            if (widget.current.isNotEmpty)
              ListTile(
                leading: Icon(Icons.bookmark_add_outlined, color: context.pal.accent),
                title: const Text('Save current subtasks as a preset'),
                onTap: _saveCurrent,
              ),
            if (_presets.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'No presets yet. Add subtasks to a task, then save them here to reuse on other tasks.',
                  style: TextStyle(color: context.pal.muted),
                ),
              ),
            for (final p in _presets)
              ListTile(
                leading: const Icon(Icons.checklist),
                title: Text(p.name),
                subtitle: Text('${p.subtasks.length} subtasks',
                    style: TextStyle(color: context.pal.muted)),
                trailing: IconButton(
                  tooltip: 'Delete preset',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _delete(p),
                ),
                onTap: () => Navigator.of(context).pop(_fresh(p)),
              ),
          ],
        ),
      ),
    );
  }
}
