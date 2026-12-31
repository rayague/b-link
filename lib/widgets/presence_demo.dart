import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../utils/avatar.dart';
import 'avatar_view.dart';
import 'emoji3d.dart';

/// Petite scène en boucle : un message parle d'anniversaire, le mot
/// s'illumine, B-Link se présente, un geste, c'est noté.
///
/// [t] va de 0 à 1 ; tout est calculé à partir de lui (aucun minuteur), la
/// scène peut donc être figée à n'importe quel instant.
class PresenceDemo extends StatelessWidget {
  final Animation<double> t;
  const PresenceDemo({super.key, required this.t});

  static const Size size = Size(320, 380);

  /// Instant le plus parlant, pour l'affichage sans mouvement.
  static const double still = 0.58;

  static double _at(double v, double from, double to, [Curve c = Curves.easeOutCubic]) =>
      c.transform(((v - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Semantics(
      label: l10n.translate('presenceDemoLabel'),
      excludeSemantics: true,
      // Une illustration à taille fixe : ses textes aussi.
      child: MediaQuery.withNoTextScaling(
        child: SizedBox.fromSize(
          size: size,
          child: AnimatedBuilder(
            animation: t,
            builder: (context, _) => _frame(context, l10n, t.value),
          ),
        ),
      ),
    );
  }

  Widget _frame(BuildContext context, AppLocalizations l10n, double v) {
    final out = 1 - _at(v, 0.94, 1.0, Curves.easeIn);
    final first = _at(v, 0.02, 0.10, Curves.easeOutBack);
    final second = _at(v, 0.13, 0.21, Curves.easeOutBack);
    final glow = _at(v, 0.24, 0.34);
    final card = _at(v, 0.36, 0.48, Curves.elasticOut);
    final press = _at(v, 0.62, 0.65) - _at(v, 0.65, 0.69);
    final saved = _at(v, 0.68, 0.76, Curves.easeOutBack);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Le téléphone.
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(44),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF3A4068), Color(0xFF1B1F35)],
              ),
              border: Border.all(color: const Color(0x66FFFFFF), width: 1.5),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x40101428),
                    blurRadius: 40,
                    offset: Offset(0, 22)),
              ],
            ),
          ),
        ),
        Positioned(
          left: 8,
          right: 8,
          top: 8,
          bottom: 8,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(36),
            child: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFF7F3EA), Color(0xFFE6E8F5)],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 18,
          left: 0,
          right: 0,
          child: Center(
            child: Container(
              width: 74,
              height: 18,
              decoration: BoxDecoration(
                  color: const Color(0xFF1B1F35),
                  borderRadius: BorderRadius.circular(9)),
            ),
          ),
        ),
        // La conversation.
        Positioned(
          left: 24,
          right: 24,
          bottom: 34,
          child: Opacity(
            opacity: out,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _bubble(
                  context,
                  show: first,
                  mine: true,
                  child: Text(l10n.translate('presenceDemoMe'),
                      style: _chat(Colors.white)),
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Transform.scale(
                      scale: second.clamp(0.0, 1.2),
                      child: const AvatarView(
                          avatar: Avatar('curly-w', tone: 4, backdrop: 2), size: 40),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _bubble(
                        context,
                        show: second,
                        mine: false,
                        child: _spotted(l10n, glow),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        // Une pluie d'étincelles quand c'est noté.
        if (saved > 0)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                  painter: _BurstPainter(_at(v, 0.68, 0.92, Curves.easeOut))),
            ),
          ),
        // B-Link se présente.
        if (card > 0)
          Positioned(
            left: -14,
            right: -14,
            top: 50 - 120 * (1 - card),
            child: Opacity(
              opacity: (card * 1.6).clamp(0.0, 1.0) * out,
              child: Transform(
                alignment: Alignment.topCenter,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0014)
                  ..rotateX(-0.9 * (1 - card).clamp(-0.2, 1.0))
                  ..scaleByDouble(1 - 0.03 * press, 1 - 0.03 * press, 1, 1),
                child: _card(context, l10n, saved, press),
              ),
            ),
          ),
      ],
    );
  }

  static TextStyle _chat(Color c) =>
      TextStyle(color: c, fontSize: 15, height: 1.35, fontWeight: FontWeight.w500);

  Widget _bubble(BuildContext context,
      {required double show, required bool mine, required Widget child}) {
    const r = Radius.circular(20);
    return Opacity(
      opacity: show.clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(0, 26 * (1 - show)),
        child: Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: mine ? Brand.slate : Colors.white,
              borderRadius: BorderRadius.only(
                topLeft: r,
                topRight: r,
                bottomLeft: mine ? r : const Radius.circular(6),
                bottomRight: mine ? const Radius.circular(6) : r,
              ),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x1A101428),
                    blurRadius: 12,
                    offset: Offset(0, 5)),
              ],
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  /// Le mot « anniversaire » s'illumine.
  Widget _spotted(AppLocalizations l10n, double glow) {
    final parts = l10n.translate('presenceDemoThem').split('*');
    return Text.rich(
      TextSpan(
        style: _chat(Brand.ink),
        children: [
          TextSpan(text: parts.first),
          if (parts.length > 2)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: Brand.goldSoft.withValues(alpha: glow),
                  boxShadow: [
                    BoxShadow(
                        color: Brand.goldSoft.withValues(alpha: 0.9 * glow),
                        blurRadius: 16 * glow),
                  ],
                ),
                child: Text(parts[1],
                    style: _chat(Brand.ink).copyWith(
                        fontWeight:
                            FontWeight.lerp(FontWeight.w500, FontWeight.w800, glow))),
              ),
            ),
          if (parts.length > 2) TextSpan(text: parts[2]),
        ],
      ),
    );
  }

  Widget _card(
      BuildContext context, AppLocalizations l10n, double saved, double press) {
    final done = saved.clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Brand.goldSoft.withValues(alpha: 0.7)),
        boxShadow: const [
          BoxShadow(
              color: Color(0x4D101428), blurRadius: 34, offset: Offset(0, 16)),
        ],
      ),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 58,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Transform.scale(
                    scale: 1 - done, child: const Emoji3D(Emoji3D.cake, size: 54)),
                Transform.scale(
                  scale: saved,
                  child: Transform.rotate(
                      angle: 0.5 * (1 - saved),
                      child: const Emoji3D(Emoji3D.partyFace, size: 58)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.translate(done > 0.5 ? 'presenceDemoDone' : 'presenceDemoAsk'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Brand.ink,
                      fontSize: 15,
                      height: 1.25,
                      fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.translate(
                      done > 0.5 ? 'presenceDemoDoneHint' : 'presenceDemoHint'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFF6A6E88), fontSize: 12.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Color.lerp(Brand.slate, const Color(0xFF2E8B62), done),
              boxShadow: [
                BoxShadow(
                    color: Brand.slate.withValues(alpha: 0.35 * press),
                    spreadRadius: 12 * press),
              ],
            ),
            child: Icon(done > 0.5 ? Icons.check_rounded : Icons.add_rounded,
                color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class _BurstPainter extends CustomPainter {
  final double t;
  _BurstPainter(this.t);
  static const _colors = [
    Color(0xFFE8CD86), Color(0xFFF191B0), Color(0xFF8EA2F0), Color(0xFF73CBA4), Color(0xFFFF9F7A), //
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final rnd = math.Random(7);
    final center = Offset(size.width / 2, 92);
    for (var i = 0; i < 34; i++) {
      final a = rnd.nextDouble() * math.pi * 2;
      final reach = 60 + rnd.nextDouble() * 150;
      final p = center +
          Offset(math.cos(a) * reach * t, math.sin(a) * reach * 0.7 * t + 130 * t * t);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(a + t * 6);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(
                center: Offset.zero,
                width: 9,
                height: 5 * (0.4 + 0.6 * math.cos(t * 12 + i).abs())),
            const Radius.circular(1.5)),
        Paint()..color = _colors[i % _colors.length].withValues(alpha: 1 - t * t),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.t != t;
}
