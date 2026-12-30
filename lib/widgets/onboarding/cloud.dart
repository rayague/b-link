import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode, lerpDouble;

import 'package:flutter/material.dart';

import 'globe_points.dart';

/// Les formes que prend le nuage de lumière, dans l'ordre des pages.
enum CloudShape { ring, globe, fountain, orbits, heart }

/// Un nuage de plus de mille points de lumière en 3D, qui se métamorphose
/// quand on change de page : anneau, globe, fontaine, orbites, cœur.
///
/// Calculé une fois par image ([update]), puis peint en deux temps : ce qui
/// est derrière la scène, et ce qui passe devant.
class LightCloud {
  LightCloud(this.shapes) {
    final rnd = math.Random(4);
    for (var i = 0; i < count; i++) {
      _seed[i] = rnd.nextDouble();
      _seed2[i] = rnd.nextDouble();
    }
    for (final s in shapes) {
      _base.add(_build(s));
    }
  }

  final List<CloudShape> shapes;
  static final int count = globePoints.length ~/ 2;

  final _seed = Float32List(count), _seed2 = Float32List(count);
  final List<Float32List> _base = [];

  /// Position projetée (rayon 1 = [CloudPainter.radius]) et profondeur.
  final x = Float32List(count), y = Float32List(count), z = Float32List(count);

  /// Passe devant l'objet de la scène ? Seulement autour du gâteau et du
  /// globe : ailleurs, il y a des mots à lire.
  final front = List<bool>.filled(count, false);
  bool _wraps(int shape) =>
      shapes[shape] == CloudShape.ring || shapes[shape] == CloudShape.globe;

  /// Rotation du globe, partagée avec les visages posés dessus.
  static double globeYaw(double time) => 0.35 - time * 0.22;
  static const double globeTilt = 0.34;

  /// Un point du globe (degrés) vu à l'instant [time], rayon [r].
  static (double, double, double) onGlobe(
      double lat, double lon, double time, [double r = 1]) {
    final la = lat * math.pi / 180, lo = lon * math.pi / 180 - globeYaw(time);
    final cx = math.cos(la) * math.sin(lo) * r, cy = -math.sin(la) * r;
    final cz = math.cos(la) * math.cos(lo) * r;
    final c = math.cos(globeTilt), s = math.sin(globeTilt);
    return (cx, cy * c + cz * s, cz * c - cy * s);
  }

  Float32List _build(CloudShape s) {
    final p = Float32List(count * 3);
    final rnd = math.Random(s.index + 20);
    for (var i = 0; i < count; i++) {
      double a = 0, b = 0, c = 0;
      final u = _seed[i], v = _seed2[i];
      switch (s) {
        case CloudShape.globe:
          a = globePoints[i * 2].toDouble();
          b = globePoints[i * 2 + 1].toDouble();
        case CloudShape.ring:
          // Trois anneaux de poussière autour du gâteau.
          final r = 1.12 + 0.16 * (i % 3) + (v - 0.5) * 0.13;
          a = u * math.pi * 2;
          b = r;
          c = (rnd.nextDouble() - 0.5) * 0.10;
        case CloudShape.fountain:
          a = u * math.pi * 2;
          b = v;
          c = rnd.nextDouble();
        case CloudShape.orbits:
          a = u * math.pi * 2;
          b = (i % 3).toDouble();
          c = (v - 0.5) * 0.09;
        case CloudShape.heart:
          // Cœur en volume : la courbe classique, gonflée en profondeur.
          final t = u * math.pi * 2, k = math.pow(v, 0.20).toDouble();
          final sx = 16 * math.pow(math.sin(t), 3) / 17;
          final sy = -(13 * math.cos(t) -
                  5 * math.cos(2 * t) -
                  2 * math.cos(3 * t) -
                  math.cos(4 * t)) /
              17;
          a = sx * k * 1.20;
          b = sy * k * 1.20 - 0.06;
          c = (rnd.nextBool() ? 1 : -1) * 0.50 * math.sqrt(math.max(0, 1 - k * k)) +
              (rnd.nextDouble() - 0.5) * 0.06;
      }
      p[i * 3] = a;
      p[i * 3 + 1] = b;
      p[i * 3 + 2] = c;
    }
    return p;
  }

