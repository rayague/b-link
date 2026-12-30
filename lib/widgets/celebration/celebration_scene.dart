import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'mood_palette.dart';

const _tau = math.pi * 2;

class _Star {
  final double x, y, r, speed, phase;
  const _Star(this.x, this.y, this.r, this.speed, this.phase);
}

class _Smoke {
  double x, y, vx, vy, r, alpha;
  final double phase;
  _Smoke(this.x, this.y, this.vx, this.vy, this.r, this.alpha, this.phase);
}

class _Rocket {
  final double x, top, vy;
  double y;
  _Rocket(this.x, this.y, this.vy, this.top);
}

class _Spark {
  double x, y, vx, vy, life = 1;
  final double fade;
  final Color color;
  _Spark(this.x, this.y, this.vx, this.vy, this.fade, this.color);
}

class _Confetti {
  double x, y, turn, flip;
  final double vx, vy, w, h, spin;
  final Color color;
  _Confetti(this.x, this.y, this.turn, this.flip, this.vx, this.vy, this.w,
      this.h, this.spin, this.color);
}

enum CelebrationStage { cake, party }

/// État animé d'une célébration : gâteau et bougies à souffler, puis feux
/// d'artifice et confettis. Même mise en scène que la page web
/// (hosting/s.js). Avance avec [tick] ; se dessine avec [CelebrationPainter].
class CelebrationScene extends ChangeNotifier {
  CelebrationScene({required this.palette, int? seed})
      : _random = math.Random(seed) {
    _stars = List.generate(
        120,
        (_) => _Star(_random.nextDouble(), _random.nextDouble() * 0.9,
            _between(0.4, 1.5), _between(0.4, 1.8), _between(0, _tau)));
  }

  static const candleCount = 5;

  MoodPalette palette;
  final math.Random _random;
  late final List<_Star> _stars;

  CelebrationStage stage = CelebrationStage.cake;

  /// Appelé quand une bougie s'éteint, puis quand la fête commence.
  VoidCallback? onBlow;
  VoidCallback? onParty;

  final List<bool> _lit = List.filled(candleCount, true);
  int get litCount => _lit.where((l) => l).length;

  Size _size = Size.zero;
  double _time = 0, _entered = 0, _glow = 0, _nextRocket = 0, _partyAt = 0;
  double? _outAt;
  final List<_Smoke> _smoke = [];
  final List<_Rocket> _rockets = [];
  final List<_Spark> _sparks = [];
  final List<_Confetti> _confetti = [];

  double _between(double a, double b) => a + _random.nextDouble() * (b - a);

  void resize(Size size) => _size = size;

  /// Affiche tout de suite l'état final d'une étape (animations réduites).
  void settle(CelebrationStage to) {
    stage = to;
    _entered = 1;
    _glow = litCount / candleCount;
    notifyListeners();
  }

  // ---------- Géométrie du gâteau ----------
  double get _cakeWidth => math.min(
      330, math.min(_size.width * 0.78, _size.height * 0.5));
  double get _base => math.min(_size.height * 0.86, _size.height - 56);
  double get _lower => _cakeWidth * 0.30;
  double get _upper => _cakeWidth * 0.24;

  /// Pied de la bougie [i].
  Offset _candle(int i) {
    final u = (i - 2) / 2;
    return Offset(_size.width / 2 + u * _cakeWidth * 0.25,
        _base - _lower - _upper + _cakeWidth * 0.02);
  }

  double get _candleHeight => _cakeWidth * 0.17;

  /// Souffle les bougies sous le doigt.
  void touch(Offset at) {
    if (stage != CelebrationStage.cake || _entered < 0.9) return;
    for (var i = 0; i < candleCount; i++) {
      final flame = _candle(i) - Offset(0, _candleHeight + 14);
      if ((at - flame).distance < math.max(28, _cakeWidth * 0.1)) blow(i);
    }
  }

