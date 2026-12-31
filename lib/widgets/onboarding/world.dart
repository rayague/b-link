import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

/// Les images 3D de la présentation (web/tools/onboarding.mjs), décodées à
/// la taille utile et libérées en quittant l'écran.
class WorldImages extends ChangeNotifier {
  final Map<String, ui.Image> _images = {};
  bool _disposed = false;

  ui.Image? operator [](String name) => _images[name];

  Future<void> load(Iterable<String> names, {required double sharpness}) async {
    for (final name in names) {
      try {
        final data = await rootBundle.load('assets/onboarding/$name.webp');
        final buffer =
            await ui.ImmutableBuffer.fromUint8List(data.buffer.asUint8List());
        // Écran peu dense : la moitié des pixels, le quart de la mémoire.
        final codec = await ui.instantiateImageCodecWithSize(buffer,
            getTargetSize: (w, h) => sharpness >= 2
                ? ui.TargetImageSize(width: w, height: h)
                : ui.TargetImageSize(width: w ~/ 2, height: h ~/ 2));
        final image = (await codec.getNextFrame()).image;
        codec.dispose();
        if (_disposed) {
          image.dispose();
          return;
        }
        _images[name] = image;
        notifyListeners();
      } catch (e) {
        debugPrint('⚠️ Image $name indisponible: $e');
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final i in _images.values) {
      i.dispose();
    }
    super.dispose();
  }
}

/// Le décor : un lac sous les étoiles, dont l'heure et les couleurs changent
/// d'une page à l'autre, et des lanternes qui montent.
class WorldPainter extends CustomPainter {
  WorldPainter({
    required this.images,
    required this.skies,
    required this.page,
    required this.time,
    required super.repaint,
  });

  final WorldImages images;
  final List<String> skies;
  final double Function() page;
  final double Function() time;

  static final _lanterns = () {
    final r = math.Random(9);
    return List.generate(
        16,
        (i) => (
              x: r.nextDouble() * 2 - 1,
              y: r.nextDouble(),
              z: 0.25 + 0.75 * math.pow(r.nextDouble(), 1.6),
              kind: i % 3,
              phase: r.nextDouble() * 6.28,
            ))
      ..sort((a, b) => a.z.compareTo(b.z));
  }();

  static final _stars = () {
    final r = math.Random(3);
    return List.generate(
        46,
        (_) => (
              x: r.nextDouble(),
              y: r.nextDouble() * 0.5,
              s: 0.6 + r.nextDouble() * 1.3,
              p: r.nextDouble() * 6.28
            ));
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final p = page(), t = time();
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF070B26), Color(0xFF2A2F68), Color(0xFF0B1030)],
            stops: [0, 0.6, 1],
          ).createShader(Offset.zero & size));

    final at = p.clamp(0.0, skies.length - 1.0), first = at.floor();
    for (var i = first; i <= math.min(first + 1, skies.length - 1); i++) {
      final img = images[skies[i]];
      final d = i - at;
      final a = i == first ? 1.0 : Curves.easeInOut.transform(at - first);
      if (img == null || a <= 0) continue;
      // Couvre l'écran avec de la marge : le décor glisse et respire.
      final zoom = 1.10 + 0.025 * math.sin(t * 0.13 + i) + 0.07 * d.abs();
      final s = math.max(size.width / img.width, size.height / img.height) * zoom;
      final w = img.width * s, h = img.height * s;
      final slack = (w - size.width) / 2;
      final dx = (d * size.width * 0.35).clamp(-slack, slack);
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH((size.width - w) / 2 + dx, (size.height - h) * 0.4, w, h),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Colors.white.withValues(alpha: a),
      );
    }

    for (final s in _stars) {
      final k = 0.5 + 0.5 * math.sin(t * 1.7 + s.p);
      canvas.drawCircle(
          Offset(
              (s.x * 1.3 - p * 0.05) % 1.0 * size.width, s.y * size.height),
          s.s * (0.6 + 0.5 * k),
          Paint()..color = Colors.white.withValues(alpha: 0.15 + 0.65 * k * k));
    }
    _shootingStar(canvas, size, t);

    final sheet = images['lantern'];
    if (sheet == null) return;
    final cell = sheet.height.toDouble();
    for (final l in _lanterns) {
      final y = (l.y - t * 0.016 * (0.5 + l.z)) % 1.0;
      // Plus proche : plus grande, plus vive, et elle suit mieux le doigt.
      final side = size.shortestSide * (0.10 + 0.42 * l.z);
      final x = size.width / 2 +
          l.x * size.width * 0.62 +
          math.sin(t * 0.4 + l.phase) * 10 * l.z;
      final span = size.width * 1.24 + side;
      final px = (x - p * size.width * 0.45 * l.z + span * 8) % span - side / 2 - size.width * 0.12;
      final edge = math.min(1.0, math.min(y, 1 - y) * 7);
      canvas.drawImageRect(
        sheet,
        Rect.fromLTWH(l.kind * cell, 0, cell, cell),
        Rect.fromCenter(
            center: Offset(px, y * size.height * 1.05), width: side, height: side),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..blendMode = BlendMode.screen
          ..color = Colors.white.withValues(
              alpha: edge * (0.72 + 0.28 * l.z) *
                  (0.9 + 0.1 * math.sin(t * 5 + l.phase))),
      );
    }
  }

  void _shootingStar(Canvas canvas, Size size, double t) {
    final n = (t / 6.5).floor(), k = (t / 6.5 - n) / 0.13;
    if (k >= 1) return;
    final r = math.Random(n);
    final from = Offset(size.width * (0.15 + 0.5 * r.nextDouble()),
        size.height * (0.04 + 0.16 * r.nextDouble()));
    final dir = Offset(size.width * 0.5, size.height * 0.12);
    final head = from + dir * k, tail = from + dir * math.max(0, k - 0.35);
    canvas.drawLine(
        tail,
        head,
        Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..shader = ui.Gradient.linear(tail, head, [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.9 * math.sin(k * math.pi)),
          ]));
  }

  @override
  bool shouldRepaint(WorldPainter old) => true;
}

/// Une image d'une planche (mouvement 3D pré-calculé). [frame] peut tomber
/// entre deux images : elles sont fondues, le mouvement reste fluide.
class SheetPainter extends CustomPainter {
  const SheetPainter(this.image, this.frame,
      {this.columns = 5, this.count = 25, this.over});

  final ui.Image? image;
  final double frame;
  final int columns, count;

  /// Peint par-dessus (les flammes du gâteau).
  final void Function(Canvas, Size, double frame)? over;

  @override
  void paint(Canvas canvas, Size size) {
    final img = image;
    if (img == null) return;
    final cell = img.width / columns;
    final f = frame.clamp(0.0, count - 1.0), a = f.floor(), mix = f - a;
    void draw(int i, double alpha) => canvas.drawImageRect(
        img,
        Rect.fromLTWH((i % columns) * cell, (i ~/ columns) * cell, cell, cell),
        Offset.zero & size,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Colors.white.withValues(alpha: alpha));
    draw(a, 1);
    if (mix > 0.01 && a + 1 < count) draw(a + 1, mix);
    over?.call(canvas, size, f);
  }

  @override
  bool shouldRepaint(SheetPainter old) =>
      old.frame != frame || old.image != image || over != null;
}
