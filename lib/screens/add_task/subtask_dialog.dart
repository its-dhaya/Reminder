import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/subtask.dart';

/// Asks for a subtask name and its default timer length (minutes + seconds).
class SubtaskDialog extends StatefulWidget {
  const SubtaskDialog({super.key});

  @override
  State<SubtaskDialog> createState() => _SubtaskDialogState();
}

class _SubtaskDialogState extends State<SubtaskDialog> {
  final _name = TextEditingController();
  final _min = TextEditingController(text: '1');
  final _sec = TextEditingController(text: '0');
  bool _timed = true;

  @override
  void dispose() {
    _name.dispose();
    _min.dispose();
    _sec.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    final seconds = _timed
        ? (int.tryParse(_min.text) ?? 0) * 60 + (int.tryParse(_sec.text) ?? 0)
        : 0;
    if (name.isEmpty || (_timed && seconds <= 0)) return;
    Navigator.of(context).pop(Subtask(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name,
      seconds: seconds,
    ));
  }

  Widget _number(TextEditingController c, String label) => TextField(
        controller: c,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New subtask'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Name',
              hintText: 'e.g. Plank',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Timer'),
            subtitle: Text(_timed ? 'Rings when time is up' : 'Plain checkbox'),
            value: _timed,
            onChanged: (v) => setState(() => _timed = v),
          ),
          if (_timed)
            Row(
              children: [
                Expanded(child: _number(_min, 'Minutes')),
                const SizedBox(width: 12),
                Expanded(child: _number(_sec, 'Seconds')),
              ],
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Add')),
      ],
    );
  }
}
