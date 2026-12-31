import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../providers/auth_provider.dart';
import '../services/analytics_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_links.dart';
import '../widgets/globe/linked_earth.dart';
import '../widgets/ui/components.dart';
import 'onboarding_screen.dart' show AppLogo;

/// Connexion avec Google.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    AnalyticsService().logScreenView(screenName: 'AuthScreen');
  }

  Future<void> _signIn() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final auth = context.read<AuthProvider>();
    final ok = await auth.signInWithGoogle();
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pushReplacementNamed('/');
      return;
    }
    setState(() {
      _loading = false;
      // Fenêtre Google fermée : rien à signaler.
      _error = auth.lastSignInCancelled
          ? null
          : AppLocalizations.of(context).translate('signInFailed');
    });
  }

  @override
  Widget build(BuildContext context) {
    // Toujours la nuit ici, comme la présentation qui précède.
    return Theme(
      data: AppTheme.dark(),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.systemBars(Brightness.dark),
        child: Scaffold(
          backgroundColor: _night,
          body: LayoutBuilder(builder: _page),
        ),
      ),
    );
  }

  static const _night = Color(0xFF060918);

  Widget _page(BuildContext context, BoxConstraints box) {
    final l10n = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final pad = MediaQuery.paddingOf(context);
    final top = pad.top + kToolbarHeight;
    final radius = math.min(box.maxWidth * 0.58, box.maxHeight * 0.275);
    final headline = t.headlineLarge?.copyWith(
        color: Colors.white,
        fontSize: 31,
        height: 1.16,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.6);

    return Stack(fit: StackFit.expand, children: [
      LinkedEarth(
        center: Offset(box.maxWidth / 2, top + radius),
        radius: radius,
      ),
      // La Terre s'enfonce dans la nuit : les mots se lisent toujours.
      IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                _night.withValues(alpha: 0),
                _night.withValues(alpha: 0.86),
                _night,
              ],
              stops: const [0.42, 0.63, 0.78],
            ),
          ),
        ),
      ),
      SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                Space.page, pad.top, Space.page, pad.bottom + Space.l),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: kToolbarHeight),
                  child: Row(children: [
                    const AppLogo(size: 32),
                    const SizedBox(width: Space.s),
                    Expanded(
                      child: Text('B-Link',
                          style: t.titleMedium?.copyWith(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w700)),
                    ),
                  ]),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Rise(
                        delay: 250,
                        child: Text(l10n.translate('authSomewhere'),
                            textAlign: TextAlign.center,
                            style: headline?.copyWith(
                                color: Brand.goldSoft,
                                fontWeight: FontWeight.w600)),
                      ),
                      _Rise(
                        delay: 400,
                        child: Text(l10n.translate('authSameDay'),
                            textAlign: TextAlign.center, style: headline),
                      ),
                      const SizedBox(height: Space.xxl),
                      if (_error != null) ...[
                        NoticeCard(
                          icon: Icons.error_outline_rounded,
                          text: _error!,
                          tone: Tone.danger,
                        ),
                        const SizedBox(height: Space.m),
                      ],
                      _Rise(
                        delay: 600,
                        child: _GoogleButton(
                            loading: _loading, onPressed: _signIn),
                      ),
                      const SizedBox(height: Space.s),
                      _Rise(
                        delay: 700,
                        child: TextButton(
                          onPressed: () => launchUrl(
                              Uri.parse(AppLinks.privacy),
                              mode: LaunchMode.externalApplication),
                          child: Text(
                            l10n.translate('authDisclaimer'),
                            style: t.bodySmall
                                ?.copyWith(color: const Color(0xB3FFFFFF)),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ]);
  }
}

/// Arrivée d'un élément : il monte et apparaît, une seule fois.
class _Rise extends StatelessWidget {
  final int delay;
  final Widget child;
  const _Rise({required this.delay, required this.child});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final total = delay + 650;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Curves.easeOutCubic),
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 22 * (1 - v)), child: child),
      ),
      child: child,
    );
  }
}

/// Bouton « Continuer avec Google » (fond blanc et logo, conformes aux
/// consignes de Google, dans les deux thèmes).
class _GoogleButton extends StatelessWidget {
  final bool loading;
  final VoidCallback onPressed;
  const _GoogleButton({required this.loading, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return OutlinedButton(
      onPressed: loading ? null : onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1F1F1F),
        disabledBackgroundColor: Colors.white70,
        minimumSize: const Size.fromHeight(56),
        shape: const StadiumBorder(),
        side: BorderSide.none,
      ),
      child: loading
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Color(0xFF1F1F1F)))
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox.square(
                    dimension: 20, child: CustomPaint(painter: _GoogleLogo())),
                const SizedBox(width: Space.m),
                Flexible(child: Text(l10n.translate('signInWithGoogle'))),
              ],
            ),
    );
  }
}

/// Logo « G » de Google, d'après le tracé officiel (évite une image).
class _GoogleLogo extends CustomPainter {
  const _GoogleLogo();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48);
    void fill(int color, Path p) =>
        canvas.drawPath(p..close(), Paint()..color = Color(color));
    fill(
        0xFFEA4335,
        Path()
          ..moveTo(24, 9.5)
          ..relativeCubicTo(3.54, 0, 6.71, 1.22, 9.21, 3.6)
          ..relativeLineTo(6.85, -6.85)
          ..cubicTo(35.9, 2.38, 30.47, 0, 24, 0)
          ..cubicTo(14.62, 0, 6.51, 5.38, 2.56, 13.22)
          ..relativeLineTo(7.98, 6.19)
          ..cubicTo(12.43, 13.72, 17.74, 9.5, 24, 9.5));
    fill(
        0xFF4285F4,
        Path()
          ..moveTo(46.98, 24.55)
          ..relativeCubicTo(0, -1.57, -.15, -3.09, -.38, -4.55)
          ..lineTo(24, 20)
          ..relativeLineTo(0, 9.02)
          ..relativeLineTo(12.94, 0)
          ..relativeCubicTo(-.58, 2.96, -2.26, 5.48, -4.78, 7.18)
          ..relativeLineTo(7.73, 6)
          ..relativeCubicTo(4.51, -4.18, 7.09, -10.36, 7.09, -17.65));
    fill(
        0xFFFBBC05,
        Path()
          ..moveTo(10.53, 28.59)
          ..relativeCubicTo(-.48, -1.45, -.76, -2.99, -.76, -4.59)
          ..relativeCubicTo(0, -1.6, .27, -3.14, .76, -4.59)
          ..relativeLineTo(-7.98, -6.19)
          ..cubicTo(.92, 16.46, 0, 20.12, 0, 24)
          ..relativeCubicTo(0, 3.88, .92, 7.54, 2.56, 10.78));
    fill(
        0xFF34A853,
        Path()
          ..moveTo(24, 48)
          ..relativeCubicTo(6.48, 0, 11.93, -2.13, 15.89, -5.81)
          ..relativeLineTo(-7.73, -6)
          ..relativeCubicTo(-2.15, 1.45, -4.92, 2.3, -8.16, 2.3)
          ..relativeCubicTo(-6.26, 0, -11.57, -4.22, -13.47, -9.91)
          ..relativeLineTo(-7.98, 6.19)
          ..cubicTo(6.51, 42.62, 14.62, 48, 24, 48));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
