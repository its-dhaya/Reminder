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

  /// Blends two themes so switching theme fades instead of snapping.
  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      id: t < 0.5 ? id : other.id,
      name: t < 0.5 ? name : other.name,
      brightness: t < 0.5 ? brightness : other.brightness,
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
    );
  }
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
    id: 'amoled',
    name: 'AMOLED',
    brightness: Brightness.dark,
    bg: Color(0xFF000000),
    surface: Color(0xFF0F1012),
    accent: Color(0xFF22D3EE),
    muted: Color(0xFF8A9099),
  ),
  AppPalette(
    id: 'midnight',
    name: 'Midnight',
    brightness: Brightness.dark,
    bg: Color(0xFF0C0A1D),
    surface: Color(0xFF16132E),
    accent: Color(0xFF6366F1),
    muted: Color(0xFF9A9AC4),
  ),
  AppPalette(
    id: 'teal',
    name: 'Teal',
    brightness: Brightness.dark,
    bg: Color(0xFF061719),
    surface: Color(0xFF0E2528),
    accent: Color(0xFF2DD4BF),
    muted: Color(0xFF8FB3B0),
  ),
  AppPalette(
    id: 'gold',
    name: 'Gold',
    brightness: Brightness.dark,
    bg: Color(0xFF13110A),
    surface: Color(0xFF1F1C10),
    accent: Color(0xFFEAB308),
    muted: Color(0xFFB5AE94),
  ),
  AppPalette(
    id: 'coffee',
    name: 'Coffee',
    brightness: Brightness.dark,
    bg: Color(0xFF14100D),
    surface: Color(0xFF211A15),
    accent: Color(0xFFC69C6D),
    muted: Color(0xFFB2A597),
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
  AppPalette(
    id: 'lavender',
    name: 'Lavender',
    brightness: Brightness.light,
    bg: Color(0xFFF5F1FB),
    surface: Color(0xFFFFFFFF),
    accent: Color(0xFF7C3AED),
    muted: Color(0xFF6B6480),
  ),
  AppPalette(
    id: 'sage',
    name: 'Sage',
    brightness: Brightness.light,
    bg: Color(0xFFEEF6F3),
    surface: Color(0xFFFFFFFF),
    accent: Color(0xFF0D9488),
    muted: Color(0xFF5B7A74),
  ),
];

/// Soft fade + small upward slide when a page opens.
class _SoftTransitions extends PageTransitionsBuilder {
  const _SoftTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: curved.drive(
            Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero)),
        child: child,
      ),
    );
  }
}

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
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: _SoftTransitions()},
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: scheme.onSurface,
        fontSize: 22,
        fontWeight: FontWeight.w700,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    extensions: [p],
  );
}

/// context.pal.accent, context.pal.muted, ... follow the selected theme.
extension PaletteContext on BuildContext {
  AppPalette get pal =>
      Theme.of(this).extension<AppPalette>() ?? palettes.first;
}
