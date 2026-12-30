import 'package:flutter/material.dart';

import '../../utils/card_mood.dart';

/// Couleurs d'une célébration, identiques à celles de la page web
/// (hosting/s.css et s.js).
class MoodPalette {
  final Color nightTop, nightBottom, accent, soft;
  final Color boxLight, boxDark;
  final Color cream, creamShade, icing;

  /// Confettis, feux d'artifice, bougies.
  final List<Color> party;

  const MoodPalette({
    required this.nightTop,
    required this.nightBottom,
    required this.accent,
    required this.soft,
    required this.boxLight,
    required this.boxDark,
    required this.cream,
    required this.creamShade,
    required this.icing,
    required this.party,
  });

  static MoodPalette of(CardMood mood) => _all[mood]!;

  static const _all = {
    CardMood.classic: MoodPalette(
      nightTop: Color(0xFF232844),
      nightBottom: Color(0xFF0B0D17),
      accent: Color(0xFFF3D58C),
      soft: Color(0xFFB9BDD6),
      boxLight: Color(0xFF5A64A0),
      boxDark: Color(0xFF343B66),
      cream: Color(0xFFFBF5E4),
      creamShade: Color(0xFFE4D3A6),
      icing: Color(0xFF5A64A0),
      party: [
        Color(0xFFF3D58C), Color(0xFFB8BFE3), Colors.white,
        Color(0xFFFF9D7A), Color(0xFF8FD3FF),
      ],
    ),
    CardMood.romantic: MoodPalette(
      nightTop: Color(0xFF4A1D3C),
      nightBottom: Color(0xFF14070F),
      accent: Color(0xFFFFC2D4),
      soft: Color(0xFFE2B9C8),
      boxLight: Color(0xFFE25B86),
      boxDark: Color(0xFF9C2A55),
      cream: Color(0xFFFFF1F4),
      creamShade: Color(0xFFF4BCCB),
      icing: Color(0xFFC2416F),
      party: [
        Color(0xFFFF8FB1), Color(0xFFFFD1DC), Colors.white,
        Color(0xFFF3D58C), Color(0xFFFF5D8F),
      ],
    ),
    CardMood.family: MoodPalette(
      nightTop: Color(0xFF45301A),
      nightBottom: Color(0xFF120C06),
      accent: Color(0xFFFFD589),
      soft: Color(0xFFE0C9A8),
      boxLight: Color(0xFFE39A3F),
      boxDark: Color(0xFFA75F18),
      cream: Color(0xFFFFF6E6),
      creamShade: Color(0xFFF2CD96),
      icing: Color(0xFFB8691D),
      party: [
        Color(0xFFFFD589), Color(0xFFFF9D5C), Colors.white,
        Color(0xFFFFE9C4), Color(0xFF8FD3A8),
      ],
    ),
    CardMood.friends: MoodPalette(
      nightTop: Color(0xFF2B2360),
      nightBottom: Color(0xFF090717),
      accent: Color(0xFFA8F0E2),
      soft: Color(0xFFC0BBEA),
      boxLight: Color(0xFF7B63EF),
      boxDark: Color(0xFF4530A8),
      cream: Color(0xFFF5F1FF),
      creamShade: Color(0xFFCDBFF7),
      icing: Color(0xFF6A4FE0),
      party: [
        Color(0xFFA8F0E2), Color(0xFFB69CFF), Colors.white,
        Color(0xFFFFD166), Color(0xFFFF8FD8),
      ],
    ),
  };
}
