import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../utils/avatar.dart';

/// Avatar 3D dans son cercle.
///
/// En grand, le visage dépasse du cercle par le haut, ce qui lui donne du
/// relief. [animated] : il respire, se penche, et rebondit quand on le
/// touche. Immobile si l'appareil demande moins de mouvement.
class AvatarView extends StatefulWidget {
  final Avatar avatar;
  final double size;
  final bool animated;
  const AvatarView({
    super.key,
    required this.avatar,
    this.size = 44,
    this.animated = false,
  });

  @override
  State<AvatarView> createState() => _AvatarViewState();
}

class _AvatarViewState extends State<AvatarView> with TickerProviderStateMixin {
  AnimationController? _idle;
  AnimationController? _pop;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(AvatarView old) {
    super.didUpdateWidget(old);
    _sync();
    if (old.avatar.face != widget.avatar.face) _pop?.forward(from: 0);
  }

  void _sync() {
    final moving = widget.animated && !MediaQuery.of(context).disableAnimations;
    if (moving && _idle == null) {
      _idle = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 5200),
      )..repeat();
      _pop = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 850),
      )..forward();
    } else if (!moving && _idle != null) {
      _idle!.dispose();
      _pop!.dispose();
      _idle = _pop = null;
    }
  }

  @override
  void dispose() {
    _idle?.dispose();
    _pop?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.avatar, size = widget.size;
    final (top, bottom) = Avatar.backdrops[a.backdrop];
    final image = Image.asset(
      a.asset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      cacheWidth: math.min(
        256,
        (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
      ),
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      excludeFromSemantics: true,
    );

    Widget face(double breath, double sway, double pop) {
      // Entrée et changement de visage : petit rebond amorti.
      final spring = pop >= 1
          ? 1.0
          : 1 - math.exp(-5.5 * pop) * math.cos(pop * 15) * 0.45;
      return Transform(
        alignment: const Alignment(0, 0.9),
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.002)
          ..translateByDouble(
            0,
            size * (a.isBust ? 0.02 : 0.03 - 0.018 * breath),
            0,
            1,
          )
          ..rotateY(sway * 0.22)
          ..rotateZ(sway * 0.045)
          ..scaleByDouble(
            (a.isBust ? 0.98 : 0.86) * (2 - spring) * 1.0,
            (a.isBust ? 0.98 : 0.86) * spring,
            1,
            1,
          ),
        child: image,
      );
    }

    final body = SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: const Alignment(-0.5, -1),
                  end: const Alignment(0.5, 1),
                  colors: [Color(top), Color(bottom)],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: ClipPath(
              clipper: _PopOut(size >= 72),
              child: _idle == null
                  ? face(0, 0, 1)
                  : AnimatedBuilder(
                      animation: Listenable.merge([_idle, _pop]),
                      builder: (_, _) {
                        final t = _idle!.value * 2 * math.pi;
                        return face(math.sin(t * 2), math.sin(t), _pop!.value);
                      },
                    ),
            ),
          ),
        ],
      ),
    );
    if (_idle == null) return body;
    // Ne prend pas le geste : l'avatar reste un bouton là où il en est un.
    return Listener(
      onPointerDown: (_) => _pop?.forward(from: 0),
      child: RepaintBoundary(child: body),
    );
  }
}

/// Cercle, ouvert vers le haut quand le visage a le droit de dépasser.
class _PopOut extends CustomClipper<Path> {
  final bool open;
  const _PopOut(this.open);

  @override
  Path getClip(Size size) {
    final circle = Path()..addOval(Offset.zero & size);
    if (!open) return circle;
    return Path.combine(
      PathOperation.union,
      circle,
      Path()..addRect(
        Rect.fromLTRB(0, -size.height * 0.25, size.width, size.height * 0.5),
      ),
    );
  }

  @override
  bool shouldReclip(_PopOut old) => old.open != open;
}
