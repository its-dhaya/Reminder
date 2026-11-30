import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/haptics.dart';
import 'services_provider.dart';

class AppSettings {
  const AppSettings({this.accent, this.haptics = true, this.textScale = 1.0});

  /// null = the selected theme's own accent colour.
  final Color? accent;
  final bool haptics;
  final double textScale;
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
    );
  }

  AppSettings _with({Color? accent, bool clearAccent = false, bool? haptics, double? textScale}) =>
      AppSettings(
        accent: clearAccent ? null : (accent ?? state.accent),
        haptics: haptics ?? state.haptics,
        textScale: textScale ?? state.textScale,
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
}
