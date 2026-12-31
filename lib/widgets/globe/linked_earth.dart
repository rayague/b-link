import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../utils/avatar.dart';
import '../avatar_view.dart';
import 'globe_math.dart';

/// L'image d'ouverture de l'écran de connexion : la Terre au lever du jour,
/// où deux personnes nées le même jour se trouvent, reliées par un fil d'or.
/// Puis deux autres, ailleurs. Décor pur : ni appui, ni lecteur d'écran.
class LinkedEarth extends StatefulWidget {
  /// Centre et rayon de la Terre, dans ce widget.
  final Offset center;
  final double radius;
  const LinkedEarth({super.key, required this.center, required this.radius});

  @override
  State<LinkedEarth> createState() => LinkedEarthState();
}

/// Une rencontre : deux lieux et deux visages.
typedef EarthLink = ({EarthPoint a, EarthPoint b, Avatar from, Avatar to});

class LinkedEarthState extends State<LinkedEarth>
    with SingleTickerProviderStateMixin {
  /// Durée d'une rencontre, et temps laissé à la Terre pour apparaître.
  static const cycle = 5.6, lead = 1.1;

  /// Un tour en quatre minutes, en partant de l'Afrique et de l'Europe.
  static const _degPerSecond = 1.5, _lat = 16.0, _lon0 = 14.0;

  /// Au-delà, dessiner une image prend trop de temps : la Terre se fige.
  static const _slow = Duration(milliseconds: 16);

  static const _places = <EarthPoint>[
    (lat: 6.4, lon: 2.4), (lat: 14.7, lon: -17.4), (lat: -1.3, lon: 36.8), //
    (lat: -26.2, lon: 28.0), (lat: 30.0, lon: 31.2), (lat: 33.6, lon: -7.6),
    (lat: 48.9, lon: 2.3), (lat: 41.0, lon: 29.0), (lat: 59.3, lon: 18.1),
    (lat: 40.4, lon: -3.7), (lat: 45.5, lon: -73.6), (lat: 19.4, lon: -99.1),
    (lat: 34.1, lon: -118.2), (lat: 4.7, lon: -74.1), (lat: -23.6, lon: -46.6),
    (lat: -34.6, lon: -58.4), (lat: 19.1, lon: 72.9), (lat: 25.2, lon: 55.3),
    (lat: 13.8, lon: 100.5), (lat: 35.7, lon: 139.7), (lat: 1.4, lon: 103.8),
    (lat: -33.9, lon: 151.2), (lat: 21.3, lon: -157.9), (lat: -36.8, lon: 174.8),
    // Le Pacifique aussi a ses jumeaux.
    (lat: -17.5, lon: -149.6), (lat: -18.1, lon: 178.4), (lat: 13.4, lon: 144.8),
    (lat: 61.2, lon: -149.9), (lat: 47.6, lon: -122.3), (lat: 1.9, lon: -157.4),
    (lat: -9.4, lon: 147.2), (lat: 28.6, lon: 77.2), (lat: 55.0, lon: 82.9),
    (lat: -12.0, lon: -77.0), (lat: -4.3, lon: 15.3), (lat: 64.1, lon: -21.9),
  ];

  static const _faces = [
    Avatar('curly-w', tone: 5, backdrop: 2), Avatar('beard', tone: 2, backdrop: 1), //
    Avatar('scarf', tone: 3, backdrop: 5), Avatar('curly-m', tone: 5, backdrop: 4),
    Avatar('red-w', tone: 1, backdrop: 3), Avatar('man', tone: 4, backdrop: 0),
    Avatar('old-w', tone: 2, backdrop: 5), Avatar('woman', tone: 5, backdrop: 4),
    Avatar('blond-m', tone: 1, backdrop: 7), Avatar('girl', tone: 4, backdrop: 2),
  ];

  late final Ticker _ticker = createTicker(_tick);
  final _lights = _Ping(), _ground = _Ping();
  final _links = <int, EarthLink?>{};
  ui.FragmentShader? _shader;
  ui.Image? _day, _night, _image;
  Duration? _last;
  double _t = 0, _spun = 0, _drawn = -1;
  double _ratio = 1;
  bool _still = false, _tired = false;
  final _raster = <int>[];

  /// 0 à 1 : la Terre arrive.
  double get _enter => Curves.easeOutCubic.transform((_t / 1.6).clamp(0, 1));
  double get _lon => _lon0 - _spun;
  GlobeView get _view => GlobeView(_lat, _lon);

  @visibleForTesting
  bool get moving => _ticker.isActive;
  @visibleForTesting
  bool get frozen => _tired;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_watch);
    load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    _ratio = MediaQuery.devicePixelRatioOf(context);
    _start();
  }

  @override
  void didUpdateWidget(LinkedEarth oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.radius != widget.radius || oldWidget.center != widget.center) {
      _links.clear();
      if (_shader != null) _paintGround();
    }
  }

  @visibleForTesting
  Future<void> load() async {
    ui.Image? day, night;
    try {
      final program = await ui.FragmentProgram.fromAsset('shaders/earth.frag');
      day = await _decode('assets/globe/day.webp');
      night = await _decode('assets/globe/night_clouds.webp');
      if (!mounted || _shader != null) {
        day.dispose();
        night.dispose();
        return;
      }
      _day = day;
      _night = night;
      _shader = program.fragmentShader();
      _start();
    } catch (e) {
      // Carte graphique trop ancienne : le ciel seul, et les mots.
      debugPrint('Terre de connexion indisponible: $e');
      day?.dispose();
      night?.dispose();
    }
  }

  static Future<ui.Image> _decode(String asset) async {
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  void _start() {
    if (_shader == null) return;
    if (_still) {
      _ticker.stop();
      showAt(lead + 3); // un bel instant : la rencontre est faite
    } else if (!_ticker.isActive) {
      _last = null;
      _ticker.start();
    }
  }

  /// Fige l'image à cet instant (mouvement réduit, captures).
  @visibleForTesting
  void showAt(double seconds) {
    _t = seconds;
    _spun = _tired ? _spun : seconds * _degPerSecond;
    _paintGround();
    _lights.ping();
  }

  void _tick(Duration now) {
    final last = _last;
    _last = now;
    final dt = last == null
        ? 0.0
        : math.min((now - last).inMicroseconds / 1e6, 0.05);
    _t += dt;
    if (!_tired) _spun += dt * _degPerSecond;
    // La Terre : 30 images par seconde suffisent, elle tourne lentement.
    if (_drawn < 0 || (!_tired && _t - _drawn >= 0.030)) _paintGround();
    _lights.ping();
  }

  void _watch(List<ui.FrameTiming> timings) {
    if (!_ticker.isActive || _tired) return;
    for (final f in timings) {
      noteRaster(f.rasterDuration);
    }
  }

  @visibleForTesting
  void noteRaster(Duration d) {
    _raster.add(d.inMicroseconds);
    if (_raster.length < 45) return;
    _raster.sort();
    _tired = _raster[22] > _slow.inMicroseconds;
    _raster.clear();
  }

  /// Dessine la Terre dans une image, que chaque trame recopie.
  void _paintGround() {
    final shader = _shader, r = widget.radius;
    if (shader == null || r <= 0) return;
    _drawn = _t;
    final side = r * _Sky.frame * 2;
    final px = math.min(1080, (side * math.min(_ratio, 2.5) * 0.85).round());
    const rad = math.pi / 180;
    // Le soleil se lève en haut à droite ; en bas à gauche, la nuit.
    const sun = (0.70, 0.52, 0.49);
    var i = 0;
    for (final v in [
      px * 1.0, px * 1.0, px / 2, px / 2, px / 2 / _Sky.frame, //
      _lon % 360 * rad, _lat * rad, sun.$1, sun.$2, sun.$3,
      _spun * 0.0004 % 1, 1.0,
    ]) {
      shader.setFloat(i++, v);
    }
    shader
      ..setImageSampler(0, _day!, filterQuality: FilterQuality.low)
      ..setImageSampler(1, _night!, filterQuality: FilterQuality.low);
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawRect(Rect.fromLTWH(0, 0, px * 1.0, px * 1.0),
        Paint()..shader = shader);
    final picture = recorder.endRecording();
    final old = _image;
    _image = picture.toImageSync(px, px);
    picture.dispose();
    old?.dispose();
    _ground.ping();
  }

  // ---------- Les rencontres ----------

  Offset _onScreen((double, double, double) p) =>
      widget.center + Offset(p.$1, -p.$2) * widget.radius;

  /// La rencontre numéro [n] : deux lieux bien visibles pendant toute sa
  /// durée, assez loin l'un de l'autre, jamais ceux d'avant.
  EarthLink? link(int n) => _links.putIfAbsent(n, () {
        final rnd = math.Random(n * 7919 + 5);
        final before = n > 0 ? _links[n - 1] : null;
        final ahead = _tired || _still ? 0.0 : cycle * _degPerSecond;
        final views = [GlobeView(_lat, _lon), GlobeView(_lat, _lon - ahead)];
        final reach = widget.center.dx - 34;
        final seen = [
          for (final p in _places)
            if (p != before?.a &&
                p != before?.b &&
                views.every((v) {
                  final q = v.project(p);
                  return q.$3 > 0.42 &&
                      q.$1.abs() * widget.radius < reach &&
                      q.$2 > -0.52 &&
                      q.$2 < 0.8;
                }))
              p,
        ];
        final pairs = <(EarthPoint, EarthPoint)>[];
        for (final a in seen) {
          for (final b in seen) {
            final d = (_onScreen(views[0].project(a)) -
                        _onScreen(views[0].project(b)))
                    .distance /
                widget.radius;
            if (a != b && d > 0.6 && d < 1.35) pairs.add((a, b));
          }
        }
        if (pairs.isEmpty) return null;
        final (a, b) = pairs[rnd.nextInt(pairs.length)];
        final f = n * 2 % _faces.length;
        return (a: a, b: b, from: _faces[f], to: _faces[f + 1]);
      });

  /// Rencontre en cours et temps écoulé depuis son début.
  (EarthLink, double)? get _now {
    final t = _t - lead;
    if (t < 0 || _shader == null) return null;
    final n = t ~/ cycle;
    final l = link(n);
    return l == null ? null : (l, t - n * cycle);
  }

  static double _ease(double t, double from, double to, [Curve c = Curves.easeOutCubic]) =>
      c.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  /// Ce que montre une rencontre à l'instant [t] : les deux visages, le fil.
  static ({double a, double b, double thread, double alpha}) beat(double t) => (
        a: _ease(t, 0, 0.55, Curves.easeOutBack),
        b: _ease(t, 1.65, 2.2, Curves.easeOutBack),
        thread: _ease(t, 0.4, 1.75, Curves.easeInOutCubic),
        alpha: 1 - _ease(t, cycle - 0.6, cycle - 0.05),
      );

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_watch);
    _ticker.dispose();
    _shader?.dispose();
    for (final i in [_day, _night, _image]) {
      i?.dispose();
    }
    _lights.dispose();
    _ground.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = (widget.radius * 0.27).clamp(38.0, 64.0);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Stack(fit: StackFit.expand, children: [
          const RepaintBoundary(child: CustomPaint(painter: _Sky())),
          RepaintBoundary(child: CustomPaint(painter: _GroundPainter(this))),
          RepaintBoundary(
            child: Stack(fit: StackFit.expand, children: [
              CustomPaint(painter: _ThreadPainter(this)),
              AnimatedBuilder(
                animation: _lights,
                builder: (context, _) {
                  final now = _now;
                  if (now == null) return const SizedBox();
                  final (l, t) = now;
                  final b = beat(t);
                  return Stack(clipBehavior: Clip.none, children: [
                    _face(l.a, l.from, size, b.a, b.alpha),
                    _face(l.b, l.to, size, b.b, b.alpha),
                  ]);
                },
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _face(EarthPoint at, Avatar who, double size, double pop, double alpha) {
    final p = _onScreen(_view.project(at));
    return Transform.translate(
      offset: p - Offset(size / 2, size / 2),
      child: Transform.scale(
        alignment: Alignment.topLeft,
        origin: Offset(size / 2, size / 2),
        scale: math.max(0.001, pop * (0.85 + 0.15 * alpha)),
        child: Opacity(
          opacity: (pop.clamp(0.0, 1.0) * alpha).clamp(0.0, 1.0),
          child: Container(
            width: size,
            height: size,
            padding: const EdgeInsets.all(2.5),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                    color: Color(0x73040818),
                    blurRadius: 14,
                    offset: Offset(0, 5)),
              ],
            ),
            child: AvatarView(avatar: who, size: size - 5),
          ),
        ),
      ),
    );
  }
}

class _Ping extends ChangeNotifier {
  void ping() => notifyListeners();
}

/// Le ciel : une nuit bleue et quelques étoiles, dessinées une seule fois.
class _Sky extends CustomPainter {
  const _Sky();

  /// Demi-côté du cadre de la Terre, en rayons : la place du halo.
  static const frame = 1.28;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.linear(
              Offset(size.width, 0), Offset(size.width * 0.2, size.height), const [
            Color(0xFF16224F), Color(0xFF0A1030), Color(0xFF060918), //
          ], const [0, 0.45, 1]));
    final rnd = math.Random(11);
    final dot = Paint();
    for (var i = 0; i < 90; i++) {
      final far = rnd.nextDouble();
      dot.color = Colors.white.withValues(alpha: 0.12 + 0.6 * far * far * far);
      canvas.drawCircle(
          Offset(rnd.nextDouble() * size.width,
              math.pow(rnd.nextDouble(), 1.4) * size.height * 0.9),
          0.5 + 0.8 * far * far,
          dot);
    }
  }

  @override
  bool shouldRepaint(_Sky old) => false;
}

