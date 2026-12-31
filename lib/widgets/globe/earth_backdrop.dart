import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// La Terre en fond d'écran, en thème sombre : elle tourne lentement en bas à
/// droite, derrière le contenu. Décor pur : ignoré des lecteurs d'écran, ne
/// reçoit aucun appui.
///
/// Tous les écrans montrent la même image, calculée une seule fois par
/// [EarthEngine] : la Terre ne saute pas d'une page à l'autre.
class EarthBackdrop extends StatefulWidget {
  const EarthBackdrop({super.key, this.engine});

  /// Remplaçable dans les tests.
  final EarthEngine? engine;

  /// Côté du carré qui contient la Terre, et où il se place.
  static Rect frameFor(Size screen) {
    final small = screen.shortestSide <= 640;
    final w = small
        ? screen.shortestSide * 1.5
        : math.min(screen.shortestSide * 1.18, 1180.0);
    final (dx, dy) = small ? (0.30, 0.22) : (0.28, 0.38);
    return Rect.fromLTWH(
        screen.width - w + w * dx, screen.height - w + w * dy, w, w);
  }

  static double opacityFor(Size screen) =>
      screen.shortestSide <= 640 ? 0.7 : 0.88;

  @override
  State<EarthBackdrop> createState() => _EarthBackdropState();
}

class _EarthBackdropState extends State<EarthBackdrop> {
  late final _engine = widget.engine ?? EarthEngine.instance;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _engine.watch(
      this,
      // Page recouverte par une autre : plus rien à calculer pour elle.
      active: TickerMode.valuesOf(context).enabled,
      still: MediaQuery.disableAnimationsOf(context),
      side: EarthBackdrop.frameFor(MediaQuery.sizeOf(context)).width,
      pixelRatio: MediaQuery.devicePixelRatioOf(context),
      refreshRate: View.of(context).display.refreshRate,
    );
  }

  @override
  void dispose() {
    _engine.unwatch(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ExcludeSemantics(
          child: RepaintBoundary(
            child: CustomPaint(
                size: Size.infinite, painter: _EarthPainter(_engine)),
          ),
        ),
      );
}

class _EarthPainter extends CustomPainter {
  final EarthEngine engine;
  _EarthPainter(this.engine) : super(repaint: engine);

  @override
  void paint(Canvas canvas, Size size) {
    final image = engine.image;
    if (image == null) return;
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      EarthBackdrop.frameFor(size),
      Paint()
        ..filterQuality = FilterQuality.low
        ..color = Color.fromRGBO(
            0, 0, 0, EarthBackdrop.opacityFor(size) * engine.fade),
    );
  }

  @override
  bool shouldRepaint(_EarthPainter old) => old.engine != engine;
}

/// Dessine la Terre dans une petite image, 30 fois par seconde au plus, et
/// seulement tant qu'un écran sombre est visible. Si le téléphone peine, elle
/// s'immobilise : le décor ne ralentit jamais l'app.
class EarthEngine extends ChangeNotifier {
  EarthEngine({DateTime Function()? now}) : _now = now ?? DateTime.now;

  static final instance = EarthEngine();

  /// Un tour complet en quatre minutes.
  static const omega = 2 * math.pi / 240;
  static const _fadeSeconds = 1.6;

  /// Au-delà, dessiner une image prend trop de temps.
  static const slowFrame = Duration(milliseconds: 16);

  final DateTime Function() _now;
  final _watchers = <Object, bool>{};

  ui.FragmentShader? _shader;
  ui.Image? _day, _night, _image;
  ui.Image? get image => _image;

  double _fade = 0;
  double get fade => Curves.easeOut.transform(_fade);

  bool _still = false, _tired = false, _loading = false, _failed = false;
  double _side = 0, _ratio = 1, _hz = 60;
  double _spin = 0;
  Duration? _last;
  Timer? _timer;
  int? _frame;
  final _raster = <int>[];
  bool _timed = false;

  @visibleForTesting
  bool get running => _timer != null || _frame != null;

