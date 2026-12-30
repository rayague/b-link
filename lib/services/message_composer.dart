import 'message_parser.dart';

/// Assemble les messages d'anniversaire à partir des morceaux des banques
/// assets/messages_*.txt (Dart pur, testable).
///
/// Chaque sorte de morceau (accroche, merci, vœu, mot de la fin) tourne à
/// son rythme. Leurs nombres sont premiers et différents : le même trio
/// accroche + vœu + fin ne revient qu'après [cycle] messages, et chaque
/// morceau ne revient qu'une fois tous les autres utilisés. Au tour suivant,
/// tout est mélangé autrement.
class MessageComposer {
  static const parts = ['opening', 'thanks', 'wish', 'closing'];

  /// Ordre des morceaux : le message n'a pas toujours la même forme.
  static const _shapes = [
    ['opening', 'heart', 'thanks', 'wish', 'closing'],
    ['heart', 'opening', 'wish', 'closing'],
    ['opening', 'thanks', 'heart', 'wish', 'closing'],
    ['opening', 'heart', 'wish', 'closing'],
  ];

  final Map<String, List<String>> _bank;

  MessageComposer(this._bank);

  factory MessageComposer.parse(String content) {
    final bank = <String, List<String>>{};
    for (final m in parseMessagesFile(content)) {
      (bank[m.relation] ??= []).add(m.text);
    }
    return MessageComposer(bank);
  }

  bool get isEmpty => parts.any((p) => _bank[p]?.isEmpty ?? true);

  /// Nombre de messages avant qu'un même trio accroche + vœu + fin revienne.
  int get cycle =>
      _bank['opening']!.length * _bank['wish']!.length * _bank['closing']!.length;

  /// Phrases du cœur d'une relation (celles de tout le monde à défaut).
  List<String> heartsOf(String relation) =>
      _bank[relation.toLowerCase()] ?? _bank['default'] ?? const [];

  /// Le message numéro [turn] de ce compte ([seed]). [heartTurn] compte les
  /// messages déjà composés pour cette relation.
  String compose({
    required String relation,
    required String name,
    required int seed,
    required int turn,
    required int heartTurn,
  }) {
    final lap = turn ~/ cycle;
    String pick(List<String> from, String kind, int at) {
      final order = shuffled(from.length, seed ^ hash('$kind/$lap'));
      return from[order[at % from.length]];
    }

    final rel = relation.toLowerCase();
    final hearts = heartsOf(rel);
    // Les phrases du cœur sont peu nombreuses : remélangées à chaque tour,
    // sans jamais redire celle qui vient d'être dite.
    List<int> orderOf(int lap) =>
        shuffled(hearts.length, seed ^ hash('$rel/$lap'));
    final heartLap = heartTurn ~/ hearts.length;
    var order = orderOf(heartLap);
    if (heartLap > 0 &&
        hearts.length > 2 &&
        order.first == orderOf(heartLap - 1).last) {
      order = [order[1], order[0], ...order.skip(2)];
    }
    final shape = _shapes[turn % _shapes.length];
    return [
      for (final part in shape)
        part == 'heart'
            ? hearts[order[heartTurn % hearts.length]]
            : pick(_bank[part]!, part, turn),
    ].join(' ').replaceAll('{name}', name);
  }

  /// Mélange stable de 0..n-1 (le même partout pour un même [seed]).
  static List<int> shuffled(int n, int seed) {
    final list = List.generate(n, (i) => i);
    var s = (seed & 0x7fffffff) | 1;
    for (var i = n - 1; i > 0; i--) {
      s = (s * 48271) % 0x7fffffff;
      final j = s % (i + 1);
      final t = list[i];
      list[i] = list[j];
      list[j] = t;
    }
    return list;
  }

  /// FNV-1a sur 31 bits : stable d'une version de Dart à l'autre.
  static int hash(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    return h & 0x7fffffff;
  }
}
