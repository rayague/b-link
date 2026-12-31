import 'package:flutter/material.dart';

import 'birthday.dart';

/// Ambiance d'une rencontre : son émoji 3D, ses couleurs, et de quoi
/// préremplir le formulaire. Les textes sont dans les traductions :
/// `idea_<id>` (titre) et `ideaDesc_<id>` (invitation).
class MeetupIdea {
  final String id;
  final String emoji;
  final Color top, bottom;

  /// Heure proposée.
  final int hour;
  final bool online;

  /// Autour d'un verre : proposée aux adultes, et réservée aux 18 ans et
  /// plus tant que l'organisateur n'en décide pas autrement.
  final bool adults;

  const MeetupIdea(this.id, this.emoji, this.top, this.bottom,
      {this.hour = 17, this.online = false, this.adults = false});

  /// Même liste dans firestore.rules.
  static const all = [
    MeetupIdea('cake', '1f382', Color(0xFFFFC4D3), Color(0xFFE86A8E), hour: 16),
    MeetupIdea('drink', '1f942', Color(0xFFFFD98A), Color(0xFFF08A4B),
        hour: 19, adults: true),
    MeetupIdea('coffee', '2615', Color(0xFFF2D3B0), Color(0xFFB97B4B), hour: 10),
    MeetupIdea('picnic', '1f333', Color(0xFFCDEFA9), Color(0xFF4FAE74), hour: 12),
    MeetupIdea('karaoke', '1f3a4', Color(0xFFE3C6FF), Color(0xFF8E63E0), hour: 20),
    MeetupIdea('sport', '26bd', Color(0xFFBDE8F5), Color(0xFF3C9CC4), hour: 9),
    MeetupIdea('movie', '1f3ac', Color(0xFFC6CCF5), Color(0xFF5662B8), hour: 18),
    MeetupIdea('hello', '1f44b', Color(0xFFFFE08F), Color(0xFFE59A2F),
        hour: 19, online: true),
    MeetupIdea('game', '1f3ae', Color(0xFFC9D6FF), Color(0xFF6D7FE3),
        hour: 20, online: true),
  ];

  /// Ambiance d'une rencontre enregistrée ; le gâteau par défaut.
  static MeetupIdea of(String? id) =>
      all.firstWhere((i) => i.id == id, orElse: () => all.first);

  /// Idées à proposer : selon le lieu, et sans verre d'alcool avant 18 ans.
  static List<MeetupIdea> suggestions(
          {required bool online, required bool adult}) =>
      [
        for (final i in all)
          if (i.online == online && (adult || !i.adults)) i,
      ];

  /// Moment proposé : le week-end de l'anniversaire s'il approche, sinon le
  /// prochain samedi qui laisse une semaine pour se retrouver.
  static DateTime suggestedDate(DateTime birthDate, int hour, DateTime now) {
    final days = daysUntilBirthday(birthDate, now);
    var d = DateTime(now.year, now.month, now.day + (days <= 60 ? days : 7), hour);
    // Vendredi, samedi ou dimanche : le jour même.
    while (d.weekday < DateTime.friday) {
      d = DateTime(d.year, d.month, d.day + (DateTime.saturday - d.weekday), hour);
    }
    // Trop proche pour prévenir qui que ce soit.
    if (d.isBefore(now.add(const Duration(hours: 3)))) {
      d = DateTime(d.year, d.month, d.day + 1, hour);
      while (d.weekday < DateTime.friday) {
        d = DateTime(d.year, d.month, d.day + 1, hour);
      }
    }
    return d;
  }
}