  void watch(Object who,
      {required bool active,
      required bool still,
      required double side,
      required double pixelRatio,
      required double refreshRate}) {
    final resized = side != _side || pixelRatio != _ratio;
    _watchers[who] = active;
    _still = still;
    _side = side;
    _ratio = pixelRatio;
    _hz = refreshRate >= 20 ? refreshRate : 60;
    if (_shader == null) {
      // Après l'affichage de la page, jamais avant.
      if (!_loading && !_failed) {
        _loading = true;
        _timer = Timer(const Duration(milliseconds: 600), () {
          _timer = null;
          load();
        });
      }
      return;
    }
    if (resized && _side > 0) _draw();
    _update();
  }

  void unwatch(Object who) {
    _watchers.remove(who);
    if (_watchers.isEmpty) {
      _release();
    } else {
      _update();
    }
  }

  /// Prépare la Terre. Une carte graphique trop ancienne : pas de Terre, et
  /// rien à signaler.
  @visibleForTesting
  Future<void> load() async {
    _timer?.cancel();
    _timer = null;
    _loading = true;
    ui.Image? day, night;
    try {
      final program =
          await ui.FragmentProgram.fromAsset('shaders/earth_backdrop.frag');
      day = await _decode('assets/globe/day.webp', 1024);
      night = await _decode('assets/globe/night_clouds.webp', 1024);
      if (_watchers.isEmpty) {
        day.dispose();
        night.dispose();
        return;
      }
      _day = day;
      _night = night;
      _shader = program.fragmentShader();
      _spin = startSpin(_now());
      _fade = _still ? 1 : 0;
      _draw();
      _update();
    } catch (e) {
      debugPrint('Terre de fond indisponible: $e');
      _failed = true;
      day?.dispose();
      night?.dispose();
    } finally {
      _loading = false;
    }
  }

  /// Termine le fondu, pour les captures et les tests.
  @visibleForTesting
  void showNow() {
    _fade = 1;
    _draw();
  }

  static Future<ui.Image> _decode(String asset, int width) async {
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(),
        targetWidth: width);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  // ---------- Cadence ----------

  void _update() {
    final go = _shader != null &&
        !_still &&
        !_tired &&
        _watchers.values.contains(true);
    if (!go) return _stop();
    if (!_timed) {
      _timed = true;
      SchedulerBinding.instance.addTimingsCallback(_watchSpeed);
    }
    if (!running) {
      _last = null;
      _next();
    }
  }

  void _next() {
    final every = math.max(1, (_hz / 30).round());
    final wait = (every - 0.5) * 1000 / _hz - 2;
    // Entre deux images, le téléphone n'est pas réveillé.
    _timer = Timer(Duration(microseconds: (wait * 1000).round()), () {
      _timer = null;
      _frame = SchedulerBinding.instance.scheduleFrameCallback((now) {
        _frame = null;
        _advance(now, every);
        _next();
      });
    });
  }

