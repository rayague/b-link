import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../services/analytics_service.dart';
import '../theme/app_theme.dart';
import '../utils/card_mood.dart';
import '../widgets/celebration/celebration_scene.dart';
import '../widgets/celebration/mood_palette.dart';

/// Célébration plein écran : souffler les bougies, puis la fête. Sert
/// d'aperçu avant d'envoyer une surprise, et fête l'utilisateur le jour de
/// son propre anniversaire ([actionLabel] : voir ses vœux).
class CelebrationScreen extends StatefulWidget {
  final String name;
  final String? message;
  final String? from;
  final CardMood mood;
  final String? actionLabel;
  final VoidCallback? onAction;

  const CelebrationScreen({
    super.key,
    required this.name,
    this.message,
    this.from,
    this.mood = CardMood.classic,
    this.actionLabel,
    this.onAction,
  });

  /// Ouverture en fondu : on entre dans la nuit.
  static Route<void> route(CelebrationScreen screen) => PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, _, _) => screen,
        transitionsBuilder: (_, a, _, child) =>
            FadeTransition(opacity: a, child: child),
      );

  @override
  State<CelebrationScreen> createState() => _CelebrationScreenState();
}

class _CelebrationScreenState extends State<CelebrationScreen>
    with SingleTickerProviderStateMixin {
  late final MoodPalette _palette = MoodPalette.of(widget.mood);
  late final CelebrationScene _scene = CelebrationScene(palette: _palette)
    ..onBlow = HapticFeedback.lightImpact
    ..onParty = _onParty;
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  bool _party = false;
  bool _calm = false;

  @override
  void initState() {
    super.initState();
    AnalyticsService().logScreenView(screenName: 'CelebrationScreen');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _calm = MediaQuery.of(context).disableAnimations;
    if (_calm) {
      _ticker.stop();
      _party = true;
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => mounted ? _scene.settle(CelebrationStage.party) : null);
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _scene.dispose();
    super.dispose();
  }

  void _tick(Duration now) {
    _scene.tick((now - _last).inMicroseconds / 1e6);
    _last = now;
  }

  void _onParty() {
    HapticFeedback.mediumImpact();
    setState(() => _party = true);
  }

  void _replay() {
    setState(() => _party = false);
    _scene.restart();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _palette.nightBottom,
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -0.64),
              radius: 1.2,
              colors: [_palette.nightTop, _palette.nightBottom],
              stops: const [0, 0.85],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Semantics(
                button: !_party,
                label: _party ? null : l10n.translate('blowCandles'),
                // Lecteur d'écran : une activation souffle toutes les bougies.
                onTap: _party
                    ? null
                    : () {
                        for (var i = 0; i < CelebrationScene.candleCount; i++) {
                          _scene.blow(i);
                        }
                      },
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) => _scene.touch(e.localPosition),
                  onPointerMove: (e) => _scene.touch(e.localPosition),
                  child: RepaintBoundary(
                    child: CustomPaint(painter: CelebrationPainter(_scene)),
                  ),
                ),
              ),
              SafeArea(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 600),
                  child: _party
                      ? _PartyLayer(
                          screen: widget,
                          palette: _palette,
                          calm: _calm,
                          onReplay: _calm ? null : _replay)
                      : IgnorePointer(child: _WishLayer(palette: _palette)),
                ),
              ),
              Positioned(
                top: MediaQuery.paddingOf(context).top + Space.xs,
                left: Space.xs,
                child: IconButton(
                  tooltip: l10n.translate('close'),
                  icon: Icon(Icons.close_rounded, color: _palette.soft),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WishLayer extends StatelessWidget {
  final MoodPalette palette;
  const _WishLayer({required this.palette});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.xl, 64, Space.xl, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.translate('makeAWish'),
                textAlign: TextAlign.center,
                style: t.displaySmall?.copyWith(
                    color: const Color(0xFFF6F3EA),
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: Space.s),
            Text(l10n.translate('blowHint'),
                textAlign: TextAlign.center,
                style: t.bodyLarge?.copyWith(color: palette.soft)),
          ],
        ),
      ),
    );
  }
}

