import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../onboarding/globe_points.dart';
import 'globe_math.dart';

/// Un repère posé sur le globe.
class GlobeSpot {
  /// Identifiant stable (code du pays).
  final String id;
  final EarthPoint at;

  /// Lu par les lecteurs d'écran.
  final String label;

  /// Les repères les plus importants gardent leur place quand ça se serre.
  final int weight;

  /// Le visage, dans un carré de [LiveGlobe.markerSize].
  final Widget child;

  const GlobeSpot({
    required this.id,
    required this.at,
    required this.label,
    required this.child,
    this.weight = 1,
  });
}

/// La Terre, vivante : elle tourne seule, se fait tourner du doigt (avec
/// élan), s'agrandit à deux doigts, et porte des repères reliés à [home].
///
/// Le jour et la nuit sont ceux de l'instant présent.
class LiveGlobe extends StatefulWidget {
  final List<GlobeSpot> spots;

  /// D'où partent les traits de lumière.
  final EarthPoint? home;

  /// Repère choisi : le globe vole jusqu'à lui.
  final String? selected;
  final ValueChanged<String?> onSelect;

  /// Endroit à montrer quand rien n'est choisi (pays ou continent filtré).
  final EarthPoint? focus;

  /// Heure fixe, pour les tests.
  final DateTime? now;

  const LiveGlobe({
    super.key,
    required this.spots,
    required this.onSelect,
    this.home,
    this.selected,
    this.focus,
    this.now,
  });

  static const double markerSize = 56;

  @override
  State<LiveGlobe> createState() => _LiveGlobeState();
}

