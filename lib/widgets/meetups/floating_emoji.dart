import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../emoji3d.dart';

/// Émoji 3D qui flotte : il monte, tourne un peu sur lui-même, et son ombre
/// se resserre au sol. Immobile si l'appareil demande moins de mouvement.
class FloatingEmoji extends StatefulWidget {
  final String code;
  final double size;

  /// Décalage du mouvement (0 à 1), pour que deux voisins ne bougent pas
  /// ensemble.
  final double phase;
  const FloatingEmoji(this.code, {super.key, this.size = 72, this.phase = 0});

  @override
  State<FloatingEmoji> createState() => _FloatingEmojiState();
}

class _FloatingEmojiState extends State<FloatingEmoji>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 4600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size * 1.1,
        child: AnimatedBuilder(
          animation: _c,
          child: Emoji3D(widget.code, size: size),
          builder: (_, child) {
            final t = (_c.value + widget.phase) * 2 * math.pi;
            final lift = (1 + math.sin(t)) / 2;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: size * (0.24 + 0.05 * lift),
                  right: size * (0.24 + 0.05 * lift),
                  bottom: 0,
                  height: size * 0.09,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.all(
                          Radius.elliptical(size * 0.3, size * 0.05)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black
                              .withValues(alpha: 0.26 - 0.12 * lift),
                          blurRadius: size * 0.09,
                        ),
                      ],
                    ),
                  ),
                ),
                Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0025)
                    ..translateByDouble(0, -size * 0.075 * lift, 0, 1)
                    ..rotateY(math.sin(t * 0.5 + 1) * 0.32)
                    ..rotateZ(math.sin(t + 0.8) * 0.055),
                  child: child,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
