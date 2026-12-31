import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'services_provider.dart';

final themeProvider = NotifierProvider<ThemeNotifier, String>(ThemeNotifier.new);

/// The chosen look: 'system' (follow the phone), 'light' or 'dark'. Remembered.
class ThemeNotifier extends Notifier<String> {
  @override
  String build() {
    final id = ref.read(storageProvider).themeId;
    if (id == null) return 'system';
    if (id == 'system' || id == 'dark' || id == 'light') return id;
    // Older colour themes map to the nearest of the three.
    return const {'lavender', 'sage'}.contains(id) ? 'light' : 'dark';
  }

  Future<void> select(String id) async {
    state = id;
    await ref.read(storageProvider).setThemeId(id);
  }
}

ThemeMode themeModeOf(String id) => switch (id) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
