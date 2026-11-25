import 'package:flutter/material.dart';

/// Colours that stay the same in every theme.
class AppColors {
  static const missed = Color(0xFFEF4444);
  static const missedSoft = Color(0x33EF4444);
}

/// One selectable theme: background, card colour, accent and secondary text.
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.id,
    required this.name,
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.accent,
    required this.muted,
  });

  final String id;
  final String name;
  final Brightness brightness;
  final Color bg;
  final Color surface;
  final Color accent;
  final Color muted;

  Color get accentSoft => accent.withAlpha(51);

  @override
  AppPalette copyWith(
          {Color? bg, Color? surface, Color? accent, Color? muted}) =>
      AppPalette(
        id: id,
        name: name,
        brightness: brightness,
        bg: bg ?? this.bg,
        surface: surface ?? this.surface,
        accent: accent ?? this.accent,
        muted: muted ?? this.muted,
      );

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) =>
      other is AppPalette && t >= 0.5 ? other : this;
}

const palettes = <AppPalette>[
  AppPalette(
    id: 'ocean',
    name: 'Ocean',
    brightness: Brightness.dark,
    bg: Color(0xFF0B1220),
    surface: Color(0xFF141C2E),
    accent: Color(0xFF3B82F6),
    muted: Color(0xFF94A3B8),
  ),
  AppPalette(
    id: 'violet',
    name: 'Violet',
    brightness: Brightness.dark,
    bg: Color(0xFF120E1F),
    surface: Color(0xFF1C1630),
    accent: Color(0xFF8B5CF6),
    muted: Color(0xFFA39BB8),
  ),
  AppPalette(
    id: 'forest',
    name: 'Forest',
    brightness: Brightness.dark,
    bg: Color(0xFF0A1410),
    surface: Color(0xFF12211A),
    accent: Color(0xFF22C55E),
    muted: Color(0xFF94A8A0),
  ),
  AppPalette(
    id: 'sunset',
    name: 'Sunset',
    brightness: Brightness.dark,
    bg: Color(0xFF16100B),
    surface: Color(0xFF21170F),
    accent: Color(0xFFF97316),
    muted: Color(0xFFB3A394),
  ),
  AppPalette(
    id: 'rose',
    name: 'Rose',
    brightness: Brightness.dark,
    bg: Color(0xFF180D12),
    surface: Color(0xFF24141B),
    accent: Color(0xFFEC4899),
    muted: Color(0xFFB89AA8),
  ),
  AppPalette(
    id: 'light',
    name: 'Light',
    brightness: Brightness.light,
    bg: Color(0xFFF3F6FB),
    surface: Color(0xFFFFFFFF),
    accent: Color(0xFF2563EB),
    muted: Color(0xFF64748B),
  ),
];

AppPalette paletteById(String? id) =>
    palettes.firstWhere((p) => p.id == id, orElse: () => palettes.first);

ThemeData buildTheme(AppPalette p) {
  final scheme = ColorScheme.fromSeed(
    seedColor: p.accent,
    brightness: p.brightness,
  ).copyWith(
    primary: p.accent,
    onPrimary: p.accent.computeLuminance() > 0.5 ? Colors.black : Colors.white,
    surface: p.surface,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    extensions: [p],
  );
}

/// context.pal.accent, context.pal.muted, ... follow the selected theme.
extension PaletteContext on BuildContext {
  AppPalette get pal =>
      Theme.of(this).extension<AppPalette>() ?? palettes.first;
}