class _GroundPainter extends CustomPainter {
  final LinkedEarthState s;
  _GroundPainter(this.s) : super(repaint: Listenable.merge([s._ground, s._lights]));

  @override
  void paint(Canvas canvas, Size size) {
    final image = s._image;
    if (image == null) return;
    final e = s._enter;
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width * 1.0, image.height * 1.0),
      Rect.fromCircle(
          center: s.widget.center + Offset(0, 26 * (1 - e)),
          radius: s.widget.radius * _Sky.frame * (0.92 + 0.08 * e)),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(0, 0, 0, e),
    );
  }

  @override
  bool shouldRepaint(_GroundPainter old) => true;
}

/// Le fil d'or, la lumière qui le parcourt et l'onde de l'arrivée.
class _ThreadPainter extends CustomPainter {
  final LinkedEarthState s;
  _ThreadPainter(this.s) : super(repaint: s._lights);

  static const _gold = Color(0xFFFFCE6B);

  @override
  void paint(Canvas canvas, Size size) {
    final now = s._now;
    if (now == null) return;
    final (l, t) = now;
    final b = LinkedEarthState.beat(t);
    final view = s._view;
    final path = flightPath(l.a, l.b, steps: 40);
    if (path.isEmpty) return;
    Offset at(double k) {
      final f = k * (path.length - 1), i = f.floor();
      final p = s._onScreen(view.project(path[i].$1, path[i].$2));
      if (i + 1 >= path.length) return p;
      return Offset.lerp(
          p, s._onScreen(view.project(path[i + 1].$1, path[i + 1].$2)), f - i)!;
    }

    if (b.thread > 0) {
      final thread = Path()..moveTo(at(0).dx, at(0).dy);
      for (var i = 1; i <= 40; i++) {
        final p = at(b.thread * i / 40);
        thread.lineTo(p.dx, p.dy);
      }
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(
          thread,
          line
            ..strokeWidth = 7
            ..color = _gold.withValues(alpha: 0.20 * b.alpha));
      canvas.drawPath(
          thread,
          line
            ..strokeWidth = 2.2
            ..color = _gold.withValues(alpha: 0.95 * b.alpha));
      if (b.thread < 1) {
        final head = at(b.thread);
        final glow = Paint()..color = _gold.withValues(alpha: 0.35);
        canvas.drawCircle(head, 9, glow);
        canvas.drawCircle(head, 3.4, glow..color = Colors.white);
      }
    }
    // Ils se sont trouvés : une onde part de chacun.
    for (final (k, delay) in const [(1.0, 0.0), (0.0, 0.18)]) {
      final w = ((t - 1.8 - delay) / 1.3).clamp(0.0, 1.0);
      if (w <= 0 || w >= 1) continue;
      canvas.drawCircle(
          at(k),
          s.widget.radius * (0.13 + 0.17 * Curves.easeOut.transform(w)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4 * (1 - w) + 0.4
            ..color = _gold.withValues(alpha: 0.85 * (1 - w)));
    }
  }

  @override
  bool shouldRepaint(_ThreadPainter old) => true;
}