class _LiveGlobeState extends State<LiveGlobe>
    with SingleTickerProviderStateMixin {
  static ui.FragmentProgram? _program;

  static const _start = (lat: 14.0, lon: 8.0);

  late final Ticker _ticker = createTicker(_tick);
  final _frame = _Frame();
  final _marks = <String, _Mark>{};
  ui.FragmentShader? _shader;
  ui.Image? _day, _night;
  ScrollPosition? _scroll;
  bool _calm = false;

  Duration _last = Duration.zero;
  double _time = 0;
  double _lat = 0, _lon = 0, _zoom = 1;
  double _vLat = 0, _vLon = 0;
  double _idle = 10;
  double _zoomStart = 1;
  bool _held = false;
  _Flight? _flight;
  Size _size = Size.zero;
  Map<String, List<(EarthPoint, double)>> _paths = {};

  @override
  void initState() {
    super.initState();
    final to = widget.focus ?? widget.home ?? _start;
    // Arrivée : la Terre approche en tournant jusqu'à chez soi.
    _lat = 0;
    _lon = to.lon - 120;
    _zoom = 0.72;
    _flight = _Flight(_lat, _lon, _zoom, _tilt(to.lat), to.lon, 1, 2.4);
    _makePaths();
    _load();
  }

  /// On ne se penche pas tout à fait jusqu'au point visé : la Terre reste
  /// lisible, le nord en haut.
  static double _tilt(double lat) => (lat * 0.8).clamp(-62.0, 62.0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _calm = MediaQuery.disableAnimationsOf(context);
    _scroll?.removeListener(_onScroll);
    _scroll = Scrollable.maybeOf(context)?.position;
    _scroll?.addListener(_onScroll);
    _wake();
  }

  /// Hors de l'écran, plus rien ne tourne : la batterie est épargnée.
  bool get _away {
    final s = _scroll;
    return s != null && s.hasPixels && s.pixels > _size.height + 160;
  }

  void _onScroll() {
    if (_away == _ticker.isActive) _away ? _ticker.stop() : _wake();
  }

  void _wake() {
    if (_ticker.isActive || _away) return;
    _last = Duration.zero;
    _ticker.start();
  }

  @override
  void didUpdateWidget(LiveGlobe old) {
    super.didUpdateWidget(old);
    _makePaths();
    final ids = {for (final s in widget.spots) s.id};
    _marks.removeWhere((id, _) => !ids.contains(id));
    if (widget.selected != old.selected || widget.focus != old.focus) {
      final chosen = widget.spots.where((s) => s.id == widget.selected);
      if (chosen.isNotEmpty) {
        _flyTo(chosen.first.at, math.max(_zoom, 1.38));
      } else if (widget.focus != null) {
        _flyTo(widget.focus!, 1.35);
      } else if (widget.focus != old.focus) {
        _flyTo(widget.home ?? _start, 1);
      } else {
        _flyTo((lat: _lat / 0.8, lon: _lon), 1);
      }
    }
    _wake();
  }

  void _makePaths() {
    final home = widget.home;
    _paths = {
      if (home != null)
        for (final s in widget.spots.take(30)) s.id: flightPath(home, s.at),
    };
  }

  void _flyTo(EarthPoint p, double zoom) {
    final dLon = shortLon(p.lon - _lon);
    final far = (dLon.abs() + (p.lat - _lat).abs()) / 180;
    _vLat = _vLon = 0;
    _flight = _Flight(_lat, _lon, _zoom, _tilt(p.lat), _lon + dLon, zoom,
        0.9 + 0.8 * far.clamp(0.0, 1.0));
    _wake();
  }

  Future<void> _load() async {
    try {
      final program = _program ??=
          await ui.FragmentProgram.fromAsset('shaders/earth.frag');
      final images = await Future.wait([
        _image('assets/globe/day.webp'),
        _image('assets/globe/night_clouds.webp'),
      ]);
      if (!mounted) {
        for (final i in images) {
          i.dispose();
        }
        return;
      }
      setState(() {
        _day = images[0];
        _night = images[1];
        _shader = program.fragmentShader();
      });
    } catch (e) {
      // Carte graphique trop ancienne : le globe reste dessiné en points.
      debugPrint('Globe simplifié: $e');
    }
  }

  static Future<ui.Image> _image(String asset) async {
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  @override
  void dispose() {
    _scroll?.removeListener(_onScroll);
    _ticker.dispose();
    _shader?.dispose();
    _day?.dispose();
    _night?.dispose();
    _frame.dispose();
    super.dispose();
  }

  // ---------- Mouvement ----------

  void _tick(Duration now) {
    final dt = _last == Duration.zero
        ? 0.016
        : ((now - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = now;
    _time += dt;
    final flight = _flight;
    if (flight != null) {
      _calm ? flight.t = 1 : flight.t += dt / flight.seconds;
      final e = Curves.easeInOutCubic.transform(flight.t.clamp(0.0, 1.0));
      _lat = ui.lerpDouble(flight.lat0, flight.lat1, e)!;
      _lon = ui.lerpDouble(flight.lon0, flight.lon1, e)!;
      _zoom = ui.lerpDouble(flight.zoom0, flight.zoom1, e)!;
      if (flight.t >= 1) {
        _flight = null;
        _idle = 0;
      }
    } else if (!_held) {
      _idle += dt;
      _lon += _vLon * dt;
      _lat = (_lat + _vLat * dt).clamp(-75.0, 75.0);
      final slow = math.exp(-dt * 2.4);
      _vLon *= slow;
      _vLat *= slow;
      // Au repos, la Terre tourne toute seule, sauf si l'on regarde un lieu.
      if (!_calm && widget.selected == null && widget.focus == null) {
        _lon += 3.2 * dt * ((_idle - 2.5) / 2).clamp(0.0, 1.0);
      }
    }
    _place(dt);
    _frame.ping();
    // Sans animation : une fois en place, plus aucune image à calculer.
    final settled = _flight == null &&
        !_held &&
        _vLon.abs() + _vLat.abs() < 0.5 &&
        _marks.values.every((m) => (m.show - m.goal).abs() < 0.01);
    if (_calm && settled) _ticker.stop();
  }

  double get _radius => math.min(_size.width, _size.height) * 0.41 * _zoom;
  Offset get _center => _size.center(Offset.zero);
  GlobeView get _view => GlobeView(_lat, _lon);

  Offset _onScreen((double, double, double) p) =>
      _center + Offset(p.$1, -p.$2) * _radius;

  /// Place chaque visage. Quand deux se chevauchent, le plus important reste
  /// et l'autre devient un point lumineux, jusqu'à ce qu'on zoome.
  void _place(double dt) {
    if (_size.isEmpty) return;
    final view = _view;
    final order = [...widget.spots]..sort((a, b) {
        if (a.id == widget.selected) return -1;
        if (b.id == widget.selected) return 1;
        return b.weight.compareTo(a.weight);
      });
    final taken = <Offset>[];
    for (final s in order) {
      final m = _marks.putIfAbsent(s.id, _Mark.new);
      final ground = view.project(s.at);
      m
        ..z = ground.$3
        ..ground = _onScreen(ground)
        ..face = _onScreen(view.project(s.at, 1.13));
      final inside = m.face.dy > 34 &&
          m.face.dy < _size.height - 30 &&
          m.face.dx > 10 &&
          m.face.dx < _size.width - 10;
      final free = taken.every((o) => (o - m.face).distance > 42);
      final visible = m.z > 0.12 && inside && free;
      if (visible) taken.add(m.face);
      m.goal = visible ? 1 : 0;
      m.show = _calm
          ? m.goal
          : m.show + (m.goal - m.show) * (1 - math.exp(-dt * 9));
      final big = s.id == widget.selected ? 1.22 : 1.0;
      m.size += (big - m.size) * (_calm ? 1 : 1 - math.exp(-dt * 9));
    }
  }

  // ---------- Gestes ----------

  void _onStart(ScaleStartDetails d) {
    _held = true;
    _flight = null;
    _vLat = _vLon = 0;
    _zoomStart = _zoom;
  }

  void _onUpdate(ScaleUpdateDetails d) {
    final k = 180 / math.pi / _radius;
    _lon -= d.focalPointDelta.dx * k;
    _lat = (_lat + d.focalPointDelta.dy * k).clamp(-75.0, 75.0);
    if (d.pointerCount > 1) _zoom = (_zoomStart * d.scale).clamp(0.85, 2.6);
    _wake();
  }

  void _onEnd(ScaleEndDetails d) {
    _held = d.pointerCount > 0;
    if (_held) return;
    _idle = 0;
    final k = 180 / math.pi / _radius;
    final v = d.velocity.pixelsPerSecond;
    if (!_calm) {
      _vLon = (-v.dx * k).clamp(-420.0, 420.0);
      _vLat = (v.dy * k).clamp(-160.0, 160.0);
    }
    _wake();
  }

  void _onTap(TapUpDetails d) {
    String? best;
    var near = 34.0;
    for (final e in _marks.entries) {
      final m = e.value;
      if (m.z < 0.05) continue;
      final gap = math.min(
          (m.ground - d.localPosition).distance,
          m.goal == 1 ? (m.face - d.localPosition).distance : double.infinity);
      if (gap < near) {
        near = gap;
        best = e.key;
      }
    }
    if (best != null) HapticFeedback.selectionClick();
    if (best != widget.selected) widget.onSelect(best);
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(builder: (context, box) {
      final size = box.biggest;
      if (size != _size) {
        _size = size;
        _place(0);
      }
      return RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          _SpinRecognizer: GestureRecognizerFactoryWithHandlers<_SpinRecognizer>(
            _SpinRecognizer.new,
            (r) => r
              ..onStart = _onStart
              ..onUpdate = _onUpdate
              ..onEnd = _onEnd,
          ),
          TapGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
            TapGestureRecognizer.new,
            (r) => r.onTapUp = _onTap,
          ),
        },
        child: ClipRect(
          child: Stack(fit: StackFit.expand, children: [
            RepaintBoundary(
              child: CustomPaint(painter: _EarthPainter(this, dark)),
            ),
            CustomPaint(painter: _LightsPainter(this)),
            Flow(
              delegate: _FacesDelegate(this),
              children: [
                for (final s in widget.spots)
                  Semantics(
                    button: true,
                    selected: s.id == widget.selected,
                    label: s.label,
                    excludeSemantics: true,
                    onTap: () => widget.onSelect(s.id),
                    child: s.child,
                  ),
              ],
            ),
          ]),
        ),
      );
    });
  }
}

