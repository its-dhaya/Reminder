import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'date_utils.dart';
import 'theme.dart';

/// Rounded card used across the app. Shrinks slightly while pressed.
class Panel extends StatefulWidget {
  const Panel({
    super.key,
    required this.child,
    this.onTap,
    this.color,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final VoidCallback? onTap;

  /// null = the theme's card colour.
  final Color? color;
  final EdgeInsets padding;

  @override
  State<Panel> createState() => _PanelState();
}

class _PanelState extends State<Panel> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final card = Material(
      color: widget.color ?? context.pal.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(
            color: context.pal.muted.withAlpha(
                context.pal.brightness == Brightness.dark ? 34 : 14)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        onHighlightChanged:
            widget.onTap == null ? null : (v) => setState(() => _down = v),
        child: Padding(padding: widget.padding, child: widget.child),
      ),
    );
    if (widget.onTap == null) return card;
    return AnimatedScale(
      scale: _down ? 0.98 : 1,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: card,
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: context.pal.muted,
              letterSpacing: 1.2,
            ),
      ),
    );
  }
}


/// Fades and slides its child up the first time it appears.
/// Give list items their position as [index] for a gentle stagger.
class FadeSlideIn extends StatelessWidget {
  const FadeSlideIn({super.key, required this.child, this.index = 0});

  final Widget child;
  final int index;

  @override
  Widget build(BuildContext context) {
    final extra = (index > 8 ? 8 : index) * 60;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 350 + extra),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * 18), child: child),
      ),
      child: child,
    );
  }
}

/// [child] with soft rings that pulse outwards behind it (used on the alarm page).
class PulseRing extends StatefulWidget {
  const PulseRing({super.key, required this.child, this.size = 120});

  final Widget child;
  final double size;

  @override
  State<PulseRing> createState() => _PulseRingState();
}

class _PulseRingState extends State<PulseRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = context.pal.accent;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          Widget ring(double phase) {
            final t = (_c.value + phase) % 1.0;
            return Opacity(
              opacity: (1 - t) * 0.5,
              child: Container(
                width: widget.size * (0.55 + 0.45 * t),
                height: widget.size * (0.55 + 0.45 * t),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: accent, width: 2),
                ),
              ),
            );
          }

          return Stack(
            alignment: Alignment.center,
            children: [ring(0), ring(0.5), child!],
          );
        },
        child: widget.child,
      ),
    );
  }
}


/// Plays a short confetti burst over [child] when [play] switches from false to true.
/// (Nothing happens if it is already true when the widget first appears.)
class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({super.key, required this.play, required this.child});

  final bool play;
  final Widget child;

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  final _rng = math.Random();
  late List<_Particle> _particles = const [];

  @override
  void didUpdateWidget(ConfettiBurst old) {
    super.didUpdateWidget(old);
    if (widget.play && !old.play) {
      _particles = List.generate(40, (_) => _Particle(_rng));
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final colors = [
      ink,
      ink.withAlpha(170),
      context.pal.muted,
      ink.withAlpha(100),
    ];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) => _c.isAnimating
                  ? CustomPaint(
                      painter: _ConfettiPainter(_particles, _c.value, colors),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ),
      ],
    );
  }
}

class _Particle {
  _Particle(math.Random r)
      : angle = r.nextDouble() * math.pi * 2,
        speed = 120 + r.nextDouble() * 220,
        size = 4 + r.nextDouble() * 5,
        color = r.nextInt(5),
        spin = r.nextDouble() * 8;

  final double angle;
  final double speed;
  final double size;
  final int color;
  final double spin;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.particles, this.t, this.colors);

  final List<_Particle> particles;
  final double t;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width / 2, size.height / 2);
    for (final p in particles) {
      final dx = math.cos(p.angle) * p.speed * t;
      final dy = math.sin(p.angle) * p.speed * t + 260 * t * t; // gravity
      final paint = Paint()
        ..color = colors[p.color].withAlpha(((1 - t) * 255).round().clamp(0, 255));
      canvas.save();
      canvas.translate(origin.dx + dx, origin.dy + dy);
      canvas.rotate(p.spin * t);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.6),
            const Radius.circular(1.5)),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

// ---------------------------------------------------------------------------
// Soft "rich" look: pastel hues, gradient hero cards, rings and pills.
// ---------------------------------------------------------------------------

/// Pastel hues. Each task gets one (by its id) so cards are easy to tell apart.
const pastelHues = [
  Color(0xFF8C8C8C),
  Color(0xFF8C8C8C),
  Color(0xFF8C8C8C),
  Color(0xFF8C8C8C),
  Color(0xFF8C8C8C),
  Color(0xFF8C8C8C),
];

Color hueFor(int seed) => pastelHues[seed.abs() % pastelHues.length];

/// Cards are plain black-and-white now: [base] is ignored and the surface colour
/// is returned (kept so older call sites keep working).
Color softTint(BuildContext context, Color base, [double strength = 1]) =>
    context.pal.surface;

/// Big rounded white (dark: graphite) card for the main block of a page.
class HeroCard extends StatelessWidget {
  const HeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final dark = context.pal.brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: context.pal.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: context.pal.muted.withAlpha(dark ? 34 : 14)),
      ),
      child: child,
    );
  }
}

