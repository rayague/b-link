import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../../utils/avatar.dart';
import '../avatar_view.dart';
import '../emoji3d.dart';
import '../presence_demo.dart';
import 'cake_flames.dart';
import 'cloud.dart';
import 'world.dart';

/// Ce que reçoit chaque scène, à chaque image.
@immutable
class SceneFrame {
  /// Temps écoulé, en secondes ; et depuis l'arrivée sur la page.
  final double time, since;

  /// Écart avec la page affichée : 0 au centre, ±1 une page plus loin.
  final double delta;

  /// Rayon commun à la scène et au nuage de lumière.
  final double radius;
  final WorldImages images;

  /// Chaque scène est peinte en deux temps : l'objet, puis ce qui se lit
  /// (visages, textes), au-dessus du nuage de lumière.
  final bool over;

  const SceneFrame(
      {required this.time,
      required this.since,
      required this.delta,
      required this.radius,
      required this.images,
      this.over = false});

  double get focus => (1 - delta.abs()).clamp(0.0, 1.0);

  /// 0 → 1 entre [from] et [to] secondes après l'arrivée.
  double at(double from, double to, [Curve c = Curves.easeOutCubic]) =>
      c.transform(((since - from) / (to - from)).clamp(0.0, 1.0));
}

/// Place un enfant au point ([dx], [dy]) de la scène, en rayons, avec une
/// profondeur [z] (−1 au fond, 1 devant) qui règle sa taille.
class _At extends StatelessWidget {
  final SceneFrame f;
  final double dx, dy, z, scale, opacity, angle;
  final Widget child;
  const _At(this.f,
      {required this.dx,
      required this.dy,
      this.z = 0,
      this.scale = 1,
      this.opacity = 1,
      this.angle = 0,
      required this.child});

  @override
  Widget build(BuildContext context) {
    final p = 3.4 / (3.4 - z);
    // En changeant de page, ce qui est proche file plus vite.
    final slide = f.delta * f.radius * (1.1 + 0.9 * z);
    return Transform.translate(
      offset: Offset(dx * p * f.radius + slide, dy * p * f.radius),
      child: Transform.rotate(
        angle: angle,
        child: Transform.scale(
          scale: math.max(0, scale * p),
          child: Opacity(opacity: opacity.clamp(0.0, 1.0), child: child),
        ),
      ),
    );
  }
}

/// Pastille de verre sombre, lisible sur le ciel.
class NightChip extends StatelessWidget {
  final Widget? leading;
  final String text;
  const NightChip(this.text, {super.key, this.leading});

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.fromLTRB(leading == null ? 16 : 7, 7, 16, 7),
        decoration: BoxDecoration(
          color: const Color(0xD9FFFFFF),
          borderRadius: BorderRadius.circular(40),
          border: Border.all(color: Colors.white),
          boxShadow: const [
            BoxShadow(
                color: Color(0x59050818), blurRadius: 26, offset: Offset(0, 12)),
          ],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (leading != null) ...[leading!, const SizedBox(width: 9)],
          Flexible(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Brand.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w700)),
          ),
        ]),
      );
}

// ---------- 1. Les rappels : le gâteau tourne, les bougies brûlent ----------

class CakeScene extends StatelessWidget {
  final SceneFrame f;
  const CakeScene(this.f, {super.key});

