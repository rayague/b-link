import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'mood_palette.dart';

/// Le cadeau de la page « surprise », qui flotte et frémit doucement.
class GiftBox extends StatefulWidget {
  final MoodPalette palette;
  final double size;
  const GiftBox({super.key, required this.palette, this.size = 120});

  @override
  State<GiftBox> createState() => _GiftBoxState();
}

class _GiftBoxState extends State<GiftBox> with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 3400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _loop.stop();
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  /// Immobile, puis quatre petites secousses : quelque chose est dedans.
  static double _wiggle(double t) =>
      t < 0.62 || t > 0.9 ? 0 : math.sin((t - 0.62) / 0.28 * math.pi * 4) * 0.07;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _loop,
        builder: (context, child) => Transform.translate(
          offset: Offset(
              0, -widget.size * 0.04 * math.sin(_loop.value * math.pi * 2)),
          child: Transform.rotate(
            angle: _wiggle(_loop.value),
            alignment: const Alignment(0, 0.8),
            child: child,
          ),
        ),
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.square(widget.size),
            painter: _GiftPainter(widget.palette),
          ),
        ),
      );
}

class _GiftPainter extends CustomPainter {
  final MoodPalette palette;
  const _GiftPainter(this.palette);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 200);
    const gold = [Color(0xFFFBEEC2), Color(0xFFD9A94A)];
    Paint goldIn(double top, double bottom) => Paint()
      ..shader = ui.Gradient.linear(Offset(0, top), Offset(0, bottom), gold);
    canvas.drawCircle(
        const Offset(100, 116),
        110,
        Paint()
          ..shader = ui.Gradient.radial(const Offset(100, 116), 110, [
            palette.accent.withValues(alpha: 0.28),
            palette.accent.withValues(alpha: 0),
          ]));
    canvas.drawOval(const Rect.fromLTWH(30, 174, 140, 16),
        Paint()..color = const Color(0x55000000));
    RRect box(double l, double t, double w, double h, double r) =>
        RRect.fromLTRBR(l, t, l + w, t + h, Radius.circular(r));
    final body = Paint()
      ..shader = ui.Gradient.linear(const Offset(38, 70), const Offset(162, 178),
          [palette.boxLight, palette.boxDark]);
    canvas.drawRRect(box(38, 92, 124, 86, 10), body);
    canvas.drawRect(const Rect.fromLTWH(90, 92, 20, 86), goldIn(92, 178));
    canvas.drawRRect(box(30, 70, 140, 28, 8), body);
    canvas.drawRRect(
        box(30, 70, 140, 28, 8), Paint()..color = const Color(0x1AFFFFFF));
    canvas.drawRect(const Rect.fromLTWH(90, 70, 20, 28), goldIn(70, 98));
    for (final side in const [-1.0, 1.0]) {
      double x(double d) => 100 + side * d;
      canvas.drawPath(
          Path()
            ..moveTo(100, 70)
            ..cubicTo(x(16), 38, x(48), 40, x(42), 58)
            ..cubicTo(x(38), 70, x(16), 71, 100, 70)
            ..close(),
          goldIn(38, 72));
    }
    canvas.drawCircle(const Offset(100, 68), 8, Paint()..color = gold.first);
  }

  @override
  bool shouldRepaint(_GiftPainter old) => old.palette != palette;
}