  void blow(int i) {
    if (!_lit[i]) return;
    _lit[i] = false;
    final wick = _candle(i) - Offset(0, _candleHeight + 8);
    for (var k = 0; k < 10; k++) {
      _smoke.add(_Smoke(wick.dx, wick.dy, _between(-15, 15), _between(-66, -30),
          _between(3, 6), 0.35, _between(0, 6)));
    }
    onBlow?.call();
    if (litCount == 0) _outAt = _time;
    notifyListeners();
  }

  /// Rallume tout (« Revoir »).
  void restart() {
    _lit.fillRange(0, candleCount, true);
    stage = CelebrationStage.cake;
    _entered = _glow = 0;
    _outAt = null;
    _smoke.clear();
    _rockets.clear();
    _sparks.clear();
    _confetti.clear();
    notifyListeners();
  }

  void _startParty() {
    stage = CelebrationStage.party;
    _outAt = null;
    _partyAt = _nextRocket = _time;
    for (var i = 0; i < math.min(150, _size.width / 3); i++) {
      _confetti.add(_Confetti(
          _between(0, _size.width),
          _between(-_size.height * 0.6, -10),
          _between(0, _tau),
          _between(0, _tau),
          _between(-36, 36),
          _between(84, 190),
          _between(5, 9),
          _between(8, 14),
          _between(-7, 7),
          palette.party[i % palette.party.length]));
    }
    onParty?.call();
  }

  /// Avance de [dt] secondes.
  void tick(double dt) {
    if (_size.isEmpty) return;
    // Après une pause (app en arrière-plan), pas de saut.
    final d = dt.clamp(0.0, 0.05);
    _time += d;
    if (stage == CelebrationStage.cake) {
      _entered = math.min(1, _entered + d / 1.1);
      _glow += (litCount / candleCount - _glow) * (1 - math.pow(0.02, d));
      final out = _outAt;
      if (out != null && _time - out > 1.1) _startParty();
    }
    for (final p in _smoke) {
      p
        ..x += (p.vx + math.sin(_time * 2 + p.phase) * 15) * d
        ..y += p.vy * d
        ..r += 11 * d
        ..alpha -= 0.27 * d;
    }
    _smoke.removeWhere((p) => p.alpha <= 0);
    if (stage == CelebrationStage.party) _tickParty(d);
    notifyListeners();
  }

  void _tickParty(double d) {
    if (_time >= _nextRocket) {
      _rockets.add(_Rocket(
          _between(_size.width * 0.15, _size.width * 0.85),
          _size.height + 10,
          -_between(_size.height * 0.8, _size.height * 1.05),
          _between(_size.height * 0.1, _size.height * 0.42)));
      _nextRocket = _time +
          (_time - _partyAt < 9 ? _between(0.26, 0.7) : _between(1.6, 3.2));
    }
    for (final r in _rockets) {
      r.y += r.vy * d;
      if (r.y <= r.top) _burst(Offset(r.x, r.y));
    }
    _rockets.removeWhere((r) => r.y <= r.top);

    final drag = math.pow(0.22, d).toDouble();
    for (final s in _sparks) {
      s
        ..vx *= drag
        ..vy = s.vy * drag + 160 * d
        ..x += s.vx * d
        ..y += s.vy * d
        ..life -= s.fade * d;
    }
    _sparks.removeWhere((s) => s.life <= 0);
    for (final c in _confetti) {
      c
        ..flip += 5.4 * d
        ..turn += c.spin * d
        ..x += (c.vx + math.sin(c.flip) * 54) * d
        ..y += c.vy * d;
    }
    _confetti.removeWhere((c) => c.y > _size.height + 20);
  }

  void _burst(Offset at) {
    final color = palette.party[_random.nextInt(palette.party.length)];
    const n = 56;
    for (var i = 0; i < n; i++) {
      final a = i / n * _tau + _between(-0.06, 0.06);
      final v = _between(90, 330);
      _sparks.add(_Spark(at.dx, at.dy, math.cos(a) * v, math.sin(a) * v,
          _between(0.55, 1.1), _random.nextDouble() < 0.2 ? Colors.white : color));
    }
  }
}

/// Dessine une [CelebrationScene].
class CelebrationPainter extends CustomPainter {
  final CelebrationScene scene;
  CelebrationPainter(this.scene) : super(repaint: scene);