  static void _flames(Canvas canvas, Size size, double frame, double time) {
    final a = frame.floor(), b = math.min(a + 1, cakeFlames.length - 1);
    final k = frame - a, u = size.width;
    for (var i = 0; i < 5; i++) {
      double v(int j) =>
          cakeFlames[a][i * 2 + j] +
          (cakeFlames[b][i * 2 + j] - cakeFlames[a][i * 2 + j]) * k;
      final o = Offset(v(0) * u, v(1) * u + u * 0.012);
      final f1 = math.sin(time * 9 + i * 2.1) * 0.6 +
          math.sin(time * 17.3 + i * 4.2) * 0.4;
      final h = u * 0.066 * (1 + 0.09 * f1), w = u * 0.0165;
      canvas.drawCircle(
          o.translate(0, -h * 0.4),
          u * 0.15,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = RadialGradient(colors: [
              const Color(0xFFFFA040).withValues(alpha: 0.30 + 0.05 * f1),
              const Color(0x00FF8020),
            ]).createShader(Rect.fromCircle(
                center: o.translate(0, -h * 0.4), radius: u * 0.15)));
      final tip = o.translate(f1 * w * 0.5, -h);
      Path drop(double s) => Path()
        ..moveTo(o.dx, o.dy)
        ..cubicTo(o.dx - w * 1.5 * s, o.dy - h * 0.12 * s, o.dx - w * 0.9 * s,
            o.dy - h * 0.55 * s, o.dx + (tip.dx - o.dx) * s, o.dy - h * s)
        ..cubicTo(o.dx + w * 0.9 * s, o.dy - h * 0.55 * s, o.dx + w * 1.5 * s,
            o.dy - h * 0.12 * s, o.dx, o.dy);
      canvas
        ..drawPath(
            drop(1),
            Paint()
              ..shader = const LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [Color(0xFFFFD27A), Color(0xFFFF9A2E), Color(0xE6FF5A14)],
              ).createShader(Rect.fromPoints(o.translate(-w, 0), tip)))
        ..drawPath(drop(0.58), Paint()..color = const Color(0xFFFFF6D8));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final yaw = 24 * math.sin(f.time * 0.55) - 34 * f.delta;
    final frame = (yaw.clamp(-36.0, 36.0) + 36) / 72 * 24;
    final side = f.radius * 2.35;
    Widget chip(String key, Avatar face, double dx, double dy, double z,
            double start) =>
        _At(f,
            dx: dx,
            dy: dy + 0.035 * math.sin(f.time * 1.3 + dx * 4),
            z: z,
            scale: f.at(start, start + 0.7, Curves.easeOutBack),
            opacity: f.focus * 1.6 - 0.4,
            angle: 0.03 * math.sin(f.time * 0.9 + dx * 5),
            child: NightChip(l10n.translate(key),
                leading: AvatarView(avatar: face, size: 34)));
    if (f.over) {
      return Stack(alignment: Alignment.center, children: [
        chip('onbNotif1', const Avatar('curly-w', tone: 4, backdrop: 2), -0.50,
            -1.20, 0.2, 0.5),
        chip('onbNotif2', const Avatar('beard', tone: 3, backdrop: 1), 0.42,
            -0.84, 0.25, 0.8),
        chip('onbNotif3', const Avatar('old-w', tone: 5, backdrop: 4), 0.02,
            1.10, 0.35, 1.1),
      ]);
    }
    return Stack(alignment: Alignment.center, children: [
      _At(f,
          dx: 0,
          dy: 0.16 + 0.025 * math.sin(f.time * 1.1),
          scale: 0.9 + 0.1 * f.focus,
          opacity: f.focus * 1.4,
          child: CustomPaint(
            size: Size.square(side),
            painter: SheetPainter(f.images['cake'], frame,
                over: (c, s, fr) => _flames(c, s, fr, f.time)),
          )),
    ]);
  }
}

// ---------- 2. Les jumeaux : un globe, des visages, des traits de lumière ----------

class GlobeScene extends StatelessWidget {
  final SceneFrame f;
  const GlobeScene(this.f, {super.key});

