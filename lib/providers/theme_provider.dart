import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import 'services_provider.dart';

final themeProvider =
    NotifierProvider<ThemeNotifier, String>(ThemeNotifier.new);

/// Holds the id of the selected theme (see [palettes]) and remembers it.
class ThemeNotifier extends Notifier<String> {
  @override
  String build() => paletteById(ref.read(storageProvider).themeId).id;

  Future<void> select(String id) async {
    state = id;
    await ref.read(storageProvider).setThemeId(id);
  }
}
