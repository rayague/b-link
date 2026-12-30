import 'package:flutter/material.dart';

/// Émoji 3D (Microsoft Fluent Emoji, licence MIT) : assets/emoji/<code>.webp,
/// mêmes noms que sur le site (web/tools/emoji.mjs).
class Emoji3D extends StatelessWidget {
  static const cake = '1f382',
      party = '1f389',
      heart = '1f496',
      balloon = '1f388',
      gift = '1f381',
      sparkles = '2728',
      letter = '1f48c',
      partyFace = '1f973',
      loveEyes = '1f60d',
      clap = '1f44f',
      bouquet = '1f490',
      star = '1f31f',
      bubble = '1f4ac',
      joy = '1f602',
      hug = '1f917',
      confettiBall = '1f38a',
      sunflower = '1f33b',
      adore = '1f970';

  final String code;
  final double size;
  const Emoji3D(this.code, {super.key, this.size = 48});

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/emoji/$code.webp',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
        gaplessPlayback: true,
      );
}
