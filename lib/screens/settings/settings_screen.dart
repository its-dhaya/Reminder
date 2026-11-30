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
      ref.invalidate(timerProvider);
      await alarms.rebuildAll(ref.read(tasksProvider));
      _toast('Restored $count tasks');
    } catch (_) {
      _toast('That file is not a valid Reminder backup');
    }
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
          const SectionLabel('Theme'),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              for (final p in palettes)
                _ThemeChoice(
                  palette: p,
                  selected: p.id == currentId,
                  onTap: () => ref.read(themeProvider.notifier).select(p.id),
                ),
            ],
          ),
          const SectionLabel('Accent colour'),
          Panel(
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _AccentDot(
                  color: null,
                  selected: settings.accent == null,
                  onTap: () => ref.read(settingsProvider.notifier).setAccent(null),
                ),
                for (final c in _accentChoices)
                  _AccentDot(
                    color: c,
                    selected: settings.accent?.value == c.value,
                    onTap: () => ref.read(settingsProvider.notifier).setAccent(c),
                  ),
              ],
            ),
          ),
          const SectionLabel('Display'),
          Panel(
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
          const SectionLabel('Backup'),
          Panel(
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
              ],
            ),
          ),
          const SectionLabel('Alarm reliability'),
          Panel(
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
                Text(
                  'Full-screen alarms let the alarm page open over the lock '
                  'screen (needed on Android 14 and newer).',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: context.pal.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const _accentChoices = <Color>[
  Color(0xFF3B82F6),
  Color(0xFF22D3EE),
  Color(0xFF2DD4BF),
  Color(0xFF22C55E),
  Color(0xFFEAB308),
  Color(0xFFF97316),
  Color(0xFFEC4899),
  Color(0xFFA855F7),
  Color(0xFF6366F1),
  Color(0xFFF43F5E),
];

/// A colour dot. [color] null = "use the theme's own accent".
class _AccentDot extends StatelessWidget {
  const _AccentDot({required this.color, required this.selected, required this.onTap});

  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = context.pal.muted;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? context.pal.accent : muted.withAlpha(90),
            width: selected ? 3 : 1,
          ),
        ),
        child: color == null
            ? Icon(Icons.auto_awesome, size: 18, color: muted)
            : (selected
                ? Icon(Icons.check,
                    size: 20,
                    color: color!.computeLuminance() > 0.5
                        ? Colors.black
                        : Colors.white)
                : null),
      ),
    );
  }
}

class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final AppPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: SizedBox(
        width: 68,
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: palette.bg,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected
                      ? palette.accent
                      : context.pal.muted.withAlpha(90),
                  width: selected ? 3 : 1,
                ),
              ),
              child: Center(
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: palette.accent,
                    shape: BoxShape.circle,
                  ),
                  child: selected
                      ? const Icon(Icons.check, size: 16, color: Colors.white)
                      : null,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              palette.name,
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ],
        ),
      ),
    );
  }
}
