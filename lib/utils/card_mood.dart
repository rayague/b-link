/// Ambiance visuelle d'une carte ou d'une surprise. Les noms sont écrits
/// dans les liens partagés (surprise_link.dart) : ne pas les renommer.
enum CardMood { romantic, family, friends, classic }

/// Ambiance par défaut selon la relation (codes de utils/relations.dart).
CardMood cardMoodFor(String relation) {
  switch (relation.toUpperCase()) {
    case 'HUSBAND':
    case 'WIFE':
    case 'BOYFRIEND':
    case 'GIRLFRIEND':
      return CardMood.romantic;
    case 'FRIEND':
    case 'BESTFRIEND':
    case 'NEIGHBOR':
    case 'COUSIN':
      return CardMood.friends;
    case '':
    case 'DEFAULT':
      return CardMood.classic;
    default:
      return CardMood.family;
  }
}
