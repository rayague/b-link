import '../models/user_profile.dart';
import '../services/directory_service.dart';

/// Proximité entre deux anniversaires, de la plus forte à la plus large.
enum Closeness { day, week, month }

/// Cercle d'anniversaire : les jours assez proches du mien pour fêter
/// ensemble (à trois jours près, ou dans le même mois).
///
/// La relation est symétrique : si je suis dans votre cercle, vous êtes dans
/// le mien. C'est ce qui permet d'écrire sur chaque rencontre la liste des
/// jours qui la voient (champ `audience`, vérifié par firestore.rules).
abstract final class BirthCircle {
  /// Clés MM-DD du cercle, triées (34 au plus). Année bissextile : le
  /// 29 février compte.
  static List<String> keys(DateTime birthDate) {
    final month = birthDate.month;
    final days = DateTime(2000, month + 1, 0).day;
    return ({
      ...DirectoryService.weekKeys(birthDate),
      for (var d = 1; d <= days; d++) UserProfile.dayKeyOf(DateTime(2000, month, d)),
    }.toList()
      ..sort());
  }

  /// null si les deux jours ne sont pas dans le même cercle.
  static Closeness? between(String mine, String other) {
    if (mine == other) return Closeness.day;
    final a = _parse(mine), b = _parse(other);
    if (a == null || b == null) return null;
    if (DirectoryService.weekKeys(a).contains(other)) return Closeness.week;
    return a.month == b.month ? Closeness.month : null;
  }

  static DateTime? _parse(String key) {
    final m = RegExp(r'^(\d\d)-(\d\d)$').firstMatch(key);
    return m == null
        ? null
        : DateTime(2000, int.parse(m[1]!), int.parse(m[2]!));
  }
}