/// A circular progress ring with [child] in the middle. Glides to new values.
class RingProgress extends StatelessWidget {
  const RingProgress({
    super.key,
    required this.value,
    this.size = 96,
    this.stroke = 10,
    this.color,
    this.track,
    this.child,
    this.duration = const Duration(milliseconds: 900),
    this.curve = Curves.easeOutCubic,
  });

  /// 0..1
  final double value;
  final double size;
  final double stroke;
  final Color? color;
  final Color? track;
  final Widget? child;
  final Duration duration;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.pal.accent;
    final trackColor = track ?? context.pal.muted.withAlpha(46);
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: value.clamp(0.0, 1.0)),
        duration: duration,
        curve: curve,
        builder: (context, v, child) => CustomPaint(
          painter: _RingPainter(v, c, trackColor, stroke),
          child: Center(child: child),
        ),
        child: child,
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color, this.track, this.stroke);

  final double value;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, base..color = track);
    if (value > 0) {
      canvas.drawArc(
          rect, -math.pi / 2, math.pi * 2 * value, false, base..color = color);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}

/// Small rounded choice button (time presets, quick chips).
class SoftPill extends StatelessWidget {
  const SoftPill({
    super.key,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? scheme.onSurface : context.pal.surface.withAlpha(190),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 13,
            color: selected ? scheme.surface : scheme.onSurface,
          ),
        ),
      ),
    );
  }
}

/// Quiet button (instead of FilledButton.tonal, which the black pill theme would
/// turn black): soft accent background, normal text colour.
ButtonStyle softButtonStyle(BuildContext context) => FilledButton.styleFrom(
      backgroundColor: context.pal.accentSoft,
      foregroundColor: Theme.of(context).colorScheme.onSurface,
    );

/// Big time display with one-tap presets, above the repeat options.
class TimeHero extends StatelessWidget {
  const TimeHero({
    required this.time,
    required this.onPick,
    required this.onSet,
    required this.onIn,
  });

  final TimeOfDay time;
  final VoidCallback onPick;
  final ValueChanged<TimeOfDay> onSet;
  final ValueChanged<int> onIn;

  static const _presets = [
    TimeOfDay(hour: 6, minute: 30),
    TimeOfDay(hour: 7, minute: 0),
    TimeOfDay(hour: 8, minute: 0),
    TimeOfDay(hour: 12, minute: 0),
    TimeOfDay(hour: 18, minute: 0),
    TimeOfDay(hour: 21, minute: 0),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h12 = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final mm = time.minute.toString().padLeft(2, '0');
    final suffix = time.hour < 12 ? 'AM' : 'PM';
    return HeroCard(
      child: Column(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onPick,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('$h12:$mm',
                      style: theme.textTheme.displayMedium
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(suffix,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
          ),
          Text('Tap the time to change it',
              style: TextStyle(color: context.pal.muted, fontSize: 12)),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in _presets)
                SoftPill(
                  label: formatClock(p.hour, p.minute),
                  selected: p.hour == time.hour && p.minute == time.minute,
                  onTap: () => onSet(p),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in const [5, 15, 30, 60])
                SoftPill(
                  label: m < 60 ? 'In $m min' : 'In 1 hr',
                  onTap: () => onIn(m),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Round weekday button (M T W T F S S).
class DayDot extends StatelessWidget {
  const DayDot({required this.letter, required this.on, required this.onTap});

  final String letter;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = context.pal.accent;
    final onAccent = accent.computeLuminance() > 0.5 ? Colors.black : Colors.white;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: on ? accent : context.pal.muted.withAlpha(30),
        ),
        child: on
            ? Icon(Icons.check, size: 18, color: onAccent)
            : Text(letter,
                style: TextStyle(
                    fontWeight: FontWeight.w600, color: context.pal.muted)),
      ),
    );
  }
}

/// Soft illustration for empty pages: overlapping pastel blobs around an icon.
class EmptyArt extends StatelessWidget {
  const EmptyArt({super.key, required this.icon, this.size = 150});

  final IconData icon;
  final double size;

  Widget _blob(double d, Color c) => Container(
        width: d,
        height: d,
        decoration: BoxDecoration(shape: BoxShape.circle, color: c.withAlpha(120)),
      );

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(left: 0, top: size * 0.12, child: _blob(size * 0.62, pastelHues[0])),
          Positioned(right: 0, bottom: size * 0.04, child: _blob(size * 0.5, pastelHues[1])),
          Positioned(right: size * 0.1, top: 0, child: _blob(size * 0.28, pastelHues[2])),
          Container(
            width: size * 0.46,
            height: size * 0.46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.pal.surface,
            ),
            child: Icon(icon, size: size * 0.22, color: context.pal.accent),
          ),
        ],
      ),
    );
  }
}


/// "Deleted. Undo" bar shown above the floating navigation bar.
void showUndoDelete(
  ScaffoldMessengerState messenger,
  String name,
  Future<void> Function() undo,
) {
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      content: Text('"$name" deleted'),
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 100),
      duration: const Duration(seconds: 6),
      action: SnackBarAction(label: 'Undo', onPressed: () => undo()),
    ));
}
