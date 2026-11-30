import 'dart:math' as math;

import 'package:flutter/material.dart';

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
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: context.pal.muted.withAlpha(36)),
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
    final colors = [
      context.pal.accent,
      const Color(0xFFF59E0B),
      const Color(0xFF22C55E),
      const Color(0xFFEC4899),
      const Color(0xFF38BDF8),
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
