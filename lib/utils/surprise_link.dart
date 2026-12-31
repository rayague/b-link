import 'dart:convert';

import 'app_links.dart';
import 'avatar.dart';
import 'card_mood.dart';

/// Surprise d'anniversaire : une page 3D (hosting/s.html,
/// sources dans web/surprise) que l'on
/// ouvre sans installer l'app.
///
/// Tout le contenu est dans le lien, après le « # » : cette partie n'est
/// jamais transmise au serveur, rien n'est enregistré nulle part.
class Surprise {
  final String to;
  final String message;
  final String from;
  final CardMood mood;
  final String lang;

  /// Avatar 3D de la personne qui offre (code, voir avatar.dart).
  final Avatar? avatar;

  const Surprise({
    required this.to,
    required this.message,
    this.from = '',
    this.mood = CardMood.classic,
    this.lang = 'fr',
    this.avatar,
  });

  /// Longueurs acceptées par la page (web/surprise/data.js).
  static const maxName = 60;
  static const maxMessage = 900;

  static String _cut(String s, int max) {
    final t = s.trim();
    if (t.length <= max) return t;
    // Ne pas couper un émoji en deux.
    final runes = <int>[];
    var length = 0;
    for (final r in t.runes) {
      length += r > 0xFFFF ? 2 : 1;
      if (length > max) break;
      runes.add(r);
    }
    return String.fromCharCodes(runes);
  }

  Uri get link {
    final json = jsonEncode({
      't': _cut(to, maxName),
      'm': _cut(message, maxMessage),
      if (from.trim().isNotEmpty) 'f': _cut(from, maxName),
      'k': mood.name,
      'l': lang == 'en' ? 'en' : 'fr',
      if (avatar != null) 'a': avatar!.code,
    });
    final data = base64Url.encode(utf8.encode(json)).replaceAll('=', '');
    return Uri.parse('${AppLinks.website}/s#$data');
  }
}
