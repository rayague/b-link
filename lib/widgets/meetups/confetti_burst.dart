import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Pluie de confettis lancée une fois par-dessus l'écran, sans bloquer les
/// gestes. Rien si l'appareil demande moins de mouvement.
void showConfetti(BuildContext context) {
  if (MediaQuery.of(context).disableAnimations) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(
      builder: (_) => IgnorePointer(child: _Burst(onDone: () => entry.remove())));
  overlay.insert(entry);
}

class _Burst extends StatefulWidget {
  final VoidCallback onDone;
  const _Burst({required this.onDone});
  @override
  State<_Burst> createState() => _BurstState();
}

class _BurstState extends State<_Burst> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2800))
    ..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
      child: CustomPaint(size: Size.infinite, painter: _ConfettiPainter(_c)));
}

class _ConfettiPainter extends CustomPainter {
  final Animation<double> t;
  _ConfettiPainter(this.t) : super(repaint: t);

  static const _colors = [
    Color(0xFFFFC94D), Color(0xFFFF7B6B), Color(0xFF7C8CFF), //
    Color(0xFF5FD3A2), Color(0xFFF291C0), Color(0xFFFFFFFF),
  ];
  static final _bits = () {
    final r = math.Random(7);
    return [
      for (var i = 0; i < 130; i++)
        (
          side: i.isEven ? 0.0 : 1.0,
          a: 0.55 + r.nextDouble() * 0.75,
          v: 0.75 + r.nextDouble() * 0.85,
          spin: 4 + r.nextDouble() * 12,
          w: 5 + r.nextDouble() * 6,
          delay: r.nextDouble() * 0.18,
          color: _colors[i % _colors.length],
        ),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    for (final b in _bits) {
      final s = (t.value - b.delay) * 2.8;
      if (s <= 0) continue;
      // Deux canons, en bas à gauche et à droite.
      final drag = (1 - math.exp(-1.7 * s)) / 1.7;
      final dir = b.side == 0 ? 1 : -1;
      final x = b.side * size.width +
          dir * math.cos(b.a) * b.v * size.width * 1.5 * drag +
          math.sin(s * 5 + b.spin) * 9;
      final y = size.height * 0.92 -
          math.sin(b.a) * b.v * size.height * 1.9 * drag +
          size.height * 0.17 * s * s;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(s * b.spin * 0.5);
      canvas.scale(1, math.cos(s * b.spin));
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset.zero, width: b.w, height: b.w * 1.6),
              const Radius.circular(1.5)),
          Paint()
            ..color = b.color
                .withValues(alpha: ((1 - t.value) * 4).clamp(0.0, 1.0)));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => false;
}
