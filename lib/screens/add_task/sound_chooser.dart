import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/ringtone_picker.dart';

/// The sound someone picked. [uri] null = the phone's default alarm sound.
class SoundResult {
  const SoundResult(this.uri, this.name);

  final String? uri;
  final String? name;
}

/// Bottom sheet: default / phone ringtones / a file. Returns null when cancelled.
/// Used by the task form and by Settings (defaults for new tasks).
Future<SoundResult?> chooseSound(BuildContext context, {String? current}) async {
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
  if (choice == null) return null;
  if (choice == 'default') return const SoundResult(null, null);

  try {
    final picked = choice == 'system'
        ? await RingtonePicker.pickSystem(current: current)
        : await RingtonePicker.pickFile();
    if (picked == null) return null;
    return SoundResult(picked.uri, picked.name);
  } on PlatformException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message ?? 'Could not use that sound')));
    }
    return null;
  }
}