  @override
  void paint(Canvas canvas, Size size) {
    scene.resize(size);
    _stars(canvas, size);
    if (scene.stage == CelebrationStage.cake) _cake(canvas, size);
    for (final p in scene._smoke) {
      canvas.drawCircle(
          Offset(p.x, p.y),
          p.r,
          Paint()
            ..color = const Color(0xFFD6D8E6)
                .withValues(alpha: p.alpha.clamp(0.0, 1.0)));
    }
    if (scene.stage == CelebrationStage.party) _party(canvas);
  }

  void _stars(Canvas canvas, Size size) {
    final dim =
        scene.stage == CelebrationStage.cake ? 1 - scene._glow * 0.5 : 1.0;
    final paint = Paint();
    for (final s in scene._stars) {
      final a = 0.25 + 0.55 * (0.5 + 0.5 * math.sin(scene._time * s.speed + s.phase));
      paint.color = Colors.white.withValues(alpha: a * dim);
      canvas.drawCircle(Offset(s.x * size.width, s.y * size.height), s.r, paint);
    }
  }

  void _cake(Canvas canvas, Size size) {
    final s = scene, w = s._cakeWidth, cx = size.width / 2, base = s._base;
    final enter = Curves.easeOutCubic.transform(s._entered);
    canvas.save();
    canvas.translate(
        0, (1 - enter) * (size.height - base + s._lower + s._upper + 120));

    // Lumière chaude des bougies.
    final top = Offset(cx, base - s._lower - s._upper);
    canvas.drawCircle(
        top,
        w * 1.5,
        Paint()
          ..shader = ui.Gradient.radial(top, w * 1.5, [
            const Color(0xFFFFB25C).withValues(alpha: 0.30 * s._glow),
            const Color(0x00FF963C),
          ]));

    // Assiette.
    Rect oval(double y, double rx, double ry) => Rect.fromCenter(
        center: Offset(cx, y), width: rx * 2, height: ry * 2);
    canvas.drawOval(oval(base + 12, w * 0.62, 12),
        Paint()..color = const Color(0x59000000));
    canvas.drawOval(
        oval(base + 5, w * 0.58, 11), Paint()..color = const Color(0xFFC9C4B4));
    canvas.drawOval(
        oval(base + 2, w * 0.58, 11), Paint()..color = const Color(0xFFE9E6DC));

    _tier(canvas, cx, base, w, s._lower);
    _tier(canvas, cx, base - s._lower, w * 0.7, s._upper);

    final cw = math.max(8.0, w * 0.034), ch = s._candleHeight;
    for (var i = 0; i < CelebrationScene.candleCount; i++) {
      final foot = s._candle(i);
      final tint = s.palette.party[i.isOdd ? 1 : 0];
      final body = Rect.fromLTWH(foot.dx - cw / 2, foot.dy - ch, cw, ch);
      canvas.drawRRect(
          RRect.fromRectAndRadius(body, const Radius.circular(3)),
          Paint()
            ..shader = ui.Gradient.linear(body.centerLeft, body.centerRight,
                [tint, Colors.white, tint], [0, 0.5, 1]));
      final wick = foot - Offset(0, ch);
      canvas.drawLine(
          wick,
          wick - const Offset(0, 7),
          Paint()
            ..color = const Color(0xFF3A2D2A)
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round);
      if (s._lit[i]) _flame(canvas, wick - const Offset(0, 5), w * 0.105, i * 1.7);
    }
    canvas.restore();
  }

  void _tier(Canvas canvas, double cx, double bottom, double w, double h) {
    final p = scene.palette, light = scene._glow;
    final rect = Rect.fromLTWH(cx - w / 2, bottom - h, w, h);
    final shape = RRect.fromRectAndRadius(rect, const Radius.circular(14));
    canvas.drawRRect(
        shape,
        Paint()
          ..shader = ui.Gradient.linear(rect.centerLeft, rect.centerRight,
              [p.creamShade, p.cream, p.creamShade], [0, 0.35, 1]));
    canvas.drawRRect(
        shape,
        Paint()
          ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter,
              const [Color(0x00603014), Color(0x42603014)]));
    canvas.drawRRect(
        shape,
        Paint()
          ..color = const Color(0xFFFFC478).withValues(alpha: 0.16 * light));

