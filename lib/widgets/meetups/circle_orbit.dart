import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../theme/app_theme.dart';
import '../../utils/birth_circle.dart';
import '../emoji3d.dart';
import '../profile_avatar.dart';

/// Une personne du cercle d'anniversaire (fiche publique).
class CirclePerson {
  final String uid;
  final String name;
  final bool showPhoto;
  final String? avatar;
  final Closeness closeness;
  const CirclePerson(this.uid,
      {this.name = '',
      this.showPhoto = false,
      this.avatar,
      required this.closeness});
}

/// Le cercle d'anniversaire, en relief : soi au centre, et trois anneaux qui
/// tournent (même jour, même semaine, même mois). Les visages passent devant
/// et derrière ; on fait tourner le tout du doigt, et choisir un anneau
/// ([focus]) rapproche la caméra.
class CircleOrbit extends StatefulWidget {
  final Widget me;
  final List<CirclePerson> people;
  final Closeness? focus;
  final double height;
  const CircleOrbit({
    super.key,
    required this.me,
    required this.people,
    this.focus,
    this.height = 300,
  });

  /// Couleur de chaque anneau (aussi celle des étiquettes).
  static Color colorOf(BuildContext context, Closeness c) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return switch (c) {
      Closeness.day => dark ? const Color(0xFFF2C75C) : const Color(0xFF8A5F0A),
      Closeness.week => dark ? const Color(0xFFFF9C86) : const Color(0xFFB5432A),
      Closeness.month => dark ? const Color(0xFFA9B6FF) : const Color(0xFF4A57B5),
    };
  }

  /// Visages montrés au plus par anneau : au-delà, ils se cacheraient.
  static const capacity = {
    Closeness.day: 4,
    Closeness.week: 6,
    Closeness.month: 8,
  };

  @override
  State<CircleOrbit> createState() => _CircleOrbitState();
}

