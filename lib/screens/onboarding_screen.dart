import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../services/analytics_service.dart';
import '../services/presence_service.dart';
import '../theme/app_theme.dart';
import '../widgets/onboarding/cloud.dart';
import '../widgets/onboarding/scenes.dart';
import '../widgets/onboarding/world.dart';

/// Une étape : ses textes, son ciel, la forme du nuage et sa couleur.
enum _Step {
  reminders(1, 'sky1', CloudShape.ring, Color(0xFFFFD48A)),
  twins(2, 'sky2', CloudShape.globe, Color(0xFF8DF5E2)),
  words(3, 'sky3', CloudShape.fountain, Color(0xFFFFC2D2)),
  everywhere(5, 'sky4', CloudShape.orbits, Color(0xFFFFD79A)),
  sky(4, 'sky5', CloudShape.heart, Color(0xFFFFD48A));

  const _Step(this.text, this.plate, this.cloud, this.color);
  final int text;
  final String plate;
  final CloudShape cloud;
  final Color color;
}

/// La présentation : un seul monde en 3D, traversé en glissant le doigt.
///
/// Le lac change d'heure, un nuage de lumière devient anneau, globe,
/// fontaine, orbites puis cœur, et chaque étape montre ce que fait l'app.
/// Tout s'arrête si l'appareil demande moins de mouvement.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  final _pages = PageController();
  final _images = WorldImages();

  /// Temps écoulé, en secondes : tout le monde animé en dépend.
  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker;

  late final List<_Step> _steps = [
    for (final s in _Step.values)
      if (s != _Step.everywhere || PresenceService.supported) s,
  ];
  late final _cloud = LightCloud([for (final s in _steps) s.cloud]);
  late final _frame = Listenable.merge([_time, _pages, _images]);

  /// Heure d'arrivée sur chaque page : son histoire recommence.
  late final _since = List<double>.filled(_steps.length, 0);
  int _page = 0;
  bool _still = false, _loading = false;

  @override
  void initState() {
    super.initState();
    AnalyticsService().logScreenView(screenName: 'OnboardingScreen');
    _ticker = createTicker((t) => _time.value = t.inMicroseconds / 1e6);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.of(context).disableAnimations;
    if (_still) {
      _ticker.stop();
      _time.value = 5.4; // un bel instant : cadeau ouvert, message écrit
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
    if (!_loading) {
      _loading = true;
      // La première page d'abord.
      final skies = [for (final s in _steps) s.plate];
      unawaited(_images.load(
          [skies.first, 'cake', 'lantern', ...skies.skip(1), 'gift'],
          sharpness: MediaQuery.devicePixelRatioOf(context)));
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _pages.dispose();
    _time.dispose();
    _images.dispose();
    super.dispose();
  }

  void _finish() => Navigator.of(context).pushReplacementNamed('/auth');

  void _next() => _still
      ? _pages.jumpToPage(_page + 1)
      : _pages.nextPage(
          duration: const Duration(milliseconds: 1100),
          curve: Curves.easeInOutCubic);

  void _arrive(int page) {
    if (!_still) {
      _since[page] = _time.value;
      HapticFeedback.selectionClick();
    }
    setState(() => _page = page);
  }

  double get _position =>
      _pages.hasClients && _pages.position.haveDimensions
          ? (_pages.page ?? _page.toDouble())
          : _page.toDouble();

  Color _tint() {
    final p = _position.clamp(0.0, _steps.length - 1.0), i = p.floor();
    return Color.lerp(_steps[i].color,
        _steps[math.min(i + 1, _steps.length - 1)].color, p - i)!;
  }

  Widget _scene(int i, double radius, {required bool over}) {
    final f = SceneFrame(
      time: _time.value,
      since: _still ? 5.4 : _time.value - _since[i],
      delta: i - _position,
      radius: radius,
      images: _images,
      over: over,
    );
    return switch (_steps[i]) {
      _Step.reminders => CakeScene(f),
      _Step.twins => GlobeScene(f),
      _Step.words => GiftScene(f),
      _Step.everywhere => EverywhereScene(f),
      _Step.sky => SkyScene(f),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final last = _page == _steps.length - 1;
    const white = TextStyle(color: Colors.white, fontWeight: FontWeight.w700);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Toujours la nuit ici, quel que soit le thème.
      value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: const Color(0xFF070B26),
        body: LayoutBuilder(builder: (context, box) {
          final pad = MediaQuery.paddingOf(context);
          // La scène en haut, les mots en bas.
          final textHeight = math.min(
              box.maxHeight * 0.5,
              116 + 150 * MediaQuery.textScalerOf(context).scale(1));
          final top = pad.top + kToolbarHeight;
          final sceneHeight = math.max(
              80.0, box.maxHeight - top - textHeight - pad.bottom - 24);
          final radius =
              math.min(box.maxWidth * 0.40, sceneHeight * 0.40);

          return Stack(children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: WorldPainter(
                    images: _images,
                    skies: [for (final s in _steps) s.plate],
                    page: () => _position,
                    time: () => _time.value,
                    repaint: _frame,
                  ),
                ),
              ),
            ),
            // Assombrit le bas : les mots se lisent toujours.
            const Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x40050818),
                        Color(0x00050818),
                        Color(0x00050818),
                        Color(0xB3050818),
                        Color(0xE6050818),
                      ],
                      stops: [0, 0.16, 0.48, 0.74, 1],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: top,
              height: sceneHeight,
              child: IgnorePointer(
                // Une illustration : ses textes gardent leur taille.
                child: ExcludeSemantics(
                    child: MediaQuery.withNoTextScaling(
                  child: AnimatedBuilder(
                    animation: _frame,
                    builder: (context, _) {
                      final p = _position;
                      _cloud.update(p, _time.value);
                      CustomPaint cloud(bool front) => CustomPaint(
                          painter: CloudPainter(_cloud,
                              front: front,
                              radius: (_) => radius,
                              color: _tint,
                              repaint: null));
                      return Stack(
                        clipBehavior: Clip.none,
                        fit: StackFit.expand,
                        children: [
                          cloud(false),
                          for (final over in const [false, true]) ...[
                            for (var i = 0; i < _steps.length; i++)
                              if ((i - p).abs() < 0.98)
                                _scene(i, radius, over: over),
                            if (!over) cloud(true),
                          ],
                        ],
                      );
                    },
                  ),
                )),
              ),
            ),
            Positioned.fill(
              child: PageView.builder(
                controller: _pages,
                itemCount: _steps.length,
                onPageChanged: _arrive,
                itemBuilder: (context, i) => Align(
                  alignment: Alignment.bottomCenter,
                  child: SizedBox(
                    height: textHeight - 96,
                    child: AnimatedBuilder(
                      animation: _pages,
                      builder: (context, _) => _Words(
                          step: _steps[i], delta: i - _position),
                    ),
                  ),
                ).withBottom(96 + pad.bottom + 24),
              ),
            ),
            Positioned(
              left: Space.page,
              right: Space.s,
              top: pad.top,
              height: kToolbarHeight,
              child: Row(children: [
                const AppLogo(size: 32),
                const SizedBox(width: Space.s),
                Expanded(
                  child: Text('B-Link',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: white.copyWith(fontSize: 17)),
                ),
                AnimatedOpacity(
                  opacity: last ? 0 : 1,
                  duration: const Duration(milliseconds: 200),
                  child: TextButton(
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    onPressed: last ? null : _finish,
                    child: Text(l10n.translate('skip')),
                  ),
                ),
              ]),
            ),
            Positioned(
              left: Space.page,
              right: Space.page,
              bottom: pad.bottom + 24,
              child: Column(children: [
                _Indicator(
                    controller: _pages, count: _steps.length, page: _page),
                const SizedBox(height: Space.xl),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: _GoldButton(
                      time: _time,
                      last: last,
                      label: l10n.translate(last ? 'getStarted' : 'next'),
                      onPressed: last ? _finish : _next,
                    ),
                  ),
                ),
              ]),
            ),
          ]);
        }),
      ),
    );
  }
}