class _Frame extends ChangeNotifier {
  void ping() => notifyListeners();
}

class _Mark {
  double z = -1, show = 0, goal = 0, size = 1;
  Offset ground = Offset.zero, face = Offset.zero;
}

class _Flight {
  final double lat0, lon0, zoom0, lat1, lon1, zoom1, seconds;
  double t = 0;
  _Flight(this.lat0, this.lon0, this.zoom0, this.lat1, this.lon1, this.zoom1,
      this.seconds);
}

/// Tourner le globe sans bloquer la page : un geste vertical fait défiler
/// l'écran, un geste horizontal (ou à deux doigts) tourne la Terre.
class _SpinRecognizer extends ScaleGestureRecognizer {
  final _starts = <int, Offset>{};
  bool _won = false;

  double get _slop => super.gestureSettings?.touchSlop ?? kTouchSlop;

  @override
  DeviceGestureSettings? get gestureSettings =>
      DeviceGestureSettings(touchSlop: _slop * 0.55);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _starts[event.pointer] = event.position;
  }

  @override
  void handleEvent(PointerEvent event) {
    final start = _starts[event.pointer];
    if (!_won &&
        event is PointerMoveEvent &&
        start != null &&
        _starts.length == 1) {
      final d = event.position - start;
      // Geste surtout vertical : il appartient à la page.
      if (d.distance > _slop * 0.6 && d.dy.abs() > d.dx.abs()) {
        resolve(GestureDisposition.rejected);
        return;
      }
    }
    super.handleEvent(event);
  }

  @override
  void acceptGesture(int pointer) {
    _won = true;
    super.acceptGesture(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _starts.clear();
    _won = false;
    super.didStopTrackingLastPointer(pointer);
  }
}