class _PartyLayer extends StatelessWidget {
  final CelebrationScreen screen;
  final MoodPalette palette;
  final bool calm;
  final VoidCallback? onReplay;
  const _PartyLayer(
      {required this.screen,
      required this.palette,
      required this.calm,
      required this.onReplay});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final message = screen.message;
    final from = screen.from?.trim() ?? '';
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: Space.xl, vertical: 56),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _PopText(
              l10n
                  .translate('happyBirthdayName')
                  .replaceAll('{name}', screen.name),
              animate: !calm,
              style: t.displayMedium!.copyWith(
                color: palette.accent,
                fontWeight: FontWeight.w800,
                height: 1.08,
                shadows: [
                  Shadow(
                      color: palette.accent.withValues(alpha: 0.5),
                      blurRadius: 40),
                ],
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: Space.xl),
              Container(
                constraints: const BoxConstraints(maxWidth: 440),
                padding: const EdgeInsets.all(Space.xl),
                decoration: BoxDecoration(
                  // Assez opaque pour lire malgré les confettis.
                  color: Color.lerp(palette.nightTop, Colors.white, 0.08)!
                      .withValues(alpha: 0.82),
                  borderRadius: BorderRadius.circular(26),
                  border:
                      Border.all(color: Colors.white.withValues(alpha: 0.18)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(message,
                        style: t.bodyLarge?.copyWith(
                            color: const Color(0xFFF6F3EA), height: 1.6)),
                    if (from.isNotEmpty) ...[
                      const SizedBox(height: Space.m),
                      Text('— $from',
                          textAlign: TextAlign.end,
                          style: t.titleMedium?.copyWith(color: palette.accent)),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: Space.xl),
            if (screen.onAction != null)
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: palette.accent,
                    foregroundColor: palette.nightBottom),
                onPressed: screen.onAction,
                child: Text(screen.actionLabel ?? ''),
              ),
            if (onReplay != null)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: palette.soft),
                onPressed: onReplay,
                child: Text(l10n.translate('replay')),
              ),
          ],
        ),
      ),
    );
  }
}

/// Texte dont les lettres jaillissent l'une après l'autre. Les mots ne sont
/// jamais coupés.
class _PopText extends StatefulWidget {
  final String text;
  final TextStyle style;
  final bool animate;
  const _PopText(this.text, {required this.style, required this.animate});

  @override
  State<_PopText> createState() => _PopTextState();
}

class _PopTextState extends State<_PopText>
    with SingleTickerProviderStateMixin {
  late final int _letters = widget.text.replaceAll(' ', '').characters.length;
  late final AnimationController _c = AnimationController(
      vsync: this, duration: Duration(milliseconds: 700 + 55 * _letters));

  @override
  void initState() {
    super.initState();
    widget.animate ? _c.forward() : _c.value = 1;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = _c.duration!.inMilliseconds;
    var i = 0;
    return Semantics(
      label: widget.text,
      header: true,
      child: ExcludeSemantics(
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: widget.style.fontSize! * 0.24,
          children: [
            for (final word in widget.text.split(' '))
              // Un très long prénom se réduit au lieu de déborder.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final letter in word.characters)
                      _letter(letter, 55 * i++ / total, 700 / total),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _letter(String letter, double from, double length) {
    final a = CurvedAnimation(
        parent: _c,
        curve: Interval(from, (from + length).clamp(0.0, 1.0),
            curve: Curves.easeOutBack));
    return AnimatedBuilder(
      animation: a,
      builder: (_, child) => Opacity(
        opacity: a.value.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 24 * (1 - a.value)),
          child: Transform.scale(scale: 0.4 + 0.6 * a.value, child: child),
        ),
      ),
      child: Text(letter, style: widget.style),
    );
  }
}