    // Glaçage coulant.
    final n = (w / 26).round(), step = w / n, x = rect.left, y = rect.top - 2;
    final icing = Path()
      ..moveTo(x, y + 14)
      ..arcToPoint(Offset(x + 14, y), radius: const Radius.circular(14))
      ..lineTo(x + w - 14, y)
      ..arcToPoint(Offset(x + w, y + 14), radius: const Radius.circular(14));
    for (var i = n - 1; i >= 0; i--) {
      final drip = y + h * (0.24 + 0.17 * math.sin(i * 2.3 + w).abs()) - step / 2;
      icing
        ..lineTo(x + (i + 1) * step, drip)
        ..arcToPoint(Offset(x + i * step, drip),
            radius: Radius.circular(step / 2));
    }
    icing.close();
    canvas.drawPath(icing, Paint()..color = p.icing);
    canvas.drawRRect(
        RRect.fromLTRBR(x + 10, y + 3, x + w - 10, y + 7, const Radius.circular(2)),
        Paint()..color = Colors.white.withValues(alpha: 0.10 + 0.10 * light));
    final pearl = Paint()..color = p.party.first;
    for (var i = 0; i < n; i += 2) {
      canvas.drawCircle(
          Offset(x + (i + 0.5) * step, bottom - h * 0.16), 2.6, pearl);
    }
  }

  void _flame(Canvas canvas, Offset at, double s, double seed) {
    final t = scene._time;
    final f = math.sin(t * 9 + seed) * 0.6 + math.sin(t * 17.3 + seed * 2.1) * 0.4;
    final h = s * (1 + f * 0.09), lean = f * s * 0.09;
    final heart = at - Offset(0, h * 0.45);
    canvas.drawCircle(
        heart,
        s * 2.4,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(heart, s * 2.4,
              const [Color(0x6BFFBA5C), Color(0x00FF963C)]));
    void drop(double k, Color color) {
      final tip = Offset(at.dx + lean * k, at.dy - h * k);
      canvas.drawPath(
          Path()
            ..moveTo(tip.dx, tip.dy)
            ..cubicTo(at.dx + s * 0.34 * k, at.dy - h * 0.45 * k,
                at.dx + s * 0.30 * k, at.dy, at.dx, at.dy)
            ..cubicTo(at.dx - s * 0.30 * k, at.dy, at.dx - s * 0.34 * k,
                at.dy - h * 0.45 * k, tip.dx, tip.dy),
          Paint()..color = color);
    }

    drop(1, const Color(0xFFFF9B3D));
    drop(0.74, const Color(0xFFFFD36B));
    drop(0.42, const Color(0xFFFFF8E2));
  }

  void _party(Canvas canvas) {
    for (final r in scene._rockets) {
      final head = Offset(r.x, r.y), tail = Offset(r.x, r.y + 46);
      canvas.drawLine(
          head,
          tail,
          Paint()
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round
            ..shader = ui.Gradient.linear(
                head, tail, const [Color(0xE6FFECBE), Color(0x00FFBE6E)]));
    }
    final spark = Paint()
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..blendMode = BlendMode.plus;
    for (final s in scene._sparks) {
      spark.color = s.color.withValues(alpha: s.life.clamp(0.0, 1.0));
      canvas.drawLine(Offset(s.x - s.vx * 0.03, s.y - s.vy * 0.03),
          Offset(s.x, s.y), spark);
    }
    final paper = Paint();
    for (final c in scene._confetti) {
      canvas
        ..save()
        ..translate(c.x, c.y)
        ..rotate(c.turn)
        ..scale(1, math.cos(c.flip * 1.4));
      canvas.drawRect(
          Rect.fromCenter(center: Offset.zero, width: c.w, height: c.h),
          paper..color = c.color);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(CelebrationPainter old) => old.scene != scene;
}