  static const _people = [
    (6.4, 2.4, Avatar('woman', tone: 5, backdrop: 0)),
    (48.8, 2.3, Avatar('red-m', tone: 1, backdrop: 3)),
    (-23.5, -46.6, Avatar('curly-m', tone: 4, backdrop: 5)),
    (40.7, -74.0, Avatar('blond-w', tone: 2, backdrop: 6)),
    (19.0, 72.8, Avatar('turban', tone: 3, backdrop: 4)),
    (35.6, 139.7, Avatar('girl', tone: 2, backdrop: 7)),
    (-1.3, 36.8, Avatar('scarf', tone: 5, backdrop: 2)),
    (-33.9, 151.2, Avatar('beard', tone: 2, backdrop: 1)),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pins = [
      for (final (i, p) in _people.indexed)
        (i: i, at: LightCloud.onGlobe(p.$1, p.$2, f.time, 1.06), face: p.$3)
    ]..sort((a, b) => a.at.$3.compareTo(b.at.$3));
    if (!f.over) {
      final show = Curves.easeInOut.transform(f.focus);
      return Center(
        child: Opacity(
          opacity: show,
          child: Transform.scale(
            scale: 0.7 + 0.3 * show,
            child: CustomPaint(
                size: Size.square(f.radius * 2),
                painter: _GlobePainter(f.time, _people)),
          ),
        ),
      );
    }
    return Stack(alignment: Alignment.center, children: [
      for (final p in pins)
        Builder(builder: (context) {
          final (x, y, z) = p.at;
          final front = ((z + 0.05) / 0.35).clamp(0.0, 1.0);
          if (front <= 0) return const SizedBox.shrink();
          final pop = f.at(0.3 + p.i * 0.09, 0.9 + p.i * 0.09, Curves.easeOutBack);
          return _At(f,
              dx: x,
              dy: y - 0.05,
              z: z * 0.6,
              scale: pop * (0.55 + 0.45 * front),
              opacity: front * f.focus,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: const [
                    BoxShadow(color: Color(0x99A6FFF0), blurRadius: 18),
                  ],
                ),
                child: AvatarView(avatar: p.face, size: f.radius * 0.29),
              ));
        }),
      _At(f,
          dx: 0,
          dy: 1.12 + 0.02 * math.sin(f.time * 1.4),
          z: 0.2,
          scale: f.at(1.0, 1.6, Curves.easeOutBack),
          opacity: f.focus,
          child: NightChip(l10n.translate('onbTwin'),
              leading: const Emoji3D(Emoji3D.cake, size: 30))),
    ]);
  }
}

class _GlobePainter extends CustomPainter {
  final double time;
  final List<(double, double, Avatar)> people;
  _GlobePainter(this.time, this.people);

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2, c = Offset(r, r);
    // Halo d'atmosphère, puis le corps de verre.
    canvas
      ..drawCircle(
          c,
          r * 1.35,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = const RadialGradient(
              colors: [Color(0x0074F2DC), Color(0x5574F2DC), Color(0x0074F2DC)],
              stops: [0.66, 0.75, 1],
            ).createShader(Rect.fromCircle(center: c, radius: r * 1.35)))
      ..drawCircle(
          c,
          r,
          Paint()
            ..shader = const RadialGradient(
              center: Alignment(-0.45, -0.55),
              radius: 1.25,
              colors: [Color(0xE65B7BE8), Color(0xE6283A9E), Color(0xF20A0F38)],
              stops: [0, 0.45, 1],
            ).createShader(Rect.fromCircle(center: c, radius: r)))
      ..drawCircle(
          c,
          r * 0.992,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * 0.018
            ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xCCD8FFF8), Color(0x2274F2DC)],
            ).createShader(Rect.fromCircle(center: c, radius: r)));

    // Traits de lumière entre les villes, qui voyagent sans fin.
    final home = people.first;
    for (var i = 1; i < people.length; i++) {
      final p = people[i];
      Offset? last;
      final head = (time * 0.33 + i * 0.19) % 1.4;
      for (var s = 0; s <= 40; s++) {
        final k = s / 40;
        final (x, y, z) = _arc(home.$1, home.$2, p.$1, p.$2, k);
        final q = 3.4 / (3.4 - z);
        final o = c + Offset(x * q, y * q) * r;
        if (last != null) {
          final near = ((z + 0.25) / 0.5).clamp(0.0, 1.0);
          final spark = math.exp(-math.pow((k - head) * 9, 2));
          canvas.drawLine(
              last,
              o,
              Paint()
                ..strokeCap = StrokeCap.round
                ..strokeWidth = r * (0.009 + 0.018 * spark)
                ..color = Color.lerp(const Color(0xFFFFD48A), Colors.white, spark)!
                    .withValues(alpha: near * (0.30 + 0.70 * spark)));
        }
        last = o;
      }
    }
  }

  (double, double, double) _arc(
      double la1, double lo1, double la2, double lo2, double k) {
    (double, double, double) v(double la, double lo) =>
        LightCloud.onGlobe(la, lo, time);
    final a = v(la1, lo1), b = v(la2, lo2);
    final dot = (a.$1 * b.$1 + a.$2 * b.$2 + a.$3 * b.$3).clamp(-1.0, 1.0);
    final w = math.acos(dot), s = math.sin(w);
    if (s < 0.001) return a;
    final p = math.sin((1 - k) * w) / s, q = math.sin(k * w) / s;
    final lift = 1.02 + 0.20 * w * math.sin(k * math.pi) * 0.6;
    return (
      (a.$1 * p + b.$1 * q) * lift,
      (a.$2 * p + b.$2 * q) * lift,
      (a.$3 * p + b.$3 * q) * lift
    );
  }

  @override
  bool shouldRepaint(_GlobePainter old) => old.time != time;
}

