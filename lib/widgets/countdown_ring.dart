import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'ui/reveal.dart';

/// Anneau du compte à rebours : il se remplit à l'approche du jour, et une
/// petite flamme avance à son bout. [child] (l'avatar) est au centre.
class CountdownRing extends StatefulWidget {
  final int days;
  final Widget child;
  final double size;
  const CountdownRing(
      {super.key, required this.days, required this.child, this.size = 132});

  /// Part de l'anneau remplie. Le dernier mois compte autant que les onze
  /// autres : c'est là que l'attente se sent.
  static double fill(int days) {
    if (days <= 0) return 1;
    if (days <= 30) return 1 - days / 60;
    return (0.5 * (1 - (days - 30) / 335)).clamp(0.03, 0.5);
  }

  @override
  State<CountdownRing> createState() => _CountdownRingState();
}

class _CountdownRingState extends State<CountdownRing>
    with TickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1500));
  late final AnimationController _breath = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2600));
  late final CurvedAnimation _curve =
      CurvedAnimation(parent: _enter, curve: Curves.easeInOutCubic);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _enter.value = 1;
      _breath.stop();
    } else {
      if (!_enter.isCompleted) _enter.forward();
      if (!_breath.isAnimating) _breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _enter.dispose();
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(
          painter: _RingPainter(
            progress: _curve,
            breath: _breath,
            fill: CountdownRing.fill(widget.days),
            track: c.outlineVariant.withValues(alpha: 0.6),
            from: c.primary,
            to: c.secondary,
          ),
          child: Center(child: widget.child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final Animation<double> progress, breath;
  final double fill;
  final Color track, from, to;
  _RingPainter(
      {required this.progress,
      required this.breath,
      required this.fill,
      required this.track,
      required this.from,
      required this.to})
      : super(repaint: Listenable.merge([progress, breath]));

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 7.0, start = -math.pi / 2;
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 12;
    final rect = Rect.fromCircle(center: center, radius: r);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, r, line..color = track);

    // Le bout arrondi déborde avant le départ : le dégradé commence avec lui.
    final cap = stroke / 2 / r + 0.02;
    final sweep = math.pi * 2 * fill * progress.value;
    if (sweep <= 0) return;
    canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        line
          ..shader = SweepGradient(
            colors: [from, to],
            stops: [0, (fill + cap / (math.pi * 2)).clamp(0.05, 1.0)],
            transform: GradientRotation(start - cap),
          ).createShader(rect));

    // La flamme, au bout de l'arc.
    final a = start + sweep;
    final tip = center + Offset(math.cos(a), math.sin(a)) * r;
    final glow = 0.75 + 0.25 * breath.value;
    canvas.drawCircle(
        tip,
        18 * glow,
        Paint()
          ..shader = RadialGradient(colors: [
            Brand.goldSoft.withValues(alpha: 0.75 * glow),
            Brand.goldSoft.withValues(alpha: 0),
          ]).createShader(Rect.fromCircle(center: tip, radius: 18 * glow)));
    canvas.drawCircle(tip, 6.5, Paint()..color = to);
    canvas.drawCircle(tip, 3, Paint()..color = const Color(0xFFFFF8E2));
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fill != fill || old.from != from || old.to != to || old.track != track;
}

/// Le grand nombre de jours, qui défile, et son libellé.
class DaysLeft extends StatelessWidget {
  final int days;
  final String label;
  const DaysLeft({super.key, required this.days, required this.label});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return Semantics(
      label: '$days $label',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            CountUp(days, style: t.displaySmall?.copyWith(color: c.primary)),
            const SizedBox(width: Space.s),
            Text(label,
                style: t.bodyLarge?.copyWith(color: c.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
