import 'package:flutter/material.dart';

/// Colours that stay the same in every theme.
class AppColors {
  static const missed = Color(0xFFE88A8A);
  static const missedSoft = Color(0x33E88A8A);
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
  AppPalette copyWith({Color? bg, Color? surface, Color? accent, Color? muted}) =>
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

/// The two looks. "System default" in Settings picks one of them to match the phone.
const darkPalette = AppPalette(
  id: 'dark',
  name: 'Dark',
  brightness: Brightness.dark,
  bg: Color(0xFF050505),
  surface: Color(0xFF161616),
  accent: Color(0xFFFFFFFF),
  muted: Color(0xFF8A8A8A),
);

const lightPalette = AppPalette(
  id: 'light',
  name: 'Light',
  brightness: Brightness.light,
  bg: Color(0xFFF0F0F0),
  surface: Color(0xFFFFFFFF),
  accent: Color(0xFF0A0A0A),
  muted: Color(0xFF8C8C8C),
);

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

ThemeData buildTheme(AppPalette p) {
  // "Ink": near-black in the light theme, near-white in the dark one. Used for
  // text and for the big pill buttons.
  final dark = p.brightness == Brightness.dark;
  final ink = dark ? const Color(0xFFFFFFFF) : const Color(0xFF0A0A0A);
  final onInk = dark ? const Color(0xFF050505) : Colors.white;
  final scheme = ColorScheme.fromSeed(
    seedColor: p.accent,
    brightness: p.brightness,
  ).copyWith(
    primary: p.accent,
    onPrimary: p.accent.computeLuminance() > 0.5 ? Colors.black : Colors.white,
    surface: p.surface,
    onSurface: ink,
    secondaryContainer: dark ? const Color(0xFF2A2A2A) : const Color(0xFFE6E6E6),
    onSecondaryContainer: ink,
    surfaceTint: Colors.transparent,
  );

  final base = ThemeData(
    useMaterial3: true,
    // Plus Jakarta Sans when its files are added (see pubspec); otherwise the system font.
    fontFamily: 'PlusJakartaSans',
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
        fontSize: 26,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
    ),
    // Big black (or white, in dark) pill buttons.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: ink,
        foregroundColor: onInk,
        minimumSize: const Size(64, 50),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 46),
        shape: const StadiumBorder(),
        side: BorderSide(color: p.muted.withAlpha(90)),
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

  // Bolder, slightly tighter headings for a cleaner look.
  final t = base.textTheme;
  TextStyle? bold(TextStyle? x, double spacing) =>
      x?.copyWith(fontWeight: FontWeight.w800, letterSpacing: spacing);
  return base.copyWith(
    textTheme: t.copyWith(
      displayMedium: bold(t.displayMedium, -1),
      displaySmall: bold(t.displaySmall, -0.8),
      headlineMedium: bold(t.headlineMedium, -0.6),
      headlineSmall: bold(t.headlineSmall, -0.4),
      titleLarge: bold(t.titleLarge, -0.3),
    ),
  );
}

/// context.pal.accent, context.pal.muted, ... follow the selected theme.
extension PaletteContext on BuildContext {
  AppPalette get pal => Theme.of(this).extension<AppPalette>() ?? darkPalette;
}