// ---------- 3. Les mots : le cadeau s'ouvre, le message s'écrit ----------

class GiftScene extends StatelessWidget {
  final SceneFrame f;
  const GiftScene(this.f, {super.key});

  static const _burst = [
    (Emoji3D.heart, -1.02, -0.62, 0.3), (Emoji3D.party, 0.98, -0.78, 0.1),
    (Emoji3D.balloon, -0.78, 0.40, -0.2), (Emoji3D.loveEyes, 1.02, 0.18, 0.45),
    (Emoji3D.sparkles, 0.30, -1.22, -0.1), (Emoji3D.bouquet, -0.98, 1.02, 0.5),
    (Emoji3D.partyFace, 0.92, 0.98, 0.35), (Emoji3D.star, -0.42, -1.18, 0.2), //
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (f.over) return const SizedBox.shrink();
    final frame = 24 * f.at(0.35, 1.55, Curves.easeOut);
    final side = f.radius * 1.75;
    final card = f.at(1.0, 1.9, Curves.easeOutBack);
    return Stack(alignment: Alignment.center, children: [
      _At(f,
          dx: 0,
          dy: 0.52 + 0.02 * math.sin(f.time * 1.2),
          scale: 0.9 + 0.1 * f.focus,
          opacity: f.focus * 1.4,
          child: CustomPaint(
              size: Size.square(side),
              painter: SheetPainter(f.images['gift'], frame))),
      for (final (i, (code, x, y, z)) in _burst.indexed)
        Builder(builder: (context) {
          final k = f.at(0.85 + i * 0.07, 2.1 + i * 0.07, Curves.easeOutBack);
          final fly = math.sin(k.clamp(0.0, 1.0) * math.pi) * 0.45;
          return _At(f,
              dx: x * 0.93 * k + 0.03 * math.sin(f.time * 0.9 + i),
              dy: 0.45 + (y - 0.45) * k - fly + 0.05 * math.sin(f.time * 1.2 + i * 1.7),
              z: z * k,
              scale: k.clamp(0.0, 1.2),
              opacity: f.focus,
              angle: (1 - k) * 2.5 * (i.isEven ? 1 : -1) +
                  0.14 * math.sin(f.time * 1.1 + i * 2),
              child: Emoji3D(code, size: f.radius * 0.42));
        }),
      _At(f,
          dx: 0,
          dy: 0.45 - 0.92 * card + 0.02 * math.sin(f.time),
          z: 0.12,
          scale: card,
          opacity: f.focus,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateX(0.9 * (1 - card))
              ..rotateY(0.10 * math.sin(f.time * 0.7) + 0.5 * f.delta),
            child: OverflowBox(
              maxHeight: double.infinity,
              child: _Letter(
                  width: math.min(f.radius * 1.72, 330),
                  to: l10n.translate('onbTo'),
                  text: l10n.translate('onbMessage'),
                  written: f.at(1.8, 4.6, Curves.linear)),
            ),
          )),
    ]);
  }
}

class _Letter extends StatelessWidget {
  final double width, written;
  final String to, text;
  const _Letter(
      {required this.width,
      required this.to,
      required this.text,
      required this.written});

  @override
  Widget build(BuildContext context) {
    // L'émoji final est posé en 3D.
    final words = text.replaceAll('✨', '').trim().characters;
    final n = (words.length * written).round();
    const style = TextStyle(
        color: Brand.ink, fontSize: 17, height: 1.42, fontWeight: FontWeight.w600);
    return Container(
      width: width,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFFFFF), Color(0xFFFFEEF3)]),
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [
          BoxShadow(
              color: Color(0x73200414), blurRadius: 44, offset: Offset(0, 22)),
        ],
      ),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
        Text(to.replaceAll('🎂', '').trim(),
            style: const TextStyle(
                color: Color(0xFFB02A58),
                fontSize: 13.5,
                fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        // Le texte entier garde sa place : rien ne saute pendant l'écriture.
        Text.rich(TextSpan(style: style, children: [
          TextSpan(text: words.take(n).toString()),
          TextSpan(
              text: words.skip(n).toString(),
              style: const TextStyle(color: Color(0x00000000))),
          WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Transform.scale(
                    scale: Curves.easeOutBack
                        .transform(((written - 0.92) / 0.08).clamp(0.0, 1.0)),
                    child: const Emoji3D(Emoji3D.sparkles, size: 24)),
              )),
        ])),
      ]),
    );
  }
}