class _EarthPainter extends CustomPainter {
  final _LiveGlobeState g;
  final bool dark;
  _EarthPainter(this.g, this.dark) : super(repaint: g._frame);

  @override
  void paint(Canvas canvas, Size size) {
    final shader = g._shader, center = g._center, radius = g._radius;
    if (radius <= 0) return;
    if (shader == null) return _dots(canvas, center, radius);
    final sun = g._view.project(sunPoint(g.widget.now ?? DateTime.now()));
    const rad = math.pi / 180;
    final values = [
      size.width, size.height, center.dx, center.dy, radius, //
      g._lon % 360 * rad, g._lat * rad, sun.$1, sun.$2, sun.$3,
      g._time * 0.0006 % 1, dark ? 1.0 : 0.0,
    ];
    for (var i = 0; i < values.length; i++) {
      shader.setFloat(i, values[i]);
    }
    shader
      ..setImageSampler(0, g._day!, filterQuality: FilterQuality.low)
      ..setImageSampler(1, g._night!, filterQuality: FilterQuality.low);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  /// Avant que les images soient prêtes, ou sans shader.
  void _dots(Canvas canvas, Offset center, double radius) {
    canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = ui.Gradient.radial(
              center - Offset(radius * 0.35, radius * 0.4),
              radius * 1.6,
              const [Color(0xFF3F74B8), Color(0xFF16305F), Color(0xFF0B1735)],
              const [0, 0.55, 1]));
    final view = g._view;
    final land = <Offset>[];
    for (var i = 0; i + 1 < globePoints.length; i += 2) {
      final p = view.project((
        lat: globePoints[i].toDouble(),
        lon: globePoints[i + 1].toDouble()
      ));
      if (p.$3 > 0) land.add(g._onScreen(p));
    }
    canvas.drawPoints(
        ui.PointMode.points,
        land,
        Paint()
          ..color = const Color(0xFFA9C8F0)
          ..strokeCap = StrokeCap.round
          ..strokeWidth = radius * 0.02);
  }

  @override
  bool shouldRepaint(_EarthPainter old) => true;
}

/// Traits de lumière, points des villes et tiges des visages.
class _LightsPainter extends CustomPainter {
  final _LiveGlobeState g;
  _LightsPainter(this.g) : super(repaint: g._frame);

  static const _gold = Color(0xFFFFCE6B);

