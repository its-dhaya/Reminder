import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/date_utils.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers/records_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/services_provider.dart';
import '../../providers/task_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/timer_provider.dart';
import '../../services/device_bridge.dart';
import '../add_task/sound_chooser.dart';
import '../welcome/welcome_screen.dart';

/// Theme, backup / restore and alarm reliability.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with WidgetsBindingObserver {
  bool? _batteryRestricted;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkBattery();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Re-check after coming back from the system settings page.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkBattery();
  }

  Future<void> _checkBattery() async {
    final restricted = await DeviceBridge.isBatteryRestricted();
    if (mounted) setState(() => _batteryRestricted = restricted);
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  // ------------------------------------------------------------------ backup

  Future<void> _export() async {
    final storage = ref.read(storageProvider);
    try {
      final saved = await DeviceBridge.saveFile(
        'reminder-backup-${dayKey(DateTime.now())}.json',
        storage.exportAll(),
      );
      if (saved) await storage.markBackupDone();
      _toast(saved ? 'Backup saved' : 'Backup cancelled');
    } catch (_) {
      _toast('Could not save the backup');
    }
  }

  Future<void> _import() async {
    String? text;
    try {
      text = await DeviceBridge.openFile();
    } catch (_) {
      _toast('Could not open that file');
      return;
    }
    if (text == null || !mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore backup?'),
        content: const Text(
            'This replaces all current tasks and history with the backup.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _applyBackup(text);
  }

  Future<void> _applyBackup(String text) async {
    final storage = ref.read(storageProvider);
    final alarms = ref.read(alarmServiceProvider);
    final oldTasks = ref.read(tasksProvider);
    try {
      // Validates the file before changing anything.
      final count = await storage.importAll(text);
      for (final t in oldTasks) {
        await alarms.removeTask(t.id);
      }
      ref.invalidate(tasksProvider);
      ref.invalidate(recordsProvider);
      ref.invalidate(settingsProvider);
      ref.invalidate(themeProvider);
      alarms.snoozeMinutes = storage.snoozeMinutes;
      ref.invalidate(timerProvider);
      await alarms.rebuildAll(ref.read(tasksProvider));
      _toast('Restored $count tasks');
    } catch (_) {
      _toast('That file is not a valid Reminder backup');
    }
  }

  Future<void> _pickSnapshot() async {
    final storage = ref.read(storageProvider);
    final list = storage.snapshots();
    if (list.isEmpty) {
      _toast('No automatic copy yet. The first one is made within a week.');
      return;
    }
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Automatic copies',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            ),
            for (final s in list)
              ListTile(
                leading: const Icon(Icons.history),
                title: Text(_when(s['at'] as int)),
                subtitle: Text('${s['tasks']} tasks'),
                onTap: () => Navigator.of(ctx).pop(s),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore this copy?'),
        content: Text(
            'Tasks and history go back to ${_when(picked['at'] as int)}. Anything newer is replaced.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Restore')),
        ],
      ),
    );
    if (ok != true) return;
    await _applyBackup(picked['data'] as String);
  }

  String _when(int millis) {
    final d = DateTime.fromMillisecondsSinceEpoch(millis);
    return '${d.day} ${monthNames[d.month - 1]} ${d.year}, ${formatClock(d.hour, d.minute)}';
  }

  /// Start from scratch: offers a backup first.
  Future<void> _startFresh() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Start from scratch?'),
        content: const Text(
            'All tasks, events and habit history will be deleted. Your theme and settings stay.\n\nBack up first?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel')),
          TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.missed),
              onPressed: () => Navigator.of(ctx).pop('fresh'),
              child: const Text('Start fresh')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop('backup'),
              child: const Text('Backup')),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'backup') {
      final storage = ref.read(storageProvider);
      bool saved = false;
      try {
        saved = await DeviceBridge.saveFile(
          'reminder-backup-${dayKey(DateTime.now())}.json',
          storage.exportAll(),
        );
        if (saved) await storage.markBackupDone();
      } catch (_) {}
      if (!saved) {
        _toast('Backup not saved, nothing was deleted');
        return;
      }
    }
    final storage = ref.read(storageProvider);
    final alarms = ref.read(alarmServiceProvider);
    final oldTasks = ref.read(tasksProvider);
    for (final t in oldTasks) {
      await alarms.removeTask(t.id);
    }
    await storage.resetAll();
    ref.invalidate(tasksProvider);
    ref.invalidate(recordsProvider);
    ref.invalidate(timerProvider);
    _toast('All clear. Starting fresh.');
  }

  // ------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentId = ref.watch(themeProvider);
    final settings = ref.watch(settingsProvider);
    final restricted = _batteryRestricted;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _SettingsCard(
            icon: Icons.palette_outlined,
            color: pastelHues[1],
            title: 'Theme',
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                      value: 'system',
                      icon: Icon(Icons.brightness_auto_outlined),
                      label: Text('System')),
                  ButtonSegment(
                      value: 'light',
                      icon: Icon(Icons.light_mode_outlined),
                      label: Text('Light')),
                  ButtonSegment(
                      value: 'dark',
                      icon: Icon(Icons.dark_mode_outlined),
                      label: Text('Dark')),
                ],
                selected: {currentId},
                onSelectionChanged: (s) =>
                    ref.read(themeProvider.notifier).select(s.first),
              ),
            ),
          ),
          _SettingsCard(
            icon: Icons.text_fields,
            color: pastelHues[3],
            title: 'Display',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Text size', style: theme.textTheme.titleSmall),
                const SizedBox(height: 10),
                SegmentedButton<double>(
                  segments: const [
                    ButtonSegment(value: 0.9, label: Text('Small')),
                    ButtonSegment(value: 1.0, label: Text('Normal')),
                    ButtonSegment(value: 1.15, label: Text('Large')),
                  ],
                  selected: {settings.textScale},
                  onSelectionChanged: (s) =>
                      ref.read(settingsProvider.notifier).setTextScale(s.first),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Vibration feedback'),
                  subtitle: const Text('A light tap when you tick, swipe or switch tabs'),
                  value: settings.haptics,
                  onChanged: (v) =>
                      ref.read(settingsProvider.notifier).setHaptics(v),
                ),
              ],
            ),
          ),
          _SettingsCard(
            icon: Icons.tune,
            color: pastelHues[2],
            title: 'New task defaults',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Used when you create a task. Each task can still change them.',
                  style: TextStyle(color: context.pal.muted),
                ),
                const SizedBox(height: 14),
                Text('Alarm sound', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await chooseSound(context,
                        current: settings.defaultSoundUri);
                    if (picked != null) {
                      await ref
                          .read(settingsProvider.notifier)
                          .setDefaultSound(picked.uri, picked.name);
                    }
                  },
                  icon: const Icon(Icons.music_note),
                  label: Text(
                    settings.defaultSoundName ?? 'Default alarm sound',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 14),
                Text('Ring for', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final sec in const [30, 60, 120, 300, 600])
                      SoftPill(
                        label: sec < 60 ? '$sec sec' : '${sec ~/ 60} min',
                        selected: settings.defaultRingSeconds == sec,
                        onTap: () => ref
                            .read(settingsProvider.notifier)
                            .setDefaultRingSeconds(sec),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text('Snooze length', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 5, label: Text('5 min')),
                    ButtonSegment(value: 10, label: Text('10 min')),
                    ButtonSegment(value: 15, label: Text('15 min')),
                  ],
                  selected: {settings.snoozeMinutes},
                  onSelectionChanged: (s) => ref
                      .read(settingsProvider.notifier)
                      .setSnoozeMinutes(s.first),
                ),
              ],
            ),
          ),
          _SettingsCard(
            icon: Icons.cloud_upload_outlined,
            color: pastelHues[2],
            title: 'Backup',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Save all tasks and habit history to a file, or restore them '
                  'from one. Useful before reinstalling or changing phones.',
                  style: TextStyle(color: context.pal.muted),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _export,
                        icon: const Icon(Icons.upload_file),
                        label: const Text('Export'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _import,
                        icon: const Icon(Icons.download),
                        label: const Text('Restore'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Automatic weekly copy'),
                  subtitle: const Text(
                      'Kept on this phone (last 4). Export a file to keep one off the phone.'),
                  value: ref.read(storageProvider).autoBackup,
                  onChanged: (v) async {
                    await ref.read(storageProvider).setAutoBackup(v);
                    if (mounted) setState(() {});
                  },
                ),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _pickSnapshot,
                    icon: const Icon(Icons.history),
                    label: const Text('Restore an automatic copy'),
                  ),
                ),
              ],
            ),
          ),
          _SettingsCard(
            icon: Icons.alarm_on_outlined,
            color: pastelHues[0],
            title: 'Alarm reliability',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      restricted == false
                          ? Icons.check_circle
                          : Icons.battery_alert,
                      color: restricted == false
                          ? context.pal.accent
                          : context.pal.muted,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        restricted == null
                            ? 'Checking battery settings…'
                            : restricted
                                ? 'Battery saver may delay or stop alarms'
                                : 'Battery: unrestricted, alarms are reliable',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: DeviceBridge.openBatterySettings,
                    icon: const Icon(Icons.battery_charging_full),
                    label: const Text('Allow unrestricted battery use'),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: DeviceBridge.openFullScreenSettings,
                    icon: const Icon(Icons.fullscreen),
                    label: const Text('Allow full-screen alarms'),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: softButtonStyle(context),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      await ref.read(alarmServiceProvider).scheduleTest();
                      messenger.showSnackBar(const SnackBar(
                        content: Text(
                            'Test alarm rings in 10 seconds. Lock your phone to test the lock screen too.'),
                      ));
                    },
                    icon: const Icon(Icons.notifications_active_outlined),
                    label: const Text('Test alarm (10 s)'),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Full-screen alarms let the alarm page open over the lock '
                  'screen (needed on Android 14 and newer).',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: context.pal.muted),
                ),
              ],
            ),
          ),
          _SettingsCard(
            icon: Icons.delete_sweep_outlined,
            color: pastelHues[3],
            title: 'Start from scratch',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Delete all tasks and history and begin again. You can back up first.',
                  style: TextStyle(color: context.pal.muted),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.missed),
                    onPressed: _startFresh,
                    icon: const Icon(Icons.delete_forever_outlined),
                    label: const Text('Clear all data'),
                  ),
                ),
              ],
            ),
          ),
          _SettingsCard(
            icon: Icons.waving_hand_outlined,
            color: pastelHues[5],
            title: 'Welcome tour',
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const WelcomeScreen()),
                ),
                icon: const Icon(Icons.play_circle_outline),
                label: const Text('Show the welcome tour again'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A settings group: round coloured icon, a bold title, then the content.
class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final Color color;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Panel(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withAlpha(70),
                  ),
                  child: Icon(icon, size: 20, color: color),
                ),
                const SizedBox(width: 12),
                Text(title,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}
