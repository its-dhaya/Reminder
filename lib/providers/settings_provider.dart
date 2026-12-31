import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/haptics.dart';
import 'services_provider.dart';
import 'task_provider.dart';

class AppSettings {
  const AppSettings({
    this.accent,
    this.haptics = true,
    this.textScale = 1.0,
    this.snoozeMinutes = 5,
    this.defaultRingSeconds = 120,
    this.defaultSoundUri,
    this.defaultSoundName,
  });

  /// null = the selected theme's own accent colour.
  final Color? accent;
  final bool haptics;
  final double textScale;

  /// Defaults for the alarm screen, the notification Snooze button and new tasks.
  final int snoozeMinutes;
  final int defaultRingSeconds;

  /// null = the phone's default alarm sound.
  final String? defaultSoundUri;
  final String? defaultSoundName;
}

final settingsProvider =
    NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

/// Personal options that sit on top of the selected theme.
class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    final s = ref.read(storageProvider);
    Haptics.enabled = s.haptics;
    final accent = s.accentColor;
    return AppSettings(
      accent: accent == null ? null : Color(accent),
      haptics: s.haptics,
      textScale: s.textScale,
      snoozeMinutes: s.snoozeMinutes,
      defaultRingSeconds: s.defaultRingSeconds,
      defaultSoundUri: s.defaultSoundUri,
      defaultSoundName: s.defaultSoundName,
    );
  }

  AppSettings _with({
    Color? accent,
    bool clearAccent = false,
    bool? haptics,
    double? textScale,
    int? snoozeMinutes,
    int? defaultRingSeconds,
    String? defaultSoundUri,
    String? defaultSoundName,
    bool clearSound = false,
  }) =>
      AppSettings(
        accent: clearAccent ? null : (accent ?? state.accent),
        haptics: haptics ?? state.haptics,
        textScale: textScale ?? state.textScale,
        snoozeMinutes: snoozeMinutes ?? state.snoozeMinutes,
        defaultRingSeconds: defaultRingSeconds ?? state.defaultRingSeconds,
        defaultSoundUri:
            clearSound ? null : (defaultSoundUri ?? state.defaultSoundUri),
        defaultSoundName:
            clearSound ? null : (defaultSoundName ?? state.defaultSoundName),
      );

  Future<void> setAccent(Color? color) async {
    state = _with(accent: color, clearAccent: color == null);
    await ref.read(storageProvider).setAccentColor(color?.value);
  }

  Future<void> setHaptics(bool value) async {
    Haptics.enabled = value;
    state = _with(haptics: value);
    await ref.read(storageProvider).setHaptics(value);
  }

  Future<void> setTextScale(double value) async {
    state = _with(textScale: value);
    await ref.read(storageProvider).setTextScale(value);
  }

  /// Also rebuilds the alarms, so the notification button shows the new length.
  Future<void> setSnoozeMinutes(int value) async {
    state = _with(snoozeMinutes: value);
    await ref.read(storageProvider).setSnoozeMinutes(value);
    final alarms = ref.read(alarmServiceProvider);
    alarms.snoozeMinutes = value;
    await alarms.rebuildAll(ref.read(tasksProvider));
  }

  Future<void> setDefaultRingSeconds(int value) async {
    state = _with(defaultRingSeconds: value);
    await ref.read(storageProvider).setDefaultRingSeconds(value);
  }

  Future<void> setDefaultSound(String? uri, String? name) async {
    state = _with(defaultSoundUri: uri, defaultSoundName: name, clearSound: uri == null);
    await ref.read(storageProvider).setDefaultSound(uri, name);
  }
}