// ---------- 4. Partout : la conversation, et B-Link qui se présente ----------

class EverywhereScene extends StatelessWidget {
  final SceneFrame f;
  const EverywhereScene(this.f, {super.key});

  static const _around = [
    (Emoji3D.gift, -1.05, -0.35, 0.4), (Emoji3D.balloon, 1.04, -0.55, -0.3),
    (Emoji3D.heart, 1.05, 0.60, 0.5), (Emoji3D.confettiBall, -1.0, 0.72, 0.1), //
  ];

  @override
  Widget build(BuildContext context) {
    if (f.over) return const SizedBox.shrink();
    final t = (f.since / 7.6) % 1.0;
    final scale = f.radius * 2.15 / PresenceDemo.size.height;
    Widget float((String, double, double, double) e, int i) => _At(f,
        dx: e.$2 + 0.04 * math.sin(f.time * 0.8 + i * 2),
        dy: e.$3 + 0.06 * math.sin(f.time * 1.1 + i * 1.4),
        z: e.$4,
        scale: f.at(0.4 + i * 0.12, 1.1 + i * 0.12, Curves.easeOutBack),
        opacity: f.focus,
        angle: 0.16 * math.sin(f.time * 0.9 + i),
        child: Emoji3D(e.$1, size: f.radius * 0.44));
    return Stack(alignment: Alignment.center, children: [
      for (final (i, e) in _around.indexed)
        if (e.$4 < 0.2) float(e, i),
      _At(f,
          dx: 0,
          dy: 0.02 * math.sin(f.time * 1.1),
          opacity: f.focus * 1.4,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0011)
              ..rotateX(0.05 + 0.03 * math.sin(f.time * 0.8))
              ..rotateY(0.20 * math.sin(f.time * 0.55) + 0.9 * f.delta)
              ..rotateZ(-0.025),
            child: SizedBox(
              width: PresenceDemo.size.width * scale,
              height: PresenceDemo.size.height * scale,
              child: OverflowBox(
                maxWidth: PresenceDemo.size.width,
                maxHeight: PresenceDemo.size.height,
                child: Transform.scale(
                    scale: scale,
                    child: PresenceDemo(t: AlwaysStoppedAnimation(t))),
              ),
            ),
          )),
      for (final (i, e) in _around.indexed)
        if (e.$4 >= 0.2) float(e, i),
    ]);
  }
}

// ---------- 5. Le ciel : un cœur d'étoiles, et ceux qui le partagent ----------

class SkyScene extends StatelessWidget {
  final SceneFrame f;
  const SkyScene(this.f, {super.key});

  @override
  Widget build(BuildContext context) {
    if (!f.over) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    Widget face(Avatar a, double dx, double dy, double size, double start,
            [String? label]) =>
        _At(f,
            dx: dx,
            dy: dy + 0.03 * math.sin(f.time * 1.2 + dx * 6),
            z: 0.3,
            scale: f.at(start, start + 0.8, Curves.easeOutBack),
            opacity: f.focus,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                  boxShadow: const [
                    BoxShadow(color: Color(0xB3FFD48A), blurRadius: 34),
                  ],
                ),
                child: AvatarView(avatar: a, size: f.radius * size),
              ),
              if (label != null) ...[
                const SizedBox(height: 8),
                NightChip(label),
              ],
            ]));
    return Stack(alignment: Alignment.center, children: [
      face(const Avatar('student-w', tone: 4, backdrop: 4), -0.40, -0.10, 0.50,
          0.7, l10n.translate('onbYou')),
      face(const Avatar('man', tone: 3, backdrop: 1), 0.40, -0.10, 0.50, 1.0,
          l10n.translate('onbTwinShort')),
    ]);
  }
}