  (double, double, double) _place(int shape, int i, double time) {
    final p = _base[shape];
    final a = p[i * 3], b = p[i * 3 + 1], c = p[i * 3 + 2];
    switch (shapes[shape]) {
      case CloudShape.globe:
        return onGlobe(a, b, time, 1.005);
      case CloudShape.ring:
        final t = a + time * (0.34 - 0.16 * (b - 1.12));
        final px = math.cos(t) * b, pz = math.sin(t) * b;
        const tilt = 0.30, roll = -0.16;
        final py = c + 0.03 * math.sin(time * 1.2 + a * 3);
        final yy = py * math.cos(tilt) + pz * math.sin(tilt) + 0.24;
        return (
          px * math.cos(roll) - yy * math.sin(roll),
          px * math.sin(roll) + yy * math.cos(roll),
          pz
        );
      case CloudShape.fountain:
        // Des étincelles montent sans fin de la boîte, en s'ouvrant.
        final k = (b + time * (0.10 + 0.08 * c)) % 1.0;
        final r = 0.10 + 1.15 * math.pow(k, 1.25) * (0.35 + 0.65 * c);
        final t = a + time * 0.25 + k * 1.6;
        return (math.cos(t) * r, 0.62 - 1.85 * k, math.sin(t) * r);
      case CloudShape.orbits:
        final t = a + time * (0.5 - 0.1 * b);
        final r = 1.16 + c + 0.08 * b;
        final px = math.cos(t) * r, pz = math.sin(t) * r;
        final tilt = const [0.32, -0.42, 1.15][b.toInt()];
        return (px, c + pz * math.sin(tilt) * 0.9, pz * math.cos(tilt));
      case CloudShape.heart:
        final beat = 1 + 0.045 * math.pow(math.max(0, math.sin(time * 2.4)), 6);
        final t = 0.55 * math.sin(time * 0.5);
        final co = math.cos(t), si = math.sin(t);
        return ((a * co + c * si) * beat, b * beat, (c * co - a * si) * beat);
    }
  }

  void update(double page, double time) {
    final p = page.clamp(0.0, shapes.length - 1.0);
    final from = p.floor(), to = math.min(from + 1, shapes.length - 1);
    final f = p - from;
    for (var i = 0; i < count; i++) {
      var (ax, ay, az) = _place(from, i, time);
      var wraps = _wraps(from);
      if (f > 0 && to != from) {
        final (bx, by, bz) = _place(to, i, time);
        // Chaque point part à son heure et s'écarte en route.
        final d = _seed[i] * 0.35;
        final k = Curves.easeInOutCubic
            .transform(((f - d) / 0.65).clamp(0.0, 1.0));
        if (k > 0.5) wraps = _wraps(to);
        final out = math.sin(k * math.pi) * (0.35 + 0.55 * _seed2[i]);
        ax = lerpDouble(ax, bx, k)! * (1 + out);
        ay = lerpDouble(ay, by, k)! * (1 + out) - out * 0.12;
        az = lerpDouble(az, bz, k)! * (1 + out);
      }
      final s = 3.4 / (3.4 - az);
      x[i] = ax * s;
      y[i] = ay * s;
      z[i] = az;
      front[i] = wraps && az >= 0;
    }
  }
}

/// Peint une moitié du nuage : derrière ou devant la scène.
class CloudPainter extends CustomPainter {
  CloudPainter(this.cloud,
      {required this.front,
      required this.radius,
      required this.color,
      required super.repaint});

  final LightCloud cloud;
  final bool front;
  final double Function(Size) radius;
  final Color Function() color;

  @override
  void paint(Canvas canvas, Size size) {
    const bands = 5;
    final r = radius(size);
    final c = Offset(size.width / 2, size.height / 2), tint = color();
    final buf = List.generate(
        bands, (_) => Float32List(LightCloud.count * 2));
    final n = List.filled(bands, 0);
    for (var i = 0; i < LightCloud.count; i++) {
      final z = cloud.z[i];
      if (front != cloud.front[i]) continue;
      final b = (((z + 1.1) / 2.2) * bands).floor().clamp(0, bands - 1);
      buf[b][n[b]++] = c.dx + cloud.x[i] * r;
      buf[b][n[b]++] = c.dy + cloud.y[i] * r;
    }
    for (var b = 0; b < bands; b++) {
      if (n[b] == 0) continue;
      final near = (b + 1) / bands;
      final pts = Float32List.sublistView(buf[b], 0, n[b]);
      final w = (0.8 + 1.5 * near) * (r / 150).clamp(0.8, 1.5);
      canvas
        ..drawRawPoints(
            PointMode.points,
            pts,
            Paint()
              ..color = tint.withValues(alpha: 0.12 * near)
              ..strokeWidth = w * 3.6
              ..blendMode = BlendMode.plus
              ..strokeCap = StrokeCap.round)
        ..drawRawPoints(
            PointMode.points,
            pts,
            Paint()
              ..color = Color.lerp(tint, Colors.white, 0.45 * near)!
                  .withValues(alpha: 0.22 + 0.75 * near * near)
              ..strokeWidth = w
              ..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(CloudPainter old) => true;
}