  void _advance(Duration now, int every) {
    final step = every / _hz;
    final last = _last;
    // Au plus deux images d'un coup : rien ne saute après une pause.
    final dt = last == null
        ? step
        : math.min((now - last).inMicroseconds / 1e6, 2 * step);
    _last = now;
    _spin += omega * dt;
    _fade = math.min(1, _fade + dt / _fadeSeconds);
    _draw();
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
    if (_frame != null) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(_frame!);
      _frame = null;
    }
    if (_timed) {
      _timed = false;
      SchedulerBinding.instance.removeTimingsCallback(_watchSpeed);
    }
    _raster.clear();
  }

  void _watchSpeed(List<ui.FrameTiming> timings) {
    for (final t in timings) {
      noteRaster(t.rasterDuration);
    }
  }

  /// Une fenêtre de 60 images, en majorité trop lentes : la Terre s'arrête
  /// de tourner, pour de bon.
  @visibleForTesting
  void noteRaster(Duration d) {
    _raster.add(d.inMicroseconds);
    if (_raster.length < 60) return;
    _raster.sort();
    final median = _raster[30];
    _raster.clear();
    if (median <= slowFrame.inMicroseconds) return;
    _tired = true;
    _fade = 1;
    _stop();
    notifyListeners();
  }

  void _release() {
    _stop();
    for (final i in [_day, _night, _image]) {
      i?.dispose();
    }
    _shader?.dispose();
    _shader = null;
    _day = _night = _image = null;
    _fade = 0;
    _loading = false;
  }

  // ---------- Image ----------

  void _draw() {
    final shader = _shader;
    if (shader == null || _side <= 0) return;
    // Un fond n'a pas besoin de toute la finesse de l'écran.
    final px = math.max(1, (_side * math.min(_ratio, 2.0) * 0.75).round());
    final m = _axes(_spin);
    var i = 0;
    for (final v in [
      px.toDouble(), px.toDouble(), 2.4 / px, //
      m[0], m[3], m[6], m[1], m[4], m[7], m[2], m[5], m[8],
      ..._sun(_now()),
    ]) {
      shader.setFloat(i++, v);
    }
    shader
      ..setImageSampler(0, _day!, filterQuality: FilterQuality.low)
      ..setImageSampler(1, _night!, filterQuality: FilterQuality.low);
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawRect(
        Rect.fromLTWH(0, 0, px.toDouble(), px.toDouble()),
        Paint()..shader = shader);
    final picture = recorder.endRecording();
    final old = _image;
    _image = picture.toImageSync(px, px);
    picture.dispose();
    old?.dispose();
    notifyListeners();
  }

  // ---------- Astronomie ----------

  /// Le point de la Terre qui a le soleil au zénith, en radians.
  static ({double lat, double lon}) subsolar(DateTime date) {
    final t = date.toUtc();
    final day = t.difference(DateTime.utc(t.year)).inDays + 1;
    final hour = t.hour + t.minute / 60 + t.second / 3600;
    return (
      lat: -23.44 * math.cos(2 * math.pi / 365 * (day + 10)) * math.pi / 180,
      lon: (12 - hour) * 15 * math.pi / 180,
    );
  }

  /// Le soleil vient de la gauche et un peu de derrière : on voit surtout la
  /// nuit et ses villes, avec un mince croissant de jour.
  static List<double> _sun(DateTime date) {
    final x = -0.9, y = 0.18 + math.sin(subsolar(date).lat) * 0.6, z = -0.12;
    final l = math.sqrt(x * x + y * y + z * z);
    return [x / l, y / l, z / l];
  }

  /// Inclinaison de la Terre : rotX(14°) · rotZ(−18°), par lignes.
  static final List<double> _base = () {
    const a = 14 * math.pi / 180, b = -18 * math.pi / 180;
    final ca = math.cos(a), sa = math.sin(a);
    final cb = math.cos(b), sb = math.sin(b);
    return [cb, -sb, 0.0, ca * sb, ca * cb, -sa, sa * sb, sa * cb, ca];
  }();

  /// Angle de départ : l'endroit où il est midi est sous le soleil.
  @visibleForTesting
  static double startSpin(DateTime date) {
    final s = _sun(date);
    final b = _base;
    final x = b[0] * s[0] + b[3] * s[1] + b[6] * s[2];
    final z = b[2] * s[0] + b[5] * s[1] + b[8] * s[2];
    return math.atan2(x, z) - subsolar(date).lon;
  }

  /// Repère Terre → vue : base · rotY([spin]), par lignes.
  static List<double> _axes(double spin) {
    final c = math.cos(spin), s = math.sin(spin);
    final b = _base;
    return [
      for (var r = 0; r < 9; r += 3) ...[
        b[r] * c - b[r + 2] * s,
        b[r + 1],
        b[r] * s + b[r + 2] * c,
      ],
    ];
  }

  /// Longitude (en radians) placée face au soleil pour cet angle, pour les
  /// tests.
  @visibleForTesting
  static double noonLongitude(double spin, DateTime date) {
    final m = _axes(spin), s = _sun(date);
    final x = m[0] * s[0] + m[3] * s[1] + m[6] * s[2];
    final z = m[2] * s[0] + m[5] * s[1] + m[8] * s[2];
    return math.atan2(x, z);
  }
}
