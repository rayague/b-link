import 'package:flutter/material.dart';

/// Apparition douce d'un bloc à l'ouverture d'un écran, décalée selon
/// [index]. Jouée une seule fois : elle ne recommence pas quand le bloc
/// revient à l'écran au défilement. Immobile si l'appareil demande moins de
/// mouvement.
class Reveal extends StatefulWidget {
  final int index;
  final Widget child;
  const Reveal({super.key, this.index = 0, required this.child});

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  static const _step = 55, _length = 520;
  late final int _delay = _step * widget.index.clamp(0, 6);
  late final AnimationController _c = AnimationController(
      vsync: this, duration: Duration(milliseconds: _delay + _length));
  late final CurvedAnimation _a = CurvedAnimation(
      parent: _c,
      curve: Interval(_delay / (_delay + _length), 1,
          curve: Curves.easeOutCubic));
  bool _started = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    MediaQuery.of(context).disableAnimations ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _a.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return AnimatedBuilder(
      animation: _a,
      builder: (_, child) => Opacity(
        opacity: _a.value,
        child: Transform.translate(
            offset: Offset(0, 20 * (1 - _a.value)), child: child),
      ),
      child: widget.child,
    );
  }
}

/// Nombre qui défile jusqu'à sa valeur.
class CountUp extends StatelessWidget {
  final int value;
  final TextStyle? style;
  const CountUp(this.value, {super.key, this.style});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) {
      return Text('$value', style: style);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: Duration(milliseconds: 500 + (value.clamp(0, 60) * 10)),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => Text('${v.round()}', style: style),
    );
  }
}
