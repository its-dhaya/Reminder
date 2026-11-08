import 'package:flutter/material.dart';

class AppColors {
  static const bg = Color(0xFF0B1220);
  static const surface = Color(0xFF141C2E);
  static const blue = Color(0xFF3B82F6);
  static const blueSoft = Color(0x333B82F6);
  static const missed = Color(0xFFEF4444);
  static const missedSoft = Color(0x33EF4444);
  static const muted = Color(0xFF94A3B8);
}

/// Dark background with blue accents.
ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.blue,
    brightness: Brightness.dark,
  ).copyWith(primary: AppColors.blue, surface: AppColors.surface);

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
  );
}