  @override
  void paint(Canvas canvas, Size size) {
    final view = g._view;
    final line = Paint()..strokeCap = StrokeCap.round;
    var k = 0;
    for (final e in g._paths.entries) {
      final path = e.value, n = path.length - 1;
      final phase = g._calm ? -1.0 : (g._time * 0.34 + k++ * 0.37) % 1.5;
      final chosen = e.key == g.widget.selected;
      (double, double, double)? from;
      for (var i = 0; i <= n; i++) {
        final p = view.project(path[i].$1, path[i].$2);
        final a = from;
        from = p;
        if (a == null) continue;
        final z = (a.$3 + p.$3) / 2;
        final mx = (a.$1 + p.$1) / 2, my = (a.$2 + p.$2) / 2;
        // Caché derrière la Terre.
        if (z < 0 && mx * mx + my * my < 1) continue;
        // Une perle de lumière file de chez soi jusqu'à l'autre.
        final gap = phase - i / n;
        final comet = gap >= 0 && gap < 0.3 ? 1 - gap / 0.3 : 0.0;
        final alpha = (chosen ? 0.75 : 0.34) + 0.66 * comet * comet;
        line
          ..color = Color.lerp(_gold, Colors.white, comet * 0.6)!
              .withValues(alpha: alpha.clamp(0.0, 1.0))
          ..strokeWidth = 1.3 + 1.7 * comet + (chosen ? 0.5 : 0);
        canvas.drawLine(g._onScreen(a), g._onScreen(p), line);
      }
    }
    final glow = Paint();
    void dot(Offset at, double r, double alpha) {
      glow
        ..shader = null
        ..color = _gold.withValues(alpha: 0.28 * alpha);
      canvas.drawCircle(at, r * 2.4, glow);
      glow.color = Colors.white.withValues(alpha: alpha);
      canvas.drawCircle(at, r, glow);
    }

    for (final m in g._marks.values) {
      final alpha = (m.z * 6).clamp(0.0, 1.0);
      if (alpha <= 0) continue;
      if (m.show > 0.02) {
        line
          ..color = Colors.white.withValues(alpha: 0.75 * m.show * alpha)
          ..strokeWidth = 1.4;
        canvas.drawLine(m.ground, m.face, line);
      }
      dot(m.ground, 2.6, alpha);
    }
    // Chez soi : des ondes dorées.
    final home = g.widget.home;
    if (home == null) return;
    final p = view.project(home);
    final alpha = (p.$3 * 6).clamp(0.0, 1.0);
    if (alpha <= 0) return;
    final at = g._onScreen(p);
    for (var i = 0; i < 2; i++) {
      final t = g._calm ? 0.35 + 0.35 * i : (g._time * 0.4 + i * 0.5) % 1;
      canvas.drawCircle(
          at,
          5 + 22 * t,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8
            ..color = _gold.withValues(alpha: (1 - t) * 0.8 * alpha));
    }
    dot(at, 3.6, alpha);
  }

  @override
  bool shouldRepaint(_LightsPainter old) => true;
}

class _FacesDelegate extends FlowDelegate {
  final _LiveGlobeState g;
  _FacesDelegate(this.g)
      : spots = g.widget.spots,
        super(repaint: g._frame);
  final List<GlobeSpot> spots;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      const BoxConstraints.tightFor(
          width: LiveGlobe.markerSize, height: LiveGlobe.markerSize);

  @override
  void paintChildren(FlowPaintingContext context) {
    const half = LiveGlobe.markerSize / 2;
    final order = [
      for (var i = 0; i < context.childCount; i++)
        if (g._marks[spots[i].id] case final m? when m.show > 0.02) (i, m)
    ]..sort((a, b) => a.$2.z.compareTo(b.$2.z));
    for (final (i, m) in order) {
      // Plus petit vers le bord, comme s'il s'éloignait.
      final s = m.size * (0.72 + 0.28 * m.z.clamp(0.0, 1.0)) * (0.4 + 0.6 * m.show);
      context.paintChild(i,
          opacity: m.show.clamp(0.0, 1.0),
          transform: Matrix4.translationValues(
              m.face.dx - half * s, m.face.dy - half * s, 0)
            ..multiply(Matrix4.diagonal3Values(s, s, 1)));
    }
  }

  @override
  bool shouldRepaint(_FacesDelegate old) => true;
}