class _CircleOrbitState extends State<CircleOrbit>
    with TickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  late final AnimationController _open = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1500));
  late final AnimationController _zoom = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 700), value: 1);
  double _zoomFrom = 1, _zoomTo = 1;
  final _angle = ValueNotifier<double>(0);
  Duration _last = Duration.zero;

  /// Élan donné par le doigt (radians par seconde), qui s'amortit.
  double _spin = 0;
  bool _held = false;
  bool _still = false;

  static double _zoomFor(Closeness? c) => switch (c) {
        Closeness.day => 1.75,
        Closeness.week => 1.3,
        _ => 1.0,
      };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.of(context).disableAnimations;
    if (_still) {
      _ticker.stop();
      _open.value = 1;
    } else {
      if (!_ticker.isActive) {
        _last = Duration.zero;
        _ticker.start();
      }
      if (_open.value == 0) _open.forward();
    }
  }

  @override
  void didUpdateWidget(CircleOrbit old) {
    super.didUpdateWidget(old);
    if (old.focus != widget.focus) {
      _zoomFrom = _camera;
      _zoomTo = _zoomFor(widget.focus);
      _still ? _zoom.value = 1 : _zoom.forward(from: 0);
    }
    // Autre lieu : les visages rejoignent leurs anneaux.
    if (!identical(old.people, widget.people) && !_still) {
      _open.forward(from: 0.25);
    }
  }

  double get _camera =>
      _zoomFrom +
      (_zoomTo - _zoomFrom) * Curves.easeInOutCubic.transform(_zoom.value);

  void _tick(Duration now) {
    final dt = math.min(0.05, (now - _last).inMicroseconds / 1e6);
    _last = now;
    if (_held) return;
    _spin *= math.pow(0.18, dt);
    _angle.value += (0.16 + _spin) * dt;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _open.dispose();
    _zoom.dispose();
    _angle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bodies = <_Body>[];
    final children = <Widget>[];
    for (final c in Closeness.values) {
      final here = [
        for (final p in widget.people)
          if (p.closeness == c) p,
      ].take(CircleOrbit.capacity[c]!).toList();
      // Un anneau vide garde un petit satellite : il attend du monde.
      final satellites = here.isEmpty
          ? switch (c) {
              Closeness.day => const [Emoji3D.cake],
              Closeness.week => const [Emoji3D.balloon],
              Closeness.month => const [Emoji3D.gift, Emoji3D.sparkles],
            }
          : const <String>[];
      final n = here.length + satellites.length;
      final color = CircleOrbit.colorOf(context, c);
      for (var i = 0; i < n; i++) {
        bodies.add(_Body(c, i / n * 2 * math.pi + c.index * 0.9));
        children.add(i < here.length
            ? _Face(person: here[i], color: color)
            : Emoji3D(satellites[i - here.length], size: 34));
      }
    }
    return Semantics(
      container: true,
      child: GestureDetector(
        onHorizontalDragStart: (_) => _held = true,
        onHorizontalDragUpdate: (d) => _angle.value -= d.delta.dx * 0.009,
        onHorizontalDragCancel: () => _held = false,
        onHorizontalDragEnd: (d) {
          _held = false;
          _spin = (-d.velocity.pixelsPerSecond.dx * 0.006).clamp(-9.0, 9.0);
        },
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: ShaderMask(
            // Le haut et le bas s'effacent quand la caméra s'approche.
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.white,
                  Colors.white,
                  Colors.transparent,
                ],
                stops: [0, 0.1, 0.86, 1]).createShader(r),
            child: ClipRect(
              child: Flow(
                delegate: _OrbitDelegate(
                  bodies: bodies,
                  angle: _angle,
                  open: _open,
                  zoom: _zoom,
                  camera: () => _camera,
                ),
                children: [
                  for (final front in const [false, true])
                    CustomPaint(
                      painter: _RingsPainter(
                        front: front,
                        angle: _angle,
                        open: _open,
                        zoom: _zoom,
                        camera: () => _camera,
                        focus: widget.focus,
                        colors: [
                          for (final c in Closeness.values)
                            CircleOrbit.colorOf(context, c),
                        ],
                        glow: Brand.goldSoft,
                        dark: Theme.of(context).brightness == Brightness.dark,
                      ),
                    ),
                  widget.me,
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Body {
  final Closeness ring;
  final double phase;
  const _Body(this.ring, this.phase);
}

/// Géométrie commune aux anneaux et aux visages : des cercles à plat, vus
/// d'un peu au-dessus, avec perspective.
abstract final class _Space {
  static const _radii = [0.215, 0.325, 0.43];
  static const tilt = 0.44;

  static double unit(Size s) => math.min(s.width, s.height * 1.7);
  static Offset centre(Size s) => Offset(s.width / 2, s.height * 0.5);

  /// Chaque anneau s'ouvre un peu après le précédent, avec un rebond.
  static double openOf(int ring, double t) {
    final u = ((t - ring * 0.14) / 0.72).clamp(0.0, 1.0);
    return Curves.easeOutBack.transform(u);
  }

  static double radius(int ring, Size s, double open, double camera) =>
      _radii[ring] * unit(s) * openOf(ring, open) * camera;

  /// Les anneaux extérieurs tournent plus lentement, celui du milieu en
  /// sens inverse.
  static double turn(int ring, double angle) =>
      angle * const [1.0, -0.72, 0.5][ring];

  /// Position à l'écran et échelle (perspective) d'un point d'un anneau.
  static (Offset, double) project(
      int ring, double a, Size s, double open, double camera) {
    final r = radius(ring, s, open, camera);
    final depth = math.sin(a); // -1 au fond, 1 devant
    final k = 1 / (1 - depth * 0.17);
    return (
      centre(s) + Offset(math.cos(a) * r * k, depth * r * tilt * k),
      k,
    );
  }
}

class _OrbitDelegate extends FlowDelegate {
  final List<_Body> bodies;
  final ValueNotifier<double> angle;
  final Animation<double> open, zoom;
  final double Function() camera;
  _OrbitDelegate({
    required this.bodies,
    required this.angle,
    required this.open,
    required this.zoom,
    required this.camera,
  }) : super(repaint: Listenable.merge([angle, open, zoom]));

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      i < 2 ? BoxConstraints.tight(constraints.biggest) : const BoxConstraints();

  @override
  void paintChildren(FlowPaintingContext context) {
    final size = context.size, cam = camera();
    void at(int i, Offset p, double scale, double opacity) {
      final s = context.getChildSize(i)!;
      context.paintChild(i,
          transform: Matrix4.identity()
            ..translateByDouble(p.dx, p.dy, 0, 1)
            ..scaleByDouble(scale, scale, 1, 1)
            ..translateByDouble(-s.width / 2, -s.height / 2, 0, 1),
          opacity: opacity);
    }

    final placed = [
      for (var i = 0; i < bodies.length; i++)
        () {
          final b = bodies[i];
          final a = b.phase + _Space.turn(b.ring.index, angle.value);
          final (p, k) =
              _Space.project(b.ring.index, a, size, open.value, cam);
          return (i: i + 3, p: p, k: k, depth: math.sin(a), ring: b.ring.index);
        }(),
    ]..sort((a, b) => a.p.dy.compareTo(b.p.dy));

    void draw(Iterable<({int i, Offset p, double k, double depth, int ring})> l) {
      for (final b in l) {
        final o = _Space.openOf(b.ring, open.value).clamp(0.0, 1.0);
        final near = (b.depth + 1) / 2;
        at(b.i, b.p, (0.62 + 0.38 * near) * o * math.sqrt(cam) * b.k,
            o * (0.55 + 0.45 * near));
      }
    }

    context.paintChild(0);
    draw(placed.where((b) => b.depth < 0));
    final pop = Curves.easeOutBack.transform((open.value / 0.5).clamp(0.0, 1.0));
    at(2, _Space.centre(size) - Offset(0, size.height * 0.055), pop,
        pop.clamp(0.0, 1.0));
    context.paintChild(1);
    draw(placed.where((b) => b.depth >= 0));
  }

  @override
  bool shouldRepaint(_OrbitDelegate old) => true;
}

class _RingsPainter extends CustomPainter {
  final bool front, dark;
  final ValueNotifier<double> angle;
  final Animation<double> open, zoom;
  final double Function() camera;
  final Closeness? focus;
  final List<Color> colors;
  final Color glow;
  _RingsPainter({
    required this.front,
    required this.dark,
    required this.angle,
    required this.open,
    required this.zoom,
    required this.camera,
    required this.focus,
    required this.colors,
    required this.glow,
  }) : super(repaint: Listenable.merge([angle, open, zoom]));

  @override
  void paint(Canvas canvas, Size size) {
    final cam = camera(), c = _Space.centre(size);
    if (!front) {
      // Halo sous soi, et poussière d'étoiles qui dérive.
      final r = _Space.unit(size) * 0.42 * math.sqrt(cam) * open.value;
      canvas.drawOval(
        Rect.fromCenter(center: c, width: r * 2.2, height: r * 1.5),
        Paint()
          ..shader = RadialGradient(colors: [
            glow.withValues(alpha: dark ? 0.34 : 0.62),
            glow.withValues(alpha: 0),
          ]).createShader(
              Rect.fromCenter(center: c, width: r * 2.2, height: r * 1.5)),
      );
      final dust = Paint();
      for (var i = 0; i < 46; i++) {
        final u = (i * 0.61803) % 1, v = (i * 0.38196 * 1.7) % 1;
        final x = ((u + angle.value * 0.012 * (1 + i % 3)) % 1) * size.width;
        final twinkle = 0.5 + 0.5 * math.sin(angle.value * 6 + i * 1.9);
        dust.color = colors[i % 3]
            .withValues(alpha: (dark ? 0.5 : 0.34) * twinkle * open.value);
        canvas.drawCircle(Offset(x, v * size.height), 0.7 + (i % 4) * 0.45, dust);
      }
    }
    for (var ring = 0; ring < 3; ring++) {
      final on = focus == null || focus!.index == ring;
      final a0 = front ? 0.0 : math.pi;
      Offset at(double a) =>
          _Space.project(ring, a, size, open.value, cam).$1;
      final path = Path()..moveTo(at(a0).dx, at(a0).dy);
      for (var i = 1; i <= 48; i++) {
        final p = at(a0 + i / 48 * math.pi);
        path.lineTo(p.dx, p.dy);
      }
      final alpha = (on ? 1.0 : 0.35) * (front ? 0.85 : 0.4) * open.value;
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = front ? 5 : 3
            ..color = colors[ring].withValues(alpha: alpha * 0.16));
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = front ? 1.6 : 1.1
            ..color = colors[ring].withValues(alpha: alpha));
      // Une étincelle parcourt chaque anneau, avec sa traîne.
      final head = _Space.turn(ring, angle.value) * 2.4 + ring * 2.0;
      for (var i = 0; i < 9; i++) {
        final a = head - i * 0.05 * (ring == 1 ? -1 : 1);
        if ((math.sin(a) >= 0) != front) continue;
        canvas.drawCircle(
            at(a),
            2.6 - i * 0.22,
            Paint()
              ..color = Color.lerp(Colors.white, colors[ring], i / 6 > 1 ? 1 : i / 6)!
                  .withValues(alpha: alpha * (1 - i / 9)));
      }
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => true;
}

class _Face extends StatelessWidget {
  final CirclePerson person;
  final Color color;
  const _Face({required this.person, required this.color});

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Glass.of(context).backdrop,
            border: Border.all(color: color, width: 1.8),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 9,
                  offset: const Offset(0, 5)),
            ],
          ),
          child: ProfileAvatar(
            uid: person.uid,
            name: person.name,
            showPhoto: person.showPhoto,
            avatar: person.avatar,
            size: 40,
          ),
        ),
      );
}