extension on Widget {
  Widget withBottom(double v) =>
      Padding(padding: EdgeInsets.only(bottom: v), child: this);
}

/// Titre et texte d'une étape, avec une parallaxe entre les deux.
class _Words extends StatelessWidget {
  final _Step step;
  final double delta;
  const _Words({required this.step, required this.delta});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final away = delta.abs().clamp(0.0, 1.0);
    final w = MediaQuery.sizeOf(context).width;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: Space.page),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(children: [
            Transform.translate(
              offset: Offset(-delta * w * 0.30, 0),
              child: Opacity(
                opacity: (1 - away * 1.7).clamp(0.0, 1.0),
                child: Text(
                  l10n.translate('onboarding${step.text}Title'),
                  textAlign: TextAlign.center,
                  style: t.headlineLarge?.copyWith(
                      color: Colors.white,
                      fontSize: 31,
                      height: 1.14,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      shadows: const [
                        Shadow(color: Color(0x99050818), blurRadius: 24)
                      ]),
                ),
              ),
            ),
            const SizedBox(height: Space.m),
            Transform.translate(
              offset: Offset(delta * w * 0.25, 0),
              child: Opacity(
                opacity: (1 - away * 2.2).clamp(0.0, 1.0),
                child: Text(
                  l10n.translate('onboarding${step.text}Body'),
                  textAlign: TextAlign.center,
                  style: t.bodyLarge?.copyWith(
                      color: const Color(0xE6FFFFFF), height: 1.45),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Bouton doré, parcouru d'un reflet.
class _GoldButton extends StatelessWidget {
  final ValueNotifier<double> time;
  final bool last;
  final String label;
  final VoidCallback onPressed;
  const _GoldButton(
      {required this.time,
      required this.last,
      required this.label,
      required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Radii.control + 4);
    return AnimatedBuilder(
      animation: time,
      builder: (context, child) {
        final glow = 0.5 + 0.5 * math.sin(time.value * 1.8);
        final sweep = (time.value / 3.6) % 1.0 * 5 - 2;
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment(sweep - 1.2, -0.6),
              end: Alignment(sweep + 1.2, 0.6),
              colors: const [
                Color(0xFFF1D58C), Color(0xFFFFF6DC), Color(0xFFEBC66E), //
              ],
            ),
            boxShadow: [
              BoxShadow(
                  color: const Color(0xFFFFCB66)
                      .withValues(alpha: 0.22 + 0.20 * glow),
                  blurRadius: 22 + 14 * glow,
                  offset: const Offset(0, 6)),
            ],
          ),
          child: child,
        );
      },
      child: SizedBox(
        width: double.infinity,
        height: 56,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            foregroundColor: Brand.ink,
            shape: RoundedRectangleBorder(borderRadius: radius),
          ),
          onPressed: onPressed,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Row(
              key: ValueKey(last),
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 16.5, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: Space.s),
                Icon(
                    last
                        ? Icons.celebration_outlined
                        : Icons.arrow_forward_rounded,
                    size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Points de pagination : le point actif s'étire et suit le doigt.
class _Indicator extends StatelessWidget {
  final PageController controller;
  final int count;
  final int page;
  const _Indicator(
      {required this.controller, required this.count, required this.page});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final p = controller.hasClients && controller.position.haveDimensions
            ? (controller.page ?? page.toDouble())
            : page.toDouble();
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < count; i++)
              Builder(builder: (context) {
                final a = (1 - (p - i).abs()).clamp(0.0, 1.0);
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: 7 + 21 * a,
                  height: 7,
                  decoration: BoxDecoration(
                    color: Color.lerp(
                        const Color(0x59FFFFFF), const Color(0xFFFFE2A0), a),
                    borderRadius: BorderRadius.circular(4),
                  ),
                );
              }),
          ],
        );
      },
    );
  }
}

/// Icône de l'application, arrondie.
class AppLogo extends StatelessWidget {
  final double size;
  const AppLogo({super.key, this.size = 72});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.26),
      child: Image.asset(
        'assets/icon/app_icon.png',
        width: size,
        height: size,
        cacheWidth: (size * 3).round(),
        fit: BoxFit.cover,
      ),
    );
  }
}
